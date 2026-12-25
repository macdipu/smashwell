import 'dart:math' as math;

import 'package:smashwell_core/src/balance/balance.dart';
import 'package:smashwell_core/src/balance/level_balance.dart';
import 'package:smashwell_core/src/levels/level_room.dart';
import 'package:smashwell_core/src/levels/room_check.dart';
import 'package:smashwell_core/src/levels/room_recipe.dart';
import 'package:smashwell_core/src/levels/safe_room.dart';
import 'package:smashwell_core/src/levels/segment.dart';
import 'package:smashwell_core/src/random/seeded_random.dart';
import 'package:smashwell_core/src/sim/kinds.dart';

/// No room could be built, and there is no safe room for its place.
class RoomBuildException implements Exception {
  const RoomBuildException(this.problem);

  final String problem;

  @override
  String toString() => problem;
}

/// A room and how it came about.
class BuiltRoom {
  const BuiltRoom({
    required this.room,
    required this.seed,
    required this.number,
    required this.tries,
    required this.isSafe,
  });

  final LevelRoom room;

  /// The seed of the run.
  final int seed;

  /// Counted from 1 in its world.
  final int number;

  /// With the last one, which gave the room unless it [isSafe].
  final int tries;

  /// Whether every try failed, so that this is the hand-listed safe room. The
  /// app should log this object then.
  final bool isSafe;

  @override
  String toString() =>
      '${_name(seed, room.world, number)}: '
      '${isSafe ? 'safe room after' : 'built in'} $tries tries';
}

String _name(int seed, int world, int number) =>
    'world $world, room $number, seed $seed';

/// Puts rooms together from segments, as in "Building a room" in
/// `docs/levels.md`.
///
/// A room depends only on the seed of the run, its world and its number, so
/// they can be built in any order.
class RoomBuilder {
  /// The order of [segments] and [safeRooms] does not matter.
  RoomBuilder(
    this._balance, {
    required Iterable<Segment> segments,
    Iterable<SafeRoom> safeRooms = const [],
  }) : _segments = segments.toList()..sort((a, b) => a.id.compareTo(b.id)),
       _safeRooms = {
         for (final room in safeRooms) (room.world, room.number): room,
       } {
    if (_balance.worldCount > _mostWorlds) {
      throw ArgumentError('more than $_mostWorlds worlds');
    }
    final levels = _balance.levels;
    String? last;
    for (final segment in _segments) {
      final id = segment.id;
      void refuse(String problem) =>
          throw ArgumentError('segment $id: $problem');
      if (segment.isSpacer) throw ArgumentError('a spacer is not a segment');
      if (id == last) refuse('there are two');
      if (segment.weight < 1) refuse('weight must be 1 or more');
      if (segment.maxPerRoom < 1) refuse('maxPerRoom must be 1 or more');
      if (segment.maxWorld case final last? when last < segment.minWorld) {
        refuse('maxWorld must be ${segment.minWorld} or more');
      }
      // Written so that a value that is not a number fails too.
      if (!(segment.depth >= levels.leastSegmentDepth &&
          segment.depth <= levels.mostSegmentDepth)) {
        refuse(
          'depth must be ${levels.leastSegmentDepth} to '
          '${levels.mostSegmentDepth} m',
        );
      }
      last = id;
    }
  }

  final Balance _balance;

  /// By ID.
  final List<Segment> _segments;
  final Map<(int, int), SafeRoom> _safeRooms;
  final Map<(int, RoomPurpose?), _Stock> _stocks = {};

  /// The world and the number in it of a room of a run, counted from 0. After
  /// the last world comes Endless, world 0.
  (int world, int room) roomOfRun(int index) {
    RangeError.checkNotNegative(index, 'index');
    final world = index ~/ roomsPerWorld + 1;
    return world > _balance.worldCount
        ? (0, index - _balance.worldCount * roomsPerWorld + 1)
        : (world, index % roomsPerWorld + 1);
  }

  /// The place of the first room of a [world] in a run that goes through all
  /// worlds: the other way round from [roomOfRun]. 0 is Endless.
  int firstRoomOf(int world) {
    RangeError.checkValueInInterval(world, 0, _balance.worldCount, 'world');
    return (world == 0 ? _balance.worldCount : world - 1) * roomsPerWorld;
  }

  /// Builds a room of the run with this [seed], from 0 to 2^32 - 1. The [room]
  /// is 1 to [roomsPerWorld], or in Endless, [world] 0, any number from 1 to
  /// 2^24 - 1.
  ///
  /// Throws a [RoomBuildException] if all tries fail and there is no safe room.
  BuiltRoom build({required int seed, required int world, required int room}) {
    final work = begin(seed: seed, world: world, room: room);
    while (true) {
      if (work.tryOnce() case final built?) return built;
    }
  }

  /// The same as [build], but one try at a time, so that the work can be spread
  /// over many frames. The room is the same.
  RoomWork begin({required int seed, required int world, required int room}) {
    RangeError.checkValueInInterval(world, 0, _balance.worldCount, 'world');
    RangeError.checkValueInInterval(
      room,
      1,
      world == 0 ? _roomsPerWorld - 1 : roomsPerWorld,
      'room',
    );
    final random = SeededRandom(
      seed,
      stream: _streams + world * _roomsPerWorld + room,
    );
    final purpose = purposeOf(world, room);
    final stock = _stocks[(world, purpose)] ??= _Stock(
      RoomRecipe(world, purpose, _balance),
      _segments,
      purpose,
      _balance.levels.paceSlack,
    );
    return RoomWork._(
      _balance,
      _Attempt(_balance, random, stock, world, room),
      seed,
      _safeRooms[(world, world == 0 ? 1 : room)],
    );
  }
}

/// A room that is being built. Made by [RoomBuilder.begin].
class RoomWork {
  RoomWork._(this._balance, this._attempt, this._seed, this._safe);

  final Balance _balance;
  final _Attempt _attempt;
  final int _seed;
  final SafeRoom? _safe;
  int _tries = 0;

  /// Makes one try. Gives the room if that worked, or the safe room if it was
  /// the last try, and null if there are tries left. Do not call it again once
  /// it gave a room.
  ///
  /// Throws a [RoomBuildException] if all tries failed and there is no safe
  /// room.
  BuiltRoom? tryOnce() {
    final most = _balance.levels.roomTries;
    final world = _attempt._world;
    final number = _attempt._number;
    if (_tries < most) {
      _tries++;
      // Each try goes on where the last one stopped in the random numbers.
      final built = _attempt.run();
      if (built != null) {
        return BuiltRoom(
          room: built,
          seed: _seed,
          number: number,
          tries: _tries,
          isSafe: false,
        );
      }
      if (_tries < most) return null;
    }
    final safe = _safe;
    if (safe == null) {
      throw RoomBuildException(
        '${_name(_seed, world, number)}: $most tries failed, and there is no '
        'safe room',
      );
    }
    return BuiltRoom(
      room: fillRoom(world, number, safe.segments, _balance),
      seed: _seed,
      number: number,
      tries: most,
      isSafe: true,
    );
  }
}

/// Keeps the rooms of a seed apart from its other uses. The run uses streams
/// from 2^31 on for its glass.
const _streams = 0x40000000;
const _roomsPerWorld = 0x1000000;
const _mostWorlds = 0x3f;

/// A segment and what it adds to each goal of a recipe.
class _Entry {
  _Entry(this.segment, RoomRecipe recipe)
    : amounts = [for (final goal in recipe.goals) goal.amountIn(segment)],
      obstacles = [
        for (final item
            in segment.items.whereType<ObstacleItem>().toList()
              ..sort((a, b) => a.y.compareTo(b.y)))
          item.type,
      ],
      canEnd = recipe.canEnd(segment);

  final Segment segment;
  final List<int> amounts;

  /// From top to bottom.
  final List<ObstacleType> obstacles;
  final bool canEnd;

  /// How often it is in the room so far.
  int used = 0;
}

/// The segments for one kind of room, and how far a try has come with them.
class _Stock {
  _Stock(this.recipe, List<Segment> segments, this.purpose, this._paceSlack)
    : _amounts = List.filled(recipe.goals.length, 0),
      _amountsAtStart = List.filled(recipe.goals.length, 0) {
    for (final segment in segments) {
      if (!segment.isIn(recipe.segmentWorld)) continue;
      final entry = _Entry(segment, recipe);
      var isWithinMost = true;
      for (final (i, goal) in recipe.goals.indexed) {
        final most = goal.most;
        if (most != null && entry.amounts[i] > most) isWithinMost = false;
      }
      if (isWithinMost) entries.add(entry);
    }
    double most(double Function(_Entry entry) of) =>
        entries.fold(0, (most, entry) => math.max(most, of(entry)));
    for (var i = 0; i < recipe.goals.length; i++) {
      _mostInOne.add(most((entry) => entry.amounts[i].toDouble()));
      _mostPerMetre.add(
        most((entry) => entry.amounts[i] / entry.segment.depth),
      );
    }
  }

  final RoomRecipe recipe;
  final RoomPurpose? purpose;
  final double _paceSlack;
  final List<_Entry> entries = [];

  /// Used again for every pick.
  final List<_Entry> choices = [];

  /// How much there is of each goal so far.
  final List<int> _amounts;

  /// The part of that which was there before the even spread began.
  final List<int> _amountsAtStart;

  /// The most of each goal that a segment has, and that a metre can add.
  final List<double> _mostInOne = [];
  final List<double> _mostPerMetre = [];

  bool get needsEnd => recipe.hasEndStar || recipe.hasHeart;

  /// Begins a room that has nothing, or only its [end].
  void start(_Entry? end) {
    _amounts.fillRange(0, _amounts.length, 0);
    for (final entry in entries) {
      entry.used = 0;
    }
    if (end != null) take(end);
    spreadFromHere();
  }

  /// The spread is even over what comes after this.
  void spreadFromHere() => _amountsAtStart.setAll(0, _amounts);

  void take(_Entry entry) {
    entry.used++;
    for (var i = 0; i < _amounts.length; i++) {
      _amounts[i] += entry.amounts[i];
    }
  }

  /// Whether the goals can still be met with [entry], judged one by one. After
  /// it, [below] metres are left to fill, of [height] since the spread began.
  ///
  /// Unless [height] is null, each goal must also stay close to an even spread
  /// (see [LevelBalance.paceSlack]). Without that, most tries
  /// end with too many metres for too few panes, or the other way round.
  bool fits(_Entry entry, double below, double? height) {
    final done = height == null ? null : 1 - below / height;
    for (var i = 0; i < _amounts.length; i++) {
      final goal = recipe.goals[i];
      final RoomGoal(:least, :most) = goal;
      final share = done == null ? null : goal.shareAt(done);
      final amount = _amounts[i] + entry.amounts[i];
      final atStart = _amountsAtStart[i];
      final slack = _paceSlack * _mostInOne[i];
      if (amount + _mostPerMetre[i] * below < least - _rounding ||
          (share != null &&
              amount < atStart + (least - atStart) * share - slack)) {
        return false;
      }
      if (most != null &&
          (amount > most ||
              (share != null &&
                  amount > atStart + (most - atStart) * share + slack))) {
        return false;
      }
    }
    return true;
  }
}

/// The tries for one room.
class _Attempt {
  _Attempt(this._balance, this._random, this._stock, this._world, this._number)
    : _speed = speedOf(_world, _number, _balance),
      _depth = depthOf(_world, _number, _balance);

  final Balance _balance;
  final SeededRandom _random;
  final _Stock _stock;
  final int _world;
  final int _number;
  final double _speed;

  /// How deep the room must be.
  final double _depth;

  /// Makes a room, or gives null if it cannot be finished.
  LevelRoom? run() {
    // The end is chosen first, because all else must leave space for it.
    _Entry? end;
    if (_stock.needsEnd) {
      end = _pick((entry) => entry.canEnd, (_) => true);
      if (end == null) return null;
    }
    _stock.start(end);

    final least = _balance.levels.leastSegmentDepth;
    final endDepth = end?.segment.depth ?? 0;
    final start = startSpacer(_speed, _balance);
    var height = _depth - start.depth - endDepth;
    final beginning = FairBeginning(
      _balance,
      world: _world,
      purpose: _stock.purpose,
      speed: _speed,
    )..add(start);
    final picked = <Segment>[];
    _Entry? last;
    final recipe = _stock.recipe;
    var seen = const <ObstacleType>{};
    var isShowing = recipe.isMeet && recipe.shown.isNotEmpty;
    var used = start.depth;

    bool isAllowed(_Entry entry) {
      // Rule R4 for the last one.
      if (entry == end || entry == last) return false;
      if (entry.used >= entry.segment.maxPerRoom) return false;
      if (isShowing) {
        // The first segment must already show something.
        if (last == null && entry.obstacles.isEmpty) return false;
        if (recipe.showMore(seen, entry.obstacles) == null) return false;
      }
      final below = _depth - (used + entry.segment.depth + endDepth);
      return below >= 0 &&
          _stock.fits(
            entry,
            below < least ? 0 : below,
            isShowing ? null : height,
          );
    }

    bool add(_Entry entry) {
      for (final item in entry.segment.items) {
        if (item is DoorItem &&
            !recipe.isDoorLateEnough(used + item.y, _speed)) {
          return false;
        }
      }
      return beginning.add(entry.segment);
    }

    while (_depth - (used + endDepth) >= least) {
      final next = _pick(isAllowed, add);
      if (next == null) return null;
      _stock.take(next);
      picked.add(next.segment);
      used += next.segment.depth;
      last = next;
      if (isShowing) {
        seen = recipe.showMore(seen, next.obstacles)!;
        isShowing = seen.length < recipe.shown.length;
        // What is shown alone takes space, so the rest is spread after it.
        _stock.spreadFromHere();
        height = _depth - used - endDepth;
      }
    }
    if (end != null) picked.add(end.segment);

    final room = fillRoom(_world, _number, picked, _balance);
    return checkRoom(room, _balance).isEmpty && recipe.problemsOf(room).isEmpty
        ? room
        : null;
  }

  /// Picks by weight among the entries that are [allowed]. One that [add]
  /// refuses is left out, and another is picked.
  _Entry? _pick(
    bool Function(_Entry entry) allowed,
    bool Function(_Entry entry) add,
  ) {
    final choices = _stock.choices..clear();
    var total = 0;
    for (final entry in _stock.entries) {
      if (!allowed(entry)) continue;
      choices.add(entry);
      total += entry.segment.weight;
    }
    while (choices.isNotEmpty) {
      var left = _random.nextInt(total);
      var i = 0;
      while (left >= choices[i].segment.weight) {
        left -= choices[i++].segment.weight;
      }
      final entry = choices[i];
      if (add(entry)) return entry;
      choices.removeAt(i);
      total -= entry.segment.weight;
    }
    return null;
  }
}

const _rounding = 1e-9;

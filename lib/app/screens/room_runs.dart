import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show AssetBundle;
import 'package:smashwell_core/smashwell_core.dart';

/// Makes the runs of the gate 2 build from the one hand-made room in
/// `assets/levels/w01_room.json`. The room builder replaces this (T021).
///
/// The room repeats. Each repeat falls at the next world's speed, up to the
/// last world, and has fewer gems, down to the least that the file allows. It
/// is turned around the shaft and sometimes mirrored, so that it does not feel
/// copied. The seed decides how.
class RoomRuns {
  /// [shownWorld] only changes which world the state names, so how it looks.
  /// Speed and gems stay those of the file.
  RoomRuns(
    Balance balance,
    List<ShardLayout> glass,
    String roomFile, {
    int? shownWorld,
  }) : this._(
         balance,
         glass,
         jsonDecode(roomFile) as Map<String, Object?>,
         shownWorld,
       );

  RoomRuns._(
    this._balance,
    this._glass,
    Map<String, Object?> file,
    this._shownWorld,
  ) : _room = _readRoom(file, _balance) {
    final repeat = file['repeat']! as Map<String, Object?>;
    final fewer = repeat['fewerGems']! as int;
    final least = repeat['leastGems']! as int;
    if (fewer < 0 || least < 1 || least > _room.gems.length) {
      throw FormatException('Impossible: $repeat');
    }
    _gems.add(_room.gems);
    while (fewer > 0 && _gems.last.length > least) {
      final gems = [..._gems.last];
      for (var i = 0; i < fewer && gems.length > least; i++) {
        _dropOne(gems, _room.depth);
      }
      _gems.add(gems);
    }
  }

  static Future<RoomRuns> load(
    AssetBundle bundle,
    Balance balance,
    List<ShardLayout> glass, {
    int? shownWorld,
  }) async => RoomRuns(
    balance,
    glass,
    await bundle.loadString(roomPath),
    shownWorld: shownWorld,
  );

  static const roomPath = 'assets/levels/w01_room.json';

  /// A stream of the seed that the rules do not use.
  static const _turnStream = 2;

  final Balance _balance;
  final List<ShardLayout> _glass;
  final RoomPlan _room;
  final int? _shownWorld;

  /// The gems of the first room, of the first repeat, and so on. The last one
  /// serves every repeat after it.
  final List<List<GemPlacement>> _gems = [];

  final Expando<int> _seeds = Expando();

  /// The same [seed] always gives the same rooms and glass.
  GameSim start(int seed) {
    final sim = WellGameSim(
      _balance,
      seed: seed,
      glass: _glass,
      rooms: rooms(seed),
    );
    _seeds[sim.state] = seed;
    return sim;
  }

  /// The seed of a run made by [start]. Also works for a [GameSim] around it
  /// that passes on its state.
  int? seedOf(GameSim sim) => _seeds[sim.state];

  RoomSource rooms(int seed) {
    final random = SeededRandom(seed, stream: _turnStream);
    return (index) {
      final angle = random.nextDouble() * 2 * math.pi;
      final side = random.nextInt(2) == 0 ? 1 : -1;
      final cos = math.cos(angle);
      final sin = math.sin(angle);
      return RoomPlan(
        world: _shownWorld ?? _room.world,
        depth: _room.depth,
        speed: _balance.worldSpeed(math.min(_room.world + index, worldCount)),
        panes: _room.panes,
        gems: [
          for (final gem in _gems[math.min(index, _gems.length - 1)])
            GemPlacement(
              kind: gem.kind,
              x: side * (gem.x * cos - gem.z * sin),
              depth: gem.depth,
              z: gem.x * sin + gem.z * cos,
            ),
        ],
      );
    };
  }

  /// Takes out the gem whose neighbours are closest together, so that no long
  /// stretch without gems appears. The neighbours of the first and the last are
  /// in the rooms before and after. [gems] go from top to bottom.
  static void _dropOne(List<GemPlacement> gems, double roomDepth) {
    final count = gems.length;
    double hole(int i) =>
        (gems[(i + 1) % count].depth - gems[(i - 1) % count].depth) % roomDepth;
    var best = 0;
    for (var i = 1; i < count; i++) {
      if (hole(i) < hole(best)) best = i;
    }
    gems.removeAt(best);
  }

  /// Joins the segments of the file. Only what world 1 needs is known here.
  static RoomPlan _readRoom(Map<String, Object?> room, Balance balance) {
    final world = room['world']! as int;
    final shaft = balance.physics.shaftRadius;
    final panes = <PanePlacement>[];
    final gems = <GemPlacement>[];
    var top = 0.0;
    for (final segment in _objects(room, 'segments')) {
      final length = _number(segment, 'depth');
      for (final item in _objects(segment, 'items')) {
        final y = _number(item, 'y');
        if (y < 0 || y > length) {
          throw FormatException('Outside its segment: $item');
        }
        switch (item['type']) {
          case 'flatPane':
            panes.add(PanePlacement(type: PaneType.flat, depth: top + y));
          case 'gem':
            final gem = GemPlacement(
              kind: GemKind.values.byName(item['kind']! as String),
              x: _number(item, 'x') * shaft,
              depth: top + y,
              z: _number(item, 'z') * shaft,
            );
            final reach = math.sqrt(gem.x * gem.x + gem.z * gem.z);
            if (reach + balance.physics.gemRadius > shaft) {
              throw FormatException('Outside the shaft: $item');
            }
            gems.add(gem);
          default:
            throw FormatException('Unknown type: $item');
        }
      }
      top += length;
    }
    gems.sort((a, b) => a.depth.compareTo(b.depth));
    if (top != balance.roomDepth(world)) {
      throw FormatException('The room is $top m deep');
    }
    return RoomPlan(
      world: world,
      depth: top,
      speed: balance.worldSpeed(world),
      panes: panes,
      gems: gems,
    );
  }

  static Iterable<Map<String, Object?>> _objects(
    Map<String, Object?> parent,
    String key,
  ) => (parent[key]! as List<Object?>).cast();

  static double _number(Map<String, Object?> parent, String key) =>
      (parent[key]! as num).toDouble();
}

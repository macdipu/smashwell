import 'dart:collection';
import 'dart:math' as math;

import 'package:smashwell_core/src/balance/balance.dart';
import 'package:smashwell_core/src/random/seeded_random.dart';
import 'package:smashwell_core/src/sim/aim.dart';
import 'package:smashwell_core/src/sim/convex_outline.dart';
import 'package:smashwell_core/src/sim/fixed_step.dart';
import 'package:smashwell_core/src/sim/game_event.dart';
import 'package:smashwell_core/src/sim/game_sim.dart';
import 'package:smashwell_core/src/sim/game_state.dart';
import 'package:smashwell_core/src/sim/kinds.dart';
import 'package:smashwell_core/src/sim/room_plan.dart';
import 'package:smashwell_core/src/sim/shard_layout.dart';
import 'package:smashwell_core/src/sim/sweep.dart';
import 'package:smashwell_core/src/sim/throw_limit.dart';

/// The real rules of a run.
///
/// To make a run, load the files and say what each room holds. This one repeats
/// a room that looks like world 1, each time at the next world's speed:
///
/// ```dart
/// final sim = WellGameSim(
///   balance,
///   seed: 7,
///   glass: [for (final text in shardTexts) ShardLayout.parse(text)],
///   rooms: (index) => RoomPlan(
///     world: 1,
///     depth: balance.roomDepth(1),
///     speed: balance.worldSpeed(math.min(index + 1, balance.worldCount)),
///     panes: const [PanePlacement(type: PaneType.flat, depth: 16)],
///     gems: const [
///       GemPlacement(kind: GemKind.amber, x: 0.8, depth: 20, z: 0),
///     ],
///   ),
/// );
/// sim.throwBall(Aim(x: 0.1, depth: 1, z: 0));
/// final events = sim.step(); // 60 times a second
/// ```
///
/// Not there yet: going on after an ad.
class WellGameSim implements GameSim {
  /// The same seed, [rooms] and input always give the same run. [glass] has
  /// the break patterns of every type of pane used.
  WellGameSim(
    this._balance, {
    required this._seed,
    required Iterable<ShardLayout> glass,
    required RoomSource rooms,
  }) : _roomSource = rooms,
       _limit = ThrowLimit(_balance.maxThrowsPerSecond),
       _taps = List.filled(_balance.maxThrowsPerSecond, null) {
    _sortGlass(glass);
    _addRoom();
    _enterRoom();
    _addRoomsAhead();
    _state.ballCount = _balance.startBalls;
  }

  final Balance _balance;
  final RoomSource _roomSource;

  /// Decides how panes look.
  final int _seed;

  /// The break patterns of each type of pane, by number.
  final Map<PaneType, List<ShardLayout>> _glass = {};

  /// Rooms added but not entered yet. Their things are already in the state.
  final Queue<RoomPlan> _roomsAhead = Queue();
  int _roomsAdded = 0;

  /// Where the last added room ends.
  double _addedDepth = 0;

  /// The room that the camera is in, and how far it has fallen there, counted
  /// in steps at normal speed. Without Feather these are whole numbers, so
  /// adding them up is exact.
  late RoomPlan _room;
  double _fallenSteps = 0;

  final ThrowLimit _limit;
  final _state = MutableGameState();
  final List<GameEvent> _events = [];

  /// Throws asked for since the last step. More than this many could never be
  /// allowed in one step.
  final List<Aim?> _taps;
  int _tapCount = 0;
  int _nextBallId = 0;

  /// Whether to use the held power-up in the next step.
  bool _wantsPowerUp = false;

  /// The count when the camera entered the room.
  late int _ballsAtStart = _balance.startBalls;

  /// What last took balls away. With no balls left, it took the last ones.
  RunEndReason _lastLoss = RunEndReason.outOfBalls;

  /// Until this step, a crash does not count.
  int _graceEnd = 0;

  /// Panes, gems and power-ups never share an ID.
  int _nextThingId = 1;

  /// Steps in which a rotating pane turns once, and in which knocked rods swing
  /// there and back. They need not be whole numbers.
  late final double _turnSteps =
      _balance.beatSeconds(_balance.rotatingTurnBeats) * stepsPerSecond;
  late final double _swingSteps =
      _balance.beatSeconds(_balance.rodSwingBeats) * stepsPerSecond;
  late final double _mostSwing = _balance.rodSwingDegrees * math.pi / 180;

  late final double _circleSteps =
      _balance.beatSeconds(_balance.circlingGemTurnBeats) * stepsPerSecond;

  /// Beats from the first closing of an iris pane to the next.
  late final double _irisBeats =
      _balance.irisClosedBeats + _balance.irisOpenBeats;
  late final double _irisSteps =
      _balance.beatSeconds(_irisBeats) * stepsPerSecond;

  /// Metres from the middle of an iris pane to the sides of its opening.
  late final double _widestIris = _balance.irisSize * _physics.shaftRadius;

  /// Steps until a door is wide enough open for the camera.
  late final int _openSteps = stepsIn(_balance.levels.doorOpenSeconds);

  /// The half of a door towards +x, seen from the middle of its straight edge.
  /// A half only moves outwards, so inside the shaft it is all there is on its
  /// side, and its round edge can never be met.
  late final ConvexOutline _doorHalf = ConvexOutline([
    (0, -2 * _physics.shaftRadius),
    (2 * _physics.shaftRadius, -2 * _physics.shaftRadius),
    (2 * _physics.shaftRadius, 2 * _physics.shaftRadius),
    (0, 2 * _physics.shaftRadius),
  ]);

  /// Which half the last [_timeToDoor] found: 1 towards +x, -1 towards -x.
  double _doorSide = 1;

  /// Which rod the last [_timeToRods] found.
  int _rodFound = -1;

  /// The shard found by the last [_timeToPane], or -1 for a pane that fills the
  /// shaft.
  int _shardFound = -1;

  PhysicsBalance get _physics => _balance.physics;

  /// How far from the middle of the shaft the middle of a ball can be.
  double get _reach => _physics.shaftRadius - _physics.ballRadius;

  @override
  GameState get state => _state;

  @override
  void throwBall(Aim aim) {
    if (_tapCount < _taps.length) _taps[_tapCount++] = aim;
  }

  @override
  void usePowerUp() => _wantsPowerUp = true;

  @override
  void continueRun() {}

  @override
  List<GameEvent> step() {
    if (_state.phase == RunPhase.ended) {
      _state.previousCameraDepth = _state.cameraDepth;
      _stopParts();
      return const [];
    }
    // First, because it can throw. Nothing has moved then, so the caller can
    // try again. A ball does not move in the step in which it is thrown, so
    // this is also in time for the balls of the step before.
    _addRoomsAhead();
    _removePassed();
    _state.step++;
    if (_state.step == 1) {
      _events
        ..add(WorldEntered(world: _state.world))
        ..add(RoomEntered(world: _state.world, room: _state.room));
    }
    _moveParts();
    _updatePowerUp();
    _fallenSteps += _fallShare;
    if (_fallenSteps >= _room.steps) {
      // With Feather a room may end in the middle of a step. The rest of the
      // step belongs to the next room, so that no time is lost.
      _fallenSteps -= _room.steps;
      _events.add(
        RoomEnded(
          world: _state.world,
          room: _state.room,
          ballsAtStart: _ballsAtStart,
          ballsAtEnd: _state.ballCount,
        ),
      );
      _ballsAtStart = _state.ballCount;
      final world = _state.world;
      _enterRoom();
      if (_state.world != world) _events.add(WorldEntered(world: _state.world));
      _events.add(RoomEntered(world: _state.world, room: _state.room));
    }
    _state
      ..previousCameraDepth = _state.cameraDepth
      ..cameraDepth =
          _state.roomStartDepth + _fallenSteps * _room.depth / _room.steps;
    for (var i = 0; i < maxLiveBalls; i++) {
      final ball = _state.balls[i];
      if (ball.active) _moveBall(ball);
    }
    _throwBalls();
    _passGems();
    _passPanes();
    _passDoors();
    _passRods();
    _endIfOver();
    if (_events.isEmpty) return const [];
    final happened = List<GameEvent>.unmodifiable(_events);
    _events.clear();
    return happened;
  }

  /// Sorts the break patterns, so the order they are given in does not matter.
  void _sortGlass(Iterable<ShardLayout> glass) {
    for (final layout in glass) {
      if (layout.radius != _physics.shaftRadius) {
        throw ArgumentError(
          'The ${layout.type.name} glass has radius ${layout.radius}, but the '
          'shaft has ${_physics.shaftRadius}',
        );
      }
      if (layout.type == PaneType.iris) {
        final blades = _balance.irisBlades;
        if (layout.shardAcross(blades) case final id?) {
          throw ArgumentError(
            'Shard $id of iris glass, pattern ${layout.pattern}, is not in one '
            'of ${blades.count} blades',
          );
        }
      }
      (_glass[layout.type] ??= []).add(layout);
    }
    for (final MapEntry(key: type, value: layouts) in _glass.entries) {
      layouts.sort((a, b) => a.pattern.compareTo(b.pattern));
      for (var i = 1; i < layouts.length; i++) {
        if (layouts[i].pattern == layouts[i - 1].pattern) {
          throw ArgumentError(
            'Two shard files for ${type.name} glass, pattern '
            '${layouts[i].pattern}',
          );
        }
      }
    }
  }

  /// Moves panes, gems, doors and rods on to this step. Balls then meet them
  /// where they are, as if they stood still for the step. Only for circling
  /// gems does a ball take the movement into account.
  void _moveParts() {
    final panes = _state.livePanes;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      if (pane.type == PaneType.iris) {
        // Like a rotating pane, it stops when it breaks.
        pane.isWhole
            ? pane.openTo(_irisOpening)
            : pane.previousOpening = pane.opening;
        continue;
      }
      if (pane.type != PaneType.rotating) continue;
      if (pane.isWhole) {
        _turnPane(pane, change: 2 * math.pi / _turnSteps);
      } else {
        // It stopped when it broke, so a way that is clear stays clear.
        pane.previousAngle = pane.angle;
      }
    }
    final gems = _state.liveGems;
    final gemAngle = _partOf(_circleSteps) * 2 * math.pi;
    for (var i = 0; i < gems.length; i++) {
      if (gems[i].isCircling) gems[i].circleTo(gemAngle);
    }
    final doors = _state.liveDoors;
    for (var i = 0; i < doors.length; i++) {
      final door = doors[i]..previousSlide = doors[i].slide;
      if (door.openedStep < 0) continue;
      final steps = _state.step - door.openedStep;
      door.slide = math.min(
        _physics.shaftRadius,
        _physics.cameraRadius * steps / _openSteps,
      );
    }
    final allRods = _state.liveRods;
    for (var i = 0; i < allRods.length; i++) {
      final rods = allRods[i];
      if (rods.knockedStep < 0 || rods.isBroken) {
        rods.previousSwing = rods.swing;
        continue;
      }
      final done = (_state.step - rods.knockedStep) / _swingSteps;
      rods.swingTo(done < 1 ? _mostSwing * math.sin(math.pi * done) : 0);
      if (done >= 1) rods.knockedStep = -1;
    }
  }

  /// After the end of the run nothing moves any more, so the last two positions
  /// of every part are the same.
  void _stopParts() {
    final panes = _state.livePanes;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      pane
        ..previousAngle = pane.angle
        ..previousOpening = pane.opening;
    }
    final gems = _state.liveGems;
    for (var i = 0; i < gems.length; i++) {
      gems[i].keepPlace();
    }
    final doors = _state.liveDoors;
    for (var i = 0; i < doors.length; i++) {
      doors[i].previousSlide = doors[i].slide;
    }
    final allRods = _state.liveRods;
    for (var i = 0; i < allRods.length; i++) {
      allRods[i].previousSwing = allRods[i].swing;
    }
  }

  /// Turns a rotating pane to where it is in this step. All of them turn
  /// together, from the start of the run.
  void _turnPane(MutablePane pane, {required double change}) {
    final start = _angleOf(pane.x, pane.z);
    final angle = start + _partOf(_turnSteps) * 2 * math.pi;
    pane.turnTo(angle < 2 * math.pi ? angle : angle - 2 * math.pi, change);
  }

  /// How much is done of something that begins anew every [steps], counted
  /// from the start of the run. From 0 to below 1.
  double _partOf(double steps) {
    final times = _state.step / steps;
    return times - times.floor();
  }

  /// How far iris panes are open in this step. They are closed first and then
  /// open. At each change they are just as wide as the camera, so that it fits
  /// for exactly the beats of the balance.
  double get _irisOpening {
    final openBeats = _balance.irisOpenBeats;
    final done = _partOf(_irisSteps) * _irisBeats;
    // From the middle of the open beats, the nearest one.
    final away = (done - (_balance.irisClosedBeats + openBeats / 2)).abs();
    final beats = math.min(away, _irisBeats - away);
    final change = (openBeats / 2 - beats) / _balance.irisMoveBeats;
    final opening = _physics.cameraRadius + change * _widestIris;
    return opening.clamp(0.0, _widestIris);
  }

  /// Counts down the active power-up, and starts the held one if asked to. That
  /// one takes the place of one that is still active.
  void _updatePowerUp() {
    final wanted = _wantsPowerUp ? _state.heldPowerUp : null;
    _wantsPowerUp = false;
    if (_state.activePowerUp case final active?) {
      _state.activePowerUpStepsLeft--;
      if (_state.activePowerUpStepsLeft == 0 || wanted != null) {
        _state
          ..activePowerUp = null
          ..activePowerUpStepsLeft = 0;
        _events.add(PowerUpEnded(kind: active));
      }
    }
    if (wanted != null) {
      _state
        ..heldPowerUp = null
        ..activePowerUp = wanted
        ..activePowerUpStepsLeft = stepsIn(_balance.powerUpSeconds(wanted));
      _events.add(PowerUpUsed(kind: wanted));
    }
    _setFallSpeed();
  }

  /// The part of the normal speed at which the camera falls.
  double get _fallShare => _state.activePowerUp == PowerUpKind.feather
      ? _balance.featherSpeedFactor
      : 1;

  /// Whether balls explode in this step, whenever they were thrown.
  bool get _isBursting => _state.activePowerUp == PowerUpKind.burst;

  /// Whether throws in this step are free.
  bool get _isRaining => _state.activePowerUp == PowerUpKind.rain;

  void _setFallSpeed() => _state.fallSpeed =
      _room.depth * stepsPerSecond / _room.steps * _fallShare;

  /// Moves on to the next room, which begins in this step.
  void _enterRoom() {
    final isFirst = _state.step == 0;
    final room = _room = _roomsAhead.removeFirst();
    final start = _state.roomEndDepth;
    _state
      ..room = isFirst || room.world != _state.world ? 1 : _state.room + 1
      ..world = room.world
      ..roomStartDepth = start
      ..roomEndDepth = start + room.depth;
    _setFallSpeed();
  }

  /// Keeps the whole next room ready, so that it can be drawn from afar, and
  /// everything that a ball thrown now could reach.
  void _addRoomsAhead() {
    final seconds = _physics.ballLifeSeconds;
    final fastest = _physics.ballSpeedRelativeToCamera + _state.fallSpeed;
    final reach =
        fastest * seconds + _physics.ballGravity * seconds * seconds / 2;
    while (_roomsAhead.isEmpty || _addedDepth < _state.cameraDepth + reach) {
      _addRoom();
    }
  }

  /// Asks for one more room and puts its things in the state. They are deeper
  /// than all before them, so the lists stay in order.
  void _addRoom() {
    final index = _roomsAdded;
    final room = _roomSource(index)..check();
    _checkFits(room, index);
    // Nothing below can fail, so a room is added wholly or not at all.
    _roomsAdded++;
    // A stream for each room, and two numbers for each pane, so that a pane's
    // look depends only on the seed, its room and its place there.
    final random = SeededRandom(_seed, stream: _glassStreams + index);
    final panes = room.panes.toList()
      ..sort((a, b) => a.depth.compareTo(b.depth));
    // The ID of the first pane of each linked group.
    final links = <int, int>{};
    for (final pane in panes) {
      _addPane(pane, random, links);
    }
    final gems = room.gems.toList()..sort((a, b) => a.depth.compareTo(b.depth));
    for (final gem in gems) {
      _state.liveGems.add(
        MutableGem(
          id: _nextThingId++,
          kind: gem.kind,
          x: gem.x,
          depth: _addedDepth + gem.depth,
          z: gem.z,
          isCircling: gem.isCircling,
        ),
      );
    }
    final powerUps = room.powerUps.toList()
      ..sort((a, b) => a.depth.compareTo(b.depth));
    for (final item in powerUps) {
      _state.livePowerUps.add(
        MutablePowerUp(
          id: _nextThingId++,
          kind: item.kind,
          x: item.x,
          depth: _addedDepth + item.depth,
          z: item.z,
        ),
      );
    }
    // Last, so that they change no ID in a room without them.
    final doors = room.doors.toList()
      ..sort((a, b) => a.depth.compareTo(b.depth));
    for (final door in doors) {
      _state.liveDoors.add(
        MutableDoor(
          id: _nextThingId++,
          depth: _addedDepth + door.depth,
          buttonX: door.buttonX,
          buttonDepth: _addedDepth + door.buttonDepth,
          buttonZ: door.buttonZ,
        ),
      );
    }
    final allRods = room.rods.toList()
      ..sort((a, b) => a.depth.compareTo(b.depth));
    for (final rods in allRods) {
      _state.liveRods.add(
        MutableRods(
          id: _nextThingId++,
          depth: _addedDepth + rods.depth,
          turn: rods.turn,
          hitsLeft: _balance.rodHits,
          hinge: _physics.shaftRadius,
          length: _balance.rodLength,
          count: _balance.rodCount,
        ),
      );
    }
    final winds = room.winds.toList()
      ..sort((a, b) => a.depth.compareTo(b.depth));
    for (final wind in winds) {
      _state.liveWinds.add(
        MutableWind(
          id: _nextThingId++,
          depth: _addedDepth + wind.depth,
          bottomDepth: _addedDepth + wind.depth + wind.height,
          turn: wind.turn,
        ),
      );
    }
    _roomsAhead.add(room);
    _addedDepth += room.depth;
  }

  /// Refuses a room of an unknown world, with glass that has no shard file,
  /// with an opening that its glass does not have, with a linked group that is
  /// too small or too large, or with a gem, power-up or button that is not
  /// wholly inside the shaft.
  void _checkFits(RoomPlan room, int index) {
    if (room.world > _balance.worldCount) {
      throw ArgumentError(
        'room $index: world must be 0 to ${_balance.worldCount}, not '
        '${room.world}',
      );
    }
    for (final (i, pane) in room.panes.indexed) {
      if (!_glass.containsKey(pane.type)) {
        throw ArgumentError(
          'room $index, pane $i: type is ${pane.type.name}, but this run was '
          'given no shard file for ${pane.type.name} glass',
        );
      }
      if (pane.type == PaneType.gap &&
          !_balance.isGapPlace(pane.gapX, pane.gapZ)) {
        throw ArgumentError(
          'room $index, pane $i: the opening is at x ${pane.gapX} and z '
          '${pane.gapZ}, but it must be '
          '${_balance.gapDistance * _physics.shaftRadius} m from the axis',
        );
      }
      if (pane.type == PaneType.rotating &&
          !_balance.isRotatingPlace(pane.gapX, pane.gapZ)) {
        throw ArgumentError(
          'room $index, pane $i: the opening starts at x ${pane.gapX} and z '
          '${pane.gapZ}, but it must be '
          '${2 * _balance.rotatingDistance * _physics.shaftRadius} m from the '
          'axis',
        );
      }
    }
    final groups = <int, int>{};
    for (final pane in room.panes) {
      if (pane.group case final group?) {
        groups[group] = (groups[group] ?? 0) + 1;
      }
    }
    for (final MapEntry(key: group, value: count) in groups.entries) {
      final least = _balance.leastLinkedPanes;
      final most = _balance.mostLinkedPanes;
      if (count < least || count > most) {
        throw ArgumentError(
          'room $index: the linked group $group has $count panes, but it must '
          'have $least to $most',
        );
      }
    }
    for (final (i, door) in room.doors.indexed) {
      _checkInside(
        'room $index, button of door $i',
        door.buttonX,
        door.buttonZ,
        _balance.buttonRadius,
      );
    }
    for (final (i, gem) in room.gems.indexed) {
      _checkInside('room $index, gem $i', gem.x, gem.z, _physics.gemRadius);
    }
    for (final (i, item) in room.powerUps.indexed) {
      _checkInside(
        'room $index, power-up $i',
        item.x,
        item.z,
        _physics.powerUpRadius,
      );
    }
  }

  void _checkInside(String name, double x, double z, double radius) {
    final reach = _physics.shaftRadius - radius + _rounding;
    if (x * x + z * z > reach * reach) {
      throw ArgumentError(
        '$name: x $x and z $z put it partly or wholly outside the shaft',
      );
    }
  }

  /// Gives a pane its pattern and turn. A gap or rotating pane does not use its
  /// second random number, but takes it, so that the panes after it stay the
  /// same.
  void _addPane(PanePlacement pane, SeededRandom random, Map<int, int> links) {
    final choices = _glass[pane.type]!;
    // Not nextInt, which can use more than one number.
    final layout = choices[(random.nextDouble() * choices.length).floor()];
    final turn = random.nextDouble() * 2 * math.pi;
    final isRotating = pane.type == PaneType.rotating;
    final id = _nextThingId++;
    final group = pane.group;
    final added = MutablePane(
      id: id,
      type: pane.type,
      // Halfway from the axis to where the opening is at the start of a turn.
      // It is as far from here to the opening, so half a turn brings that to
      // the axis.
      x: isRotating ? pane.gapX / 2 : 0,
      depth: _addedDepth + pane.depth,
      z: isRotating ? pane.gapZ / 2 : 0,
      pattern: layout.pattern,
      angle: pane.type == PaneType.gap ? _angleOf(pane.gapX, pane.gapZ) : turn,
      hitsLeft: switch (pane.type) {
        PaneType.flat ||
        PaneType.gap ||
        PaneType.rotating ||
        PaneType.frosted ||
        PaneType.iris ||
        PaneType.linked => 1,
        PaneType.thick => _balance.thickPaneHits,
        PaneType.heart => _balance.heartPaneHits,
      },
      glass: layout,
      link: group == null ? null : links[group] ??= id,
      blades: pane.type == PaneType.iris ? _balance.irisBlades : null,
    );
    if (isRotating) _turnPane(added, change: 0);
    if (pane.type == PaneType.iris) {
      added
        ..openTo(_irisOpening)
        ..previousOpening = added.opening;
    }
    _state.livePanes.add(added);
  }

  /// The direction of ([x], [z]) from the axis, from 0 to a full turn like the
  /// turn of a pane. It brings an opening from +x to there.
  static double _angleOf(double x, double z) {
    final angle = math.atan2(z, x);
    return angle < 0 ? angle + 2 * math.pi : angle;
  }

  /// Drops what broke or what the camera reached in an earlier step. It had to
  /// stay listed until the caller had seen its events. A broken pane stays
  /// until the camera reaches it.
  void _removePassed() {
    final panes = _state.livePanes;
    while (panes.isNotEmpty && panes.first.depth <= _state.cameraDepth) {
      panes.removeAt(0);
    }
    final gems = _state.liveGems;
    for (var i = gems.length - 1; i >= 0; i--) {
      if (gems[i].isBroken || gems[i].depth <= _state.cameraDepth) {
        gems.removeAt(i);
      }
    }
    final powerUps = _state.livePowerUps;
    for (var i = powerUps.length - 1; i >= 0; i--) {
      if (powerUps[i].isCollected || powerUps[i].depth <= _state.cameraDepth) {
        powerUps.removeAt(i);
      }
    }
    final doors = _state.liveDoors;
    while (doors.isNotEmpty && doors.first.depth <= _state.cameraDepth) {
      doors.removeAt(0);
    }
    for (var i = 0; i < doors.length; i++) {
      final door = doors[i];
      if (door.buttonDepth <= _state.cameraDepth) door.isButtonPassed = true;
    }
    final rods = _state.liveRods;
    while (rods.isNotEmpty && rods.first.depth <= _state.cameraDepth) {
      rods.removeAt(0);
    }
    // Balls live on until they are their radius above the camera.
    final top = _state.cameraDepth - _physics.ballRadius;
    final winds = _state.liveWinds;
    while (winds.isNotEmpty && winds.first.bottomDepth <= top) {
      winds.removeAt(0);
    }
  }

  /// Handles gems that the camera has reached. They were not hit in time.
  void _passGems() {
    final gems = _state.liveGems;
    for (var i = 0; i < gems.length; i++) {
      final gem = gems[i];
      if (gem.depth > _state.cameraDepth) return;
      if (gem.isBroken) continue;
      _events.add(GemMissed(gemId: gem.id, kind: gem.kind));
      _setStreak(0);
    }
  }

  /// Handles panes that the camera has reached. Glass in its way always
  /// shatters, but costs nothing just after a crash.
  void _passPanes() {
    final panes = _state.livePanes;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      if (pane.depth > _state.cameraDepth) return;
      if (!pane.blocks(0, 0, _physics.cameraRadius)) continue;
      final lost = _payForCrash();
      if (lost != null) {
        _events.add(
          Crashed(
            paneId: pane.id,
            type: pane.type,
            ballsLost: lost,
            ballsLeft: _state.ballCount,
          ),
        );
      }
      final shards = pane.glass!.remaining(pane.released);
      // On the axis. Without a rotating pane, that is the middle.
      final isCentred = pane.type != PaneType.rotating;
      _release(
        pane,
        shards,
        BreakCause.crash,
        isCentred ? 0 : pane.glassX(0, 0),
        isCentred ? 0 : pane.glassZ(0, 0),
      );
      if (lost != null) _setStreak(0);
    }
  }

  /// Takes the balls of a crash and returns how many, or null if it does not
  /// count, because it comes just after another.
  int? _payForCrash() {
    if (_state.step < _graceEnd) return null;
    _graceEnd = _state.step + stepsIn(_balance.crashGraceSeconds);
    final lost = math.min(_state.ballCount, _balance.crashCost);
    _state.ballCount -= lost;
    if (lost > 0) _lastLoss = RunEndReason.crash;
    return lost;
  }

  /// Handles doors that the camera has reached. It bursts through one that is
  /// not open wide enough, so the fall always goes on.
  void _passDoors() {
    final doors = _state.liveDoors;
    for (var i = 0; i < doors.length; i++) {
      final door = doors[i];
      if (door.depth > _state.cameraDepth) return;
      final openedStep = door.openedStep;
      if (openedStep >= 0 && _state.step - openedStep >= _openSteps) continue;
      final lost = _payForCrash();
      if (lost != null) {
        _events.add(
          Crashed.door(
            paneId: door.id,
            ballsLost: lost,
            ballsLeft: _state.ballCount,
          ),
        );
      }
      door
        ..openedStep = _state.step
        ..slide = _physics.shaftRadius;
      _events.add(
        PaneBroken.door(
          paneId: door.id,
          cause: BreakCause.crash,
          x: 0,
          depth: door.depth,
          z: 0,
        ),
      );
      if (lost != null) _setStreak(0);
    }
  }

  /// Handles rods that the camera has reached. Those in its way break.
  void _passRods() {
    final allRods = _state.liveRods;
    final reach = _physics.cameraRadius + _balance.rodRadius + _rounding;
    for (var i = 0; i < allRods.length; i++) {
      final rods = allRods[i];
      if (rods.depth > _state.cameraDepth) return;
      if (rods.isBroken || rods.fromAxis > reach) continue;
      final lost = _payForCrash();
      if (lost != null) {
        _events.add(
          Crashed.rods(
            paneId: rods.id,
            ballsLost: lost,
            ballsLeft: _state.ballCount,
          ),
        );
      }
      rods.hitsLeft = 0;
      _events.add(
        PaneBroken.rods(
          paneId: rods.id,
          cause: BreakCause.crash,
          x: 0,
          depth: rods.depth,
          z: 0,
        ),
      );
      if (lost != null) _setStreak(0);
    }
  }

  void _setStreak(int streak) {
    _state.streak = streak;
    final level = _balance.streakLevel(streak);
    if (level == _state.streakLevel) return;
    _state.streakLevel = level;
    _events.add(
      StreakLevelChanged(level: level, ballsPerThrow: _state.ballsPerThrow),
    );
  }

  /// The run is over with no balls left and none in the air, because a flying
  /// ball could still hit a gem. During Rain the player can still throw.
  void _endIfOver() {
    if (_state.ballCount > 0 || _isRaining) return;
    for (var i = 0; i < maxLiveBalls; i++) {
      if (_state.balls[i].active) return;
    }
    _state
      ..phase = RunPhase.ended
      ..endReason = _lastLoss;
    _events.add(
      RunEnded(
        depth: _state.cameraDepth,
        world: _state.world,
        room: _state.room,
        steps: _state.step,
      ),
    );
  }

  /// Makes the throws asked for, as far as the rules allow. The rest are
  /// forgotten.
  void _throwBalls() {
    for (var i = 0; i < _tapCount; i++) {
      final aim = _taps[i]!;
      _taps[i] = null;
      if ((_isRaining || _state.ballCount >= _balance.throwCost) &&
          _limit.allows(_state.step)) {
        _limit.add(_state.step);
        _throw(aim);
      }
    }
    _tapCount = 0;
  }

  void _throw(Aim aim) {
    final count = _state.ballsPerThrow;
    // The circle is level, so no ball starts above the camera or below a pane,
    // and the balls land the full spread apart on a pane.
    final spread = count > 1 ? math.min(_physics.extraBallSpread, _reach) : 0.0;
    final speed = _physics.ballSpeedRelativeToCamera;
    for (var i = 0; i < count; i++) {
      final angle = i * 2 * math.pi / count;
      _freeBall()
        ..start(
          id: _nextBallId++,
          x: math.cos(angle) * spread,
          depth: _state.cameraDepth,
          z: math.sin(angle) * spread,
        )
        ..velocityX = aim.x * speed
        ..velocityDepth = aim.depth * speed + _state.fallSpeed
        ..velocityZ = aim.z * speed
        ..lastStep = _state.step + stepsIn(_physics.ballLifeSeconds);
    }
    final cost = _isRaining ? 0 : _balance.throwCost;
    if (cost > 0) {
      _state.ballCount -= cost;
      _lastLoss = RunEndReason.outOfBalls;
    }
    _events.add(
      BallThrown(ballsInThrow: count, cost: cost, ballsLeft: _state.ballCount),
    );
  }

  /// An unused place in the pool, or the oldest ball.
  MutableBall _freeBall() {
    final balls = _state.balls;
    var oldest = balls[0];
    for (var i = 0; i < maxLiveBalls; i++) {
      final ball = balls[i];
      if (!ball.active) return ball;
      if (ball.id < oldest.id) oldest = ball;
    }
    return oldest;
  }

  /// Moves a ball through one step, from contact to contact.
  void _moveBall(MutableBall ball) {
    ball.keepPosition();
    // Half before and half after moving gives the exact curve.
    final halfGravity = _physics.ballGravity / (2 * stepsPerSecond);
    ball.velocityDepth += halfGravity;
    final wind = _windAt(ball.depth);
    if (wind != null) _blow(ball, wind);
    var left = 1 / stepsPerSecond;
    for (var i = 0; i < _maxContacts; i++) {
      final used = _moveToContact(ball, left);
      left -= used;
      if (!ball.active) return;
      if (left <= 0) break;
    }
    ball.velocityDepth += halfGravity;
    if (wind != null) _blow(ball, wind);
    if (_state.step >= ball.lastStep ||
        ball.depth + _physics.ballRadius < _state.cameraDepth) {
      ball.active = false;
    }
  }

  /// The wind zone at this depth. Two never overlap.
  MutableWind? _windAt(double depth) {
    final winds = _state.liveWinds;
    for (var i = 0; i < winds.length; i++) {
      final wind = winds[i];
      if (depth < wind.depth) return null;
      if (depth < wind.bottomDepth) return wind;
    }
    return null;
  }

  /// Gives a ball the push of the wind in half a step.
  void _blow(MutableBall ball, MutableWind wind) {
    final push = _balance.windPush / (2 * stepsPerSecond);
    ball
      ..velocityX += push * wind.directionX
      ..velocityZ += push * wind.directionZ;
  }

  /// Moves a ball for [seconds], or up to the first thing it meets, and lets it
  /// hit that. Returns the time used.
  double _moveToContact(MutableBall ball, double seconds) {
    final radius = _physics.ballRadius;
    var first = timeToWall(
      x: ball.x,
      z: ball.z,
      vx: ball.velocityX,
      vz: ball.velocityZ,
      reach: _reach,
    );
    MutablePane? hitPane;
    var hitShard = -1;
    MutableGem? hitGem;
    MutablePowerUp? hitPowerUp;
    MutableDoor? hitButton;
    MutableDoor? hitDoor;
    var hitSide = 1.0;
    MutableRods? hitRods;
    var hitRod = -1;
    final panes = _state.livePanes;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      final time = _timeToPane(ball, pane, seconds);
      if (time < first) {
        first = time;
        hitPane = pane;
        hitShard = _shardFound;
      }
    }
    final gems = _state.liveGems;
    for (var i = 0; i < gems.length; i++) {
      final gem = gems[i];
      if (gem.isBroken) continue;
      final time = gem.isCircling
          ? _timeToCircling(ball, gem, seconds)
          : timeToSphere(
              dx: ball.x - gem.x,
              dDepth: ball.depth - gem.depth,
              dz: ball.z - gem.z,
              vx: ball.velocityX,
              vDepth: ball.velocityDepth,
              vz: ball.velocityZ,
              reach: _physics.gemRadius + radius,
            );
      if (time < first) {
        first = time;
        hitGem = gem;
      }
    }
    final powerUps = _state.livePowerUps;
    for (var i = 0; i < powerUps.length; i++) {
      final item = powerUps[i];
      if (item.isCollected) continue;
      final time = timeToSphere(
        dx: ball.x - item.x,
        dDepth: ball.depth - item.depth,
        dz: ball.z - item.z,
        vx: ball.velocityX,
        vDepth: ball.velocityDepth,
        vz: ball.velocityZ,
        reach: _physics.powerUpRadius + radius,
      );
      if (time < first) {
        first = time;
        hitPowerUp = item;
      }
    }
    final doors = _state.liveDoors;
    for (var i = 0; i < doors.length; i++) {
      final door = doors[i];
      if (door.isButtonBroken || door.isButtonPassed) continue;
      final time = timeToSphere(
        dx: ball.x - door.buttonX,
        dDepth: ball.depth - door.buttonDepth,
        dz: ball.z - door.buttonZ,
        vx: ball.velocityX,
        vDepth: ball.velocityDepth,
        vz: ball.velocityZ,
        reach: _balance.buttonRadius + radius,
      );
      if (time < first) {
        first = time;
        hitButton = door;
      }
    }
    for (var i = 0; i < doors.length; i++) {
      final time = _timeToDoor(ball, doors[i], seconds);
      if (time < first) {
        first = time;
        hitDoor = doors[i];
        hitSide = _doorSide;
      }
    }
    final allRods = _state.liveRods;
    for (var i = 0; i < allRods.length; i++) {
      final time = _timeToRods(ball, allRods[i], seconds);
      if (time < first) {
        first = time;
        hitRods = allRods[i];
        hitRod = _rodFound;
      }
    }
    final isHit = first <= seconds;
    final used = isHit ? first : seconds;
    ball
      ..x += ball.velocityX * used
      ..depth += ball.velocityDepth * used
      ..z += ball.velocityZ * used;
    _keepInShaft(ball);
    if (!isHit) return seconds;
    // Panes are tested first, then gems, power-ups, buttons, doors and rods. So
    // the last kind that was found is the nearest.
    if (hitRods != null) {
      _hitRods(ball, hitRods, hitRod);
    } else if (hitDoor != null) {
      _hitDoor(ball, hitDoor, hitSide);
    } else if (hitButton != null) {
      _hitButton(ball, hitButton);
    } else if (hitPowerUp != null) {
      _hitPowerUp(ball, hitPowerUp);
    } else if (hitGem != null) {
      if (hitGem.isCircling) hitGem.goBack((seconds - used) * stepsPerSecond);
      _hitGem(ball, hitGem);
    } else if (hitPane != null) {
      _hitPane(ball, hitPane, hitShard);
    } else {
      _hitWall(ball);
    }
    return used;
  }

  /// Time until a ball meets a circling gem, [seconds] before the end of the
  /// step. The gem moves during the step too, and may be faster than the ball.
  double _timeToCircling(MutableBall ball, MutableGem gem, double seconds) {
    final vx = (gem.x - gem.previousX) * stepsPerSecond;
    final vz = (gem.z - gem.previousZ) * stepsPerSecond;
    return timeToSphere(
      dx: ball.x - (gem.x - vx * seconds),
      dDepth: ball.depth - gem.depth,
      dz: ball.z - (gem.z - vz * seconds),
      vx: ball.velocityX - vx,
      vDepth: ball.velocityDepth,
      vz: ball.velocityZ - vz,
      reach: _physics.gemRadius + _physics.ballRadius,
    );
  }

  /// Time until a ball meets what is left of a pane. Contacts after [seconds]
  /// may be left out.
  double _timeToPane(MutableBall ball, MutablePane pane, double seconds) {
    final glass = pane.glass!;
    final half = glass.thickness / 2;
    final reach = half + _physics.ballRadius;
    _shardFound = -1;
    if (pane.isWhole && !pane.hasOpening) {
      // It fills the shaft, so only its faces can be met. The opening of any
      // other pane is where no shard is, so that is tested shard by shard.
      return timeToFaces(
        depth: ball.depth,
        speed: ball.velocityDepth,
        top: pane.depth - reach,
        bottom: pane.depth + reach,
      );
    }
    final depth = ball.depth - pane.depth;
    final end = depth + ball.velocityDepth * seconds;
    if (math.min(depth, end) > reach || math.max(depth, end) < -reach) {
      return noContact;
    }
    final x = pane.glassX(ball.x, ball.z);
    final z = pane.glassZ(ball.x, ball.z);
    final vx = pane.alongX(ball.velocityX, ball.velocityZ);
    final vz = pane.alongZ(ball.velocityX, ball.velocityZ);
    var first = noContact;
    for (var id = 0; id < glass.count; id++) {
      if (pane.isReleased(id)) continue;
      final time = timeToShard(
        outline: glass.outlineOf(id),
        x: pane.shardX(id, x),
        depth: depth,
        z: pane.shardZ(id, z),
        vx: vx,
        vDepth: ball.velocityDepth,
        vz: vz,
        halfThickness: half,
        reach: _physics.ballRadius,
        seconds: seconds,
      );
      if (time < first) {
        first = time;
        _shardFound = id;
      }
    }
    return first;
  }

  /// Time until a ball meets a door. Contacts after [seconds] may be left out.
  double _timeToDoor(MutableBall ball, MutableDoor door, double seconds) {
    final half = _balance.doorThickness / 2;
    final reach = half + _physics.ballRadius;
    final depth = ball.depth - door.depth;
    final end = depth + ball.velocityDepth * seconds;
    if (door.slide >= _physics.shaftRadius ||
        math.min(depth, end) > reach ||
        math.max(depth, end) < -reach) {
      return noContact;
    }
    final right = _timeToHalf(ball, door, 1, seconds);
    final left = _timeToHalf(ball, door, -1, seconds);
    _doorSide = right <= left ? 1 : -1;
    return math.min(right, left);
  }

  double _timeToHalf(
    MutableBall ball,
    MutableDoor door,
    double side,
    double seconds,
  ) => timeToShard(
    outline: _doorHalf,
    x: side * ball.x - door.slide,
    depth: ball.depth - door.depth,
    z: ball.z,
    vx: side * ball.velocityX,
    vDepth: ball.velocityDepth,
    vz: ball.velocityZ,
    halfThickness: _balance.doorThickness / 2,
    reach: _physics.ballRadius,
    seconds: seconds,
  );

  /// Time until a ball meets a rod. Contacts after [seconds] may be left out.
  double _timeToRods(MutableBall ball, MutableRods rods, double seconds) {
    _rodFound = -1;
    if (rods.isBroken) return noContact;
    final reach = _balance.rodRadius + _physics.ballRadius;
    final depth = ball.depth - rods.depth;
    final end = depth + ball.velocityDepth * seconds;
    if (math.min(depth, end) > reach || math.max(depth, end) < -reach) {
      return noContact;
    }
    var first = noContact;
    for (var i = 0; i < rods.count; i++) {
      final time = timeToRod(
        ax: rods.hingeX(i),
        az: rods.hingeZ(i),
        bx: rods.endX(i),
        bz: rods.endZ(i),
        x: ball.x,
        depth: depth,
        z: ball.z,
        vx: ball.velocityX,
        vDepth: ball.velocityDepth,
        vz: ball.velocityZ,
        reach: reach,
        seconds: seconds,
      );
      if (time < first) {
        first = time;
        _rodFound = i;
      }
    }
    return first;
  }

  /// Takes back what rounding, or sliding exactly along the wall, moved a ball
  /// into it.
  void _keepInShaft(MutableBall ball) {
    final square = ball.x * ball.x + ball.z * ball.z;
    if (square <= _reach * _reach) return;
    final scale = _reach / math.sqrt(square);
    ball
      ..x *= scale
      ..z *= scale;
  }

  void _hitWall(MutableBall ball) => _bounce(ball, -ball.x, 0, -ball.z);

  /// Cracks or breaks a pane, or lets the ball explode there. [shard] is the
  /// one that was met, or -1 if the pane filled the shaft.
  void _hitPane(MutableBall ball, MutablePane pane, int shard) {
    if (pane.hitsLeft > 1 && !_isBursting) {
      _crack(pane, ball.x, ball.z);
      // The face that is hit always faces the ball, from above or below. Only
      // the sign is used, because the square of a very small speed is 0.
      _bounce(ball, 0, -ball.velocityDepth.sign, 0);
      return;
    }
    final glass = pane.glass!;
    var x = pane.glassX(ball.x, ball.z);
    var z = pane.glassZ(ball.x, ball.z);
    if (shard >= 0) {
      // The ball can touch the edge of a shard while its middle is beside it.
      final outline = glass.outlineOf(shard);
      final shardX = pane.shardX(shard, x);
      final shardZ = pane.shardZ(shard, z);
      final edge = outline.nearestEdge(shardX, shardZ);
      if (edge >= 0) {
        final edgeX = outline.nearestX(edge, shardX, shardZ);
        final edgeZ = outline.nearestZ(edge, shardX, shardZ);
        if (pane.type == PaneType.iris) {
          // Back from the place in the shard file to where the blade is.
          x += edgeX - shardX;
          z += edgeZ - shardZ;
        } else {
          (x, z) = (edgeX, edgeZ);
        }
      }
    }
    if (_isBursting) {
      _explode(
        ball,
        x: pane.shaftX(x, z),
        depth: pane.depth,
        z: pane.shaftZ(x, z),
        pane: pane,
      );
      return;
    }
    final fallen = pane.releasedBy(x, z, _physics.breakRadius);
    _release(pane, fallen, BreakCause.ball, x, z);
    _slowAfterBreak(ball);
  }

  /// Takes one hit from glass that holds. ([x], [z]) is the hit point in the
  /// shaft.
  void _crack(MutablePane pane, double x, double z) {
    pane.hitsLeft--;
    _events.add(
      PaneCracked(
        paneId: pane.id,
        type: pane.type,
        hitsLeft: pane.hitsLeft,
        x: x,
        depth: pane.depth,
        z: z,
      ),
    );
  }

  /// Ends a ball that touched glass at ([x], [depth], [z]) during Burst, and
  /// clears all glass in reach, whatever is in between. What the ball hit, the
  /// [pane] or the button of the [door], goes first. The others follow in the
  /// order of the lists: panes, then doors.
  void _explode(
    MutableBall ball, {
    required double x,
    required double depth,
    required double z,
    MutablePane? pane,
    MutableDoor? door,
  }) {
    ball.active = false;
    _events.add(BallExploded(x: x, depth: depth, z: z));
    if (pane != null) _clearPane(pane, x, depth, z);
    if (door != null) _breakButton(door);
    final panes = _state.livePanes;
    for (var i = 0; i < panes.length; i++) {
      if (panes[i] != pane) _clearPane(panes[i], x, depth, z);
    }
    final reach = _balance.burstRadius + _balance.buttonRadius + _rounding;
    final doors = _state.liveDoors;
    for (var i = 0; i < doors.length; i++) {
      final other = doors[i];
      if (other.isButtonBroken || other.isButtonPassed) continue;
      final dx = other.buttonX - x;
      final dDepth = other.buttonDepth - depth;
      final dz = other.buttonZ - z;
      if (dx * dx + dDepth * dDepth + dz * dz <= reach * reach) {
        _breakButton(other);
      }
    }
  }

  /// Drops the shards of a pane that an explosion at ([x], [depth], [z])
  /// reaches, however many hits the pane could still take. Only on a Heart pane
  /// the explosion is no more than one hit. Glass counts as flat, halfway
  /// through its thickness.
  void _clearPane(MutablePane pane, double x, double depth, double z) {
    final away = pane.depth - depth;
    final radius = _balance.burstRadius;
    if (away.abs() > radius + _rounding) return;
    final glassX = pane.glassX(x, z);
    final glassZ = pane.glassZ(x, z);
    final fallen = pane.releasedBy(
      glassX,
      glassZ,
      math.sqrt(math.max(0, radius * radius - away * away)),
    );
    if (fallen == 0) return;
    if (pane.type == PaneType.heart && pane.hitsLeft > 1) {
      _crack(pane, x, z);
    } else {
      _release(pane, fallen, BreakCause.ball, glassX, glassZ);
    }
  }

  /// Drops the shards of a bit mask, or if the pane is linked, all shards of
  /// its group. ([x], [z]) is the hit point on the glass, before the pane was
  /// turned.
  void _release(
    MutablePane pane,
    int shards,
    BreakCause cause,
    double x,
    double z,
  ) {
    final shaftX = pane.shaftX(x, z);
    final shaftZ = pane.shaftZ(x, z);
    final link = pane.link;
    if (link == null) {
      _drop(pane, shards, cause, shaftX, shaftZ);
      return;
    }
    _dropAll(pane, cause, shaftX, shaftZ);
    final panes = _state.livePanes;
    for (var i = 0; i < panes.length; i++) {
      if (panes[i].link == link) _dropAll(panes[i], cause, shaftX, shaftZ);
    }
  }

  void _dropAll(MutablePane pane, BreakCause cause, double x, double z) {
    final left = pane.glass!.remaining(pane.released);
    if (left != 0) _drop(pane, left, cause, x, z);
  }

  /// Drops the shards of a bit mask. ([x], [z]) is the hit point in the shaft.
  void _drop(
    MutablePane pane,
    int shards,
    BreakCause cause,
    double x,
    double z,
  ) {
    pane
      ..releaseAll(shards)
      ..hitsLeft = 0;
    _events.add(
      PaneBroken(
        paneId: pane.id,
        type: pane.type,
        cause: cause,
        releasedShards: List.unmodifiable([
          for (var id = 0; id < pane.glass!.count; id++)
            if (shards & (1 << id) != 0) id,
        ]),
        x: x,
        depth: pane.depth,
        z: z,
      ),
    );
  }

  /// Breaks a gem and pays for it. The ball flies on, as through glass.
  void _hitGem(MutableBall ball, MutableGem gem) {
    gem.isBroken = true;
    final gained = _balance.gemBalls(gem.kind);
    _state.ballCount += gained;
    _events.add(
      GemBroken(
        gemId: gem.id,
        kind: gem.kind,
        ballsGained: gained,
        ballsLeft: _state.ballCount,
        streak: _state.streak + 1,
        x: gem.x,
        depth: gem.depth,
        z: gem.z,
      ),
    );
    _setStreak(_state.streak + 1);
    _slowAfterBreak(ball);
  }

  /// Puts a power-up in the player's hand, in place of any other. The ball
  /// flies on, as through a gem.
  void _hitPowerUp(MutableBall ball, MutablePowerUp item) {
    item.isCollected = true;
    _state.heldPowerUp = item.kind;
    _events.add(
      PowerUpCollected(
        powerUpId: item.id,
        kind: item.kind,
        x: item.x,
        depth: item.depth,
        z: item.z,
      ),
    );
    _slowAfterBreak(ball);
  }

  /// Breaks the glass button of a door. The ball flies on, as through a pane,
  /// or explodes where it touches the button.
  void _hitButton(MutableBall ball, MutableDoor door) {
    if (_isBursting) {
      final dx = ball.x - door.buttonX;
      final dDepth = ball.depth - door.buttonDepth;
      final dz = ball.z - door.buttonZ;
      final distance = math.sqrt(dx * dx + dDepth * dDepth + dz * dz);
      final radius = _balance.buttonRadius;
      final part = distance > radius ? radius / distance : 1.0;
      _explode(
        ball,
        x: door.buttonX + dx * part,
        depth: door.buttonDepth + dDepth * part,
        z: door.buttonZ + dz * part,
        door: door,
      );
      return;
    }
    _breakButton(door);
    _slowAfterBreak(ball);
  }

  /// The door begins to open.
  void _breakButton(MutableDoor door) {
    door
      ..isButtonBroken = true
      ..openedStep = _state.step;
    _events.add(
      PaneBroken.door(
        paneId: door.id,
        cause: BreakCause.ball,
        x: door.buttonX,
        depth: door.buttonDepth,
        z: door.buttonZ,
      ),
    );
  }

  /// Throws a ball back from the half of a door that is on this [side].
  /// Nothing else happens, as at the wall.
  void _hitDoor(MutableBall ball, MutableDoor door, double side) {
    final half = _balance.doorThickness / 2;
    final beside = math.min(0, side * ball.x - door.slide).toDouble();
    final depth = ball.depth - door.depth;
    _bounceFrom(ball, side * beside, depth - depth.clamp(-half, half), 0);
  }

  /// Knocks rods aside, or breaks them with the last hit. The ball bounces off
  /// what holds and flies on through what breaks, as with thick glass.
  void _hitRods(MutableBall ball, MutableRods rods, int rod) {
    rods.hitsLeft--;
    final x = rods.nearestX(rod, ball.x, ball.z);
    final z = rods.nearestZ(rod, ball.x, ball.z);
    if (rods.isBroken) {
      _events.add(
        PaneBroken.rods(
          paneId: rods.id,
          cause: BreakCause.ball,
          x: x,
          depth: rods.depth,
          z: z,
        ),
      );
      _slowAfterBreak(ball);
      return;
    }
    // Rods that are on their way go on as they were.
    if (rods.knockedStep < 0) rods.knockedStep = _state.step;
    _events.add(
      PaneCracked.rods(
        paneId: rods.id,
        hitsLeft: rods.hitsLeft,
        x: x,
        depth: rods.depth,
        z: z,
      ),
    );
    _bounceFrom(ball, ball.x - x, ball.depth - rods.depth, ball.z - z);
  }

  /// Bounces a ball off something whose nearest point is this far from its
  /// middle. A ball with its middle inside goes back the way it came.
  void _bounceFrom(MutableBall ball, double dx, double dDepth, double dz) {
    if (dx * dx + dDepth * dDepth + dz * dz > 0) {
      _bounce(ball, dx, dDepth, dz);
    } else {
      _bounce(ball, 0, -ball.velocityDepth.sign, 0);
    }
  }

  void _slowAfterBreak(MutableBall ball) {
    final kept = _physics.ballSpeedKept;
    ball
      ..velocityX *= kept
      ..velocityDepth *= kept
      ..velocityZ *= kept;
  }

  /// Mirrors the movement at a surface that faces ([nx], [nDepth], [nz]), of
  /// any length but 0, and slows it.
  void _bounce(MutableBall ball, double nx, double nDepth, double nz) {
    final square = nx * nx + nDepth * nDepth + nz * nz;
    final into =
        ball.velocityX * nx + ball.velocityDepth * nDepth + ball.velocityZ * nz;
    final turn = 2 * into / square;
    final kept = _physics.ballBounce;
    ball
      ..velocityX = (ball.velocityX - turn * nx) * kept
      ..velocityDepth = (ball.velocityDepth - turn * nDepth) * kept
      ..velocityZ = (ball.velocityZ - turn * nz) * kept;
  }
}

/// Contacts handled for one ball in one step. A ball that is wedged in tighter
/// than this waits at its last contact until the next step.
const _maxContacts = 8;

/// Metres. A gem that exactly touches the wall is inside, however its place was
/// rounded, and rods that exactly touch the camera are in its way.
const _rounding = 1e-9;

/// The look of the glass in room n uses stream 2^31 + n. This keeps it apart
/// from other uses of the seed, which must stay below 2^31.
const _glassStreams = 0x80000000;

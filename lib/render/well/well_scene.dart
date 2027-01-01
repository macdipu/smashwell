import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/open_world/surroundings.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/ball_arcs.dart';
import 'package:smashwell/render/well/flashes.dart';
import 'package:smashwell/render/well/flying_shards.dart';
import 'package:smashwell/render/well/glass_place.dart';
import 'package:smashwell/render/well/glints.dart';
import 'package:smashwell/render/well/iris_panes.dart';
import 'package:smashwell/render/well/leaving_rims.dart';
import 'package:smashwell/render/well/obstacles.dart';
import 'package:smashwell/render/well/pane_remains.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Draws a [GameState]. It only reads the state and the events.
///
/// What is in the state is drawn from the state alone. Events only start what
/// the state does not hold: flying shards of glass and gems, glints, flashes,
/// the shake of a crash and which balls were free.
class WellScene {
  WellScene(this._renderer, this._models, this._balance, {KitLibrary? kits}) {
    _renderer.clear();
    const hidden = ItemLooks.ball;
    List<SceneSlot> slots(int count) =>
        _renderer.addSlots(count, _models.ball, hidden);
    surroundings = Surroundings(
      _renderer,
      _models,
      _balance,
      kits ?? KitLibrary.shared,
      fogStart: fogStart,
      fogEnd: fogEnd,
      tooMany: _reportTooMany,
    );
    // Of all that falls apart, and of nothing that the rules know.
    final gravity = surroundings.gravity;
    _panes = slots(48);
    _irises = IrisPanes(
      _renderer,
      _models.pane(PaneType.iris),
      _balance.irisBlades,
    );
    _gems = slots(20);
    _powerUps = slots(4);
    _balls = slots(maxLiveBalls);
    _remains = PaneRemains(_renderer, _models, _balance.irisBlades);
    _obstacles = Obstacles(
      _renderer,
      _models.obstacles,
      _balance,
      gravity: gravity,
      viewEnd: fogEnd,
      tooMany: _reportTooMany,
    );
    _shards = FlyingShards(
      slots(FlyingShards.capacity),
      _balance.irisBlades,
      gravity: gravity,
    );
    _rims = LeavingRims(slots(LeavingRims.capacity));
    _glints = Glints(
      _renderer,
      _models.glints,
      shaftRadius: _balance.physics.shaftRadius,
    );
    _flashes = Flashes(_renderer, _models.flashes, reach: _balance.burstRadius);
    final breaks = _models.breaks;
    if (breaks != null && surroundings.canTurn) {
      _arcs = BallArcs(_balance, breaks, viewEnd: fogEnd);
    }
  }

  /// Rule R1 needs a clear view of 30 m, so fog starts after that.
  static const fogStart = 34.0;

  /// Nothing further away than this is drawn, because fog hides it.
  static const fogEnd = 64.0;

  // How it looks, chosen by eye.
  static const _gemTurnsPerSecond = 0.25;
  static const _shakeSeconds = 0.4;
  static const _shakeTilt = 0.035;

  /// A ball starts at the camera and would fill the screen, so it is not drawn
  /// at first and then comes into view over the next [_ballFade] metres.
  static const _nearestBall = 0.75;
  static const _ballFade = 1.75;

  final SceneRenderer _renderer;
  final WellModels _models;
  final Balance _balance;

  late final Surroundings surroundings;

  /// The densest rooms have about 11 obstacles in view, and each can be a group
  /// of four linked panes.
  late final List<SceneSlot> _panes;
  late final IrisPanes _irises;
  late final List<SceneSlot> _gems;
  late final List<SceneSlot> _powerUps;
  late final List<SceneSlot> _balls;
  late final PaneRemains _remains;
  late final Obstacles _obstacles;
  late final FlyingShards _shards;
  late final LeavingRims _rims;
  late final Glints _glints;
  late final Flashes _flashes;

  /// Null if no world is turned. Balls are then drawn on their path.
  BallArcs? _arcs;

  /// Steps since [restart]. The run's own count stops when the run ends, but
  /// shards still fall then.
  int _steps = 0;
  bool _ended = false;

  /// Whether the last step came after the end, so nothing moved in it.
  bool _still = false;
  double _crashedAt = double.negativeInfinity;

  /// The ball in each place after the last step, and whether it was new.
  final List<int> _ballIds = List.filled(maxLiveBalls, -1);
  final List<bool> _newBalls = List.filled(maxLiveBalls, false);

  /// Whether the ball in each place was thrown during Rain.
  final List<bool> _freeBalls = List.filled(maxLiveBalls, false);

  /// Turns off the shake, the glints and the flashes. The flying shards still
  /// show where glass or a gem broke.
  bool get reducedMotion => _reducedMotion;
  bool _reducedMotion = false;
  set reducedMotion(bool value) {
    _reducedMotion = value;
    if (!value) return;
    _glints.clear();
    _flashes.clear();
  }

  /// Whether the last [draw] tilted the camera because of a crash.
  bool get shaking => _shaking;
  bool _shaking = false;

  /// What there was too much of in this run.
  final Set<String> _tooMany = {};

  int get liveShards => _shards.live;

  int get liveGlints => _glints.live;

  int get liveFlashes => _flashes.live;

  /// The seed of the run, from which the worlds of Endless follow. Set it
  /// before [prepare].
  int get seed => surroundings.seed;
  set seed(int value) => surroundings.seed = value;

  /// Makes the world ready in which the run of [state] begins, for at most
  /// [limit]. Null if there is nothing to wait for. Call it before [restart].
  Future<void>? prepare(GameState state, {required Duration limit}) =>
      surroundings.prepare(state, limit: limit);

  /// Forgets everything about the last run.
  void restart() {
    _steps = 0;
    _ended = false;
    _still = false;
    _crashedAt = double.negativeInfinity;
    _ballIds.fillRange(0, maxLiveBalls, -1);
    _newBalls.fillRange(0, maxLiveBalls, false);
    _freeBalls.fillRange(0, maxLiveBalls, false);
    _shards.clear();
    _rims.clear();
    _glints.clear();
    _flashes.clear();
    _remains.clear();
    _obstacles.clear();
    _arcs?.clear();
    surroundings.restart();
    _tooMany.clear();
  }

  /// Call after every single step. What an event names may be gone from the
  /// state after the next one.
  void afterStep(GameState state, List<GameEvent> events) {
    _steps++;
    _shards.gravity = surroundings.gravity;
    _obstacles.gravity = surroundings.gravity;
    final endedBefore = _ended;
    _ended = state.phase == RunPhase.ended;
    _still = endedBefore && _ended;
    for (var i = 0; i < maxLiveBalls; i++) {
      final ball = state.balls[i];
      final id = ball.active ? ball.id : -1;
      _newBalls[i] = id != _ballIds[i];
      _ballIds[i] = id;
      if (_newBalls[i]) _freeBalls[i] = _threwForFree(events);
    }
    _arcs?.afterStep(state, events, surroundings.land);
    _shareShards(events);
    var linked = 0;
    // Things that broke by the last explosion. Null before the first.
    int? cleared;
    for (var i = 0; i < events.length; i++) {
      switch (events[i]) {
        case final PaneBroken event:
          event.type == null
              ? _obstacles.broke(state, event, now: _steps / stepsPerSecond)
              : _release(state, event);
          // A linked group sends one event for each pane, the one that was hit
          // first. Glints of its other panes must not take the place of these.
          var isExtra =
              event.type == PaneType.linked &&
              ++linked > Glints.panesAtOnce(event.cause);
          // Of an explosion only what the ball hit throws glints.
          if (cleared != null && event.cause == BreakCause.ball) {
            isExtra = cleared++ > 0;
          }
          if (!_reducedMotion && !isExtra) {
            _glints.burst(
              event,
              fallSpeed: state.fallSpeed,
              now: _steps / stepsPerSecond,
            );
          }
        case final BallExploded event:
          cleared = 0;
          if (!_reducedMotion) {
            _flashes.start(event, now: _steps / stepsPerSecond);
          }
        case final PowerUpCollected event:
          if (!_reducedMotion) {
            _glints.collect(event, now: _steps / stepsPerSecond);
          }
        case final GemBroken event:
          _releaseGem(event);
        case Crashed():
          // The step's beginning, because pictures are drawn up to a step late.
          // The shake then shows in the first picture after the crash.
          _crashedAt = (_steps - 1) / stepsPerSecond;
        default:
      }
    }
  }

  static bool _threwForFree(List<GameEvent> events) {
    for (var i = 0; i < events.length; i++) {
      if (events[i] case BallThrown(:final cost)) return cost == 0;
    }
    return false;
  }

  /// How many of the shards that come loose in this step can fly.
  double _shardShare = 1;

  /// A linked group, or many gems at once, can break into more shards than
  /// there may be. Then each of them shows some, or the first would show none.
  void _shareShards(List<GameEvent> events) {
    var count = 0;
    for (var i = 0; i < events.length; i++) {
      switch (events[i]) {
        case PaneBroken(:final releasedShards):
          count += releasedShards.length;
        case GemBroken():
          count += WellModels.gemPieces;
        default:
      }
    }
    _shardShare = math.min(1, FlyingShards.capacity / math.max(1, count));
  }

  /// Whether shard [number] of one pane or gem has a place.
  bool _flies(int number) =>
      ((number + 1) * _shardShare).floor() != (number * _shardShare).floor();

  void _releaseGem(GemBroken event) {
    final now = _steps / stepsPerSecond;
    final turn = _gemTurn(event.gemId, now);
    if (surroundings.leavingRim(event) case final rim?) {
      _rims.release(event, _models.gem(event.kind), rim, turn: turn, now: now);
    }
    for (var piece = 0; piece < WellModels.gemPieces; piece++) {
      if (!_flies(piece)) continue;
      _shards.releaseGem(
        event,
        piece: piece,
        model: _models.brokenGem(event.kind),
        look: ItemLooks.gemPieces[event.kind.index],
        turn: turn,
        now: now,
      );
    }
  }

  void _release(GameState state, PaneBroken event) {
    final panes = state.panes;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      if (pane.id != event.paneId) continue;
      final model = _models.brokenPane(pane.type, pane.pattern);
      final released = event.releasedShards;
      for (var s = 0; s < released.length; s++) {
        if (!_flies(s)) continue;
        _shards.release(
          pane: pane,
          shard: released[s],
          model: model,
          look: surroundings.shardOf(pane),
          hitX: event.x,
          hitZ: event.z,
          crash: event.cause == BreakCause.crash,
          fallSpeed: state.fallSpeed,
          now: _steps / stepsPerSecond,
        );
      }
      return;
    }
    assert(false, 'pane ${event.paneId} is not in the state');
  }

  /// Places everything between the last two steps. [alpha] is 0 at the step
  /// before the last and 1 at the last.
  void draw(GameState state, double alpha) {
    final mix = _still ? 1.0 : alpha;
    final now = math.max<double>(0, (_steps - 1 + alpha) / stepsPerSecond);
    final camera = _mix(state.previousCameraDepth, state.cameraDepth, mix);
    _renderer.placeCamera(
      depth: camera,
      fieldOfView: _balance.physics.verticalFovDegrees,
    );
    _shake(now);
    surroundings.draw(state, camera, now: now);
    _drawPanes(state, camera, mix);
    _obstacles.draw(
      state,
      camera: camera,
      mix: mix,
      now: now,
      seed: seed,
      isOpen: surroundings.isOpenAt,
    );
    _drawGems(state, camera, mix, now);
    _drawPowerUps(state, camera, now);
    _drawBalls(state, camera, mix);
    _shards.draw(now: now, cameraDepth: camera);
    _rims.draw(now: now, cameraDepth: camera);
    _glints.draw(now: now, cameraDepth: camera);
    _flashes.draw(now: now, cameraDepth: camera);
  }

  static double _mix(double from, double to, double mix) =>
      from + (to - from) * mix;

  void _shake(double now) {
    final age = now - _crashedAt;
    _shaking = !reducedMotion && age >= 0 && age < _shakeSeconds;
    if (!_shaking) {
      _renderer.tiltCamera(x: 0, z: 0);
      return;
    }
    final left = 1 - age / _shakeSeconds;
    final tilt = _shakeTilt * left * left;
    _renderer.tiltCamera(
      x: tilt * math.sin(age * 70),
      // Starts at its strongest, so that the first picture shows it.
      z: tilt * math.cos(age * 55),
    );
  }

  void _drawPanes(GameState state, double camera, double mix) {
    var used = 0;
    _remains.begin();
    _irises.begin();
    final panes = state.panes;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      // Throws if the pane could not be drawn broken, so that a missing model
      // is noticed as soon as the pane is there and not only when it breaks.
      _models.brokenPane(pane.type, pane.pattern);
      if (!_inView(pane.depth, camera)) continue;
      final hits = switch (pane.type) {
        PaneType.flat ||
        PaneType.gap ||
        PaneType.rotating ||
        PaneType.frosted ||
        PaneType.iris ||
        PaneType.linked => 1,
        PaneType.thick => _balance.thickPaneHits,
        PaneType.heart => _balance.heartPaneHits,
      };
      final look = surroundings.lookAt(pane.depth).glass(pane.type);
      if (!pane.isWhole || pane.hitsLeft < hits) {
        // Cracked glass is all of its shards in place, so the cracks are the
        // white edges between them.
        _remains.show(pane, look);
      } else if (pane.type == PaneType.iris) {
        _irises.show(pane, mix);
      } else if (used < _panes.length) {
        _panes[used++]
          ..show(_models.pane(pane.type), look)
          ..visible = true
          ..moveTo(x: pane.x, depth: glassOriginDepth(pane), z: pane.z)
          ..turnTo(x: 0, y: -_mix(pane.previousAngle, pane.angle, mix), z: 0);
      } else {
        _reportTooMany('whole panes', _panes.length);
      }
    }
    _remains.end();
    _irises.end();
    _hideFrom(_panes, used);
  }

  void _drawGems(GameState state, double camera, double mix, double now) {
    var used = 0;
    final gems = state.gems;
    for (var i = 0; i < gems.length; i++) {
      final gem = gems[i];
      if (gem.isBroken || !_inView(gem.depth, camera)) continue;
      if (used == _gems.length) {
        _reportTooMany('gems', used);
        break;
      }
      _gems[used++]
        ..show(
          _models.gem(gem.kind),
          surroundings.lookAt(gem.depth).gems[gem.kind.index],
        )
        ..visible = true
        ..moveTo(
          x: _mix(gem.previousX, gem.x, mix),
          depth: gem.depth,
          z: _mix(gem.previousZ, gem.z, mix),
        )
        ..turnTo(x: 0, y: _gemTurn(gem.id, now), z: 0);
    }
    _hideFrom(_gems, used);
  }

  /// How far a gem has turned, so that its pieces start at the same turn.
  static double _gemTurn(int id, double now) =>
      id + now * _gemTurnsPerSecond * 2 * math.pi;

  void _drawPowerUps(GameState state, double camera, double now) {
    var used = 0;
    final items = state.powerUps;
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item.isCollected || !_inView(item.depth, camera)) continue;
      if (used == _powerUps.length) {
        _reportTooMany('power-ups', used);
        break;
      }
      _powerUps[used++]
        ..show(
          _models.powerUp(item.kind),
          surroundings.lookAt(item.depth).powerUps[item.kind.index],
        )
        ..visible = true
        ..moveTo(x: item.x, depth: item.depth, z: item.z)
        // Rocks, so that it never turns edge on and disappears.
        ..turnTo(x: 0.6 * math.sin(now * 3), y: 0, z: 0);
    }
    _hideFrom(_powerUps, used);
  }

  void _drawBalls(GameState state, double camera, double mix) {
    // As what comes into view now, so that it does not change on its way.
    final look = surroundings.lookAt(camera + fogEnd);
    for (var i = 0; i < maxLiveBalls; i++) {
      final ball = state.balls[i];
      final slot = _balls[i];
      // A new ball has no earlier position. Its place may still hold that of
      // the ball before it, which would draw a streak across the screen.
      final part = _newBalls[i] ? 1.0 : mix;
      var x = _mix(ball.previousX, ball.x, part);
      var depth = _mix(ball.previousDepth, ball.depth, part);
      var z = _mix(ball.previousZ, ball.z, part);
      var fade = 1.0;
      if (_arcs case final arcs? when ball.active) {
        x += arcs.x(i, part);
        depth += arcs.depth(i, part);
        z += arcs.z(i, part);
        fade = arcs.fade(i, part);
      }
      slot.visible = ball.active && fade > 0 && depth - camera > _nearestBall;
      if (!slot.visible) continue;
      slot
        ..show(_models.ball, _freeBalls[i] ? look.freeBall : look.ball)
        ..fade = fade * math.min(1, (depth - camera - _nearestBall) / _ballFade)
        ..moveTo(x: x, depth: depth, z: z);
    }
  }

  /// The player could hit something that is not drawn, so this must be known.
  void _reportTooMany(String what, int most) {
    if (!_tooMany.add(what)) return;
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: StateError(
          'More than $most $what are in view. The farthest are not drawn.',
        ),
        library: 'smashwell render',
      ),
    );
  }

  static bool _inView(double depth, double camera) =>
      depth >= camera && depth - camera < fogEnd;

  static void _hideFrom(List<SceneSlot> slots, int first) {
    for (var i = first; i < slots.length; i++) {
      slots[i].visible = false;
    }
  }
}

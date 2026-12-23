import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/flying_shards.dart';
import 'package:smashwell/render/well/pane_remains.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Draws a [GameState]. It only reads the state and the events.
///
/// What is in the state is drawn from the state alone. Events only start what
/// the state does not hold: flying shards and the shake of a crash.
class WellScene {
  WellScene(this._renderer, this._models, this._balance) {
    _renderer.clear();
    const hidden = ItemLooks.ball;
    List<SceneSlot> slots(int count) =>
        _renderer.addSlots(count, _models.ball, hidden);
    _walls = slots(_wallSections);
    _panes = slots(16);
    _gems = slots(20);
    _powerUps = slots(4);
    _balls = slots(maxLiveBalls);
    _remains = PaneRemains(_renderer, _models);
    _shards = FlyingShards(
      slots(FlyingShards.capacity),
      gravity: _balance.physics.ballGravity,
    );
  }

  /// Rule R1 needs a clear view of 30 m, so fog starts after that.
  static const fogStart = 34.0;

  /// Nothing further away than this is drawn, because fog hides it.
  static const fogEnd = 64.0;

  static const _sectionMetres = 6.0;
  static const _wallSections = 12;

  // How it looks, chosen by eye.
  static const _gemTurnsPerSecond = 0.25;
  static const _shakeSeconds = 0.4;

  /// Metres sideways for each metre down, so 2 degrees. It is the strongest
  /// tilt each way, at the crash, and fades from there.
  static const _shakeTilt = 0.035;

  /// A ball starts at the camera and would fill the screen, so it is not drawn
  /// at first and then comes into view over the next [_ballFade] metres.
  static const _nearestBall = 0.75;
  static const _ballFade = 1.75;

  final SceneRenderer _renderer;
  final WellModels _models;
  final Balance _balance;

  late final List<SceneSlot> _walls;
  late final List<SceneSlot> _panes;
  late final List<SceneSlot> _gems;
  late final List<SceneSlot> _powerUps;
  late final List<SceneSlot> _balls;
  late final PaneRemains _remains;
  late final FlyingShards _shards;

  WorldLook? _look;

  /// Steps since [restart]. The run's own count stops when the run ends, but
  /// shards still fall then.
  int _steps = 0;
  bool _ended = false;

  /// Whether the last step came after the end, so nothing moved in it.
  bool _still = false;
  double _crashedAt = double.negativeInfinity;

  /// Where the last picture was drawn from.
  double _cameraDepth = 0;
  double _tiltX = 0;
  double _tiltZ = 0;

  /// The ball in each place after the last step, and whether it was new.
  final List<int> _ballIds = List.filled(maxLiveBalls, -1);
  final List<bool> _newBalls = List.filled(maxLiveBalls, false);

  /// Turns off the shake.
  bool reducedMotion = false;

  /// What there was too much of in this run.
  final Set<String> _tooMany = {};

  /// Whether the last picture was drawn tilted by a crash.
  bool get isShaking => _tiltX != 0 || _tiltZ != 0;

  int get liveShards => _shards.live;

  /// Forgets everything about the last run.
  void restart() {
    _steps = 0;
    _ended = false;
    _still = false;
    _crashedAt = double.negativeInfinity;
    _ballIds.fillRange(0, maxLiveBalls, -1);
    _newBalls.fillRange(0, maxLiveBalls, false);
    _shards.clear();
    _remains.clear();
    _tooMany.clear();
  }

  /// Call after every single step. What an event names may be gone from the
  /// state after the next one.
  void afterStep(GameState state, List<GameEvent> events) {
    _steps++;
    final endedBefore = _ended;
    _ended = state.phase == RunPhase.ended;
    _still = endedBefore && _ended;
    for (var i = 0; i < maxLiveBalls; i++) {
      final ball = state.balls[i];
      final id = ball.active ? ball.id : -1;
      _newBalls[i] = id != _ballIds[i];
      _ballIds[i] = id;
    }
    for (var i = 0; i < events.length; i++) {
      switch (events[i]) {
        case final PaneBroken event:
          _release(state, event);
        case Crashed():
          _crashedAt = _steps / stepsPerSecond;
        default:
      }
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
        _shards.release(
          pane: pane,
          shard: released[s],
          model: model,
          look: ItemLooks.glass(pane.type),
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
    _cameraDepth = camera;
    _shake(now);
    _placeCamera(_tiltX, _tiltZ);
    _drawWalls(state, camera);
    _drawPanes(state, camera);
    _drawGems(state, camera, now);
    _drawPowerUps(state, camera, now);
    _drawBalls(state, camera, mix);
    _shards.draw(now: now, cameraDepth: camera);
  }

  static double _mix(double from, double to, double mix) =>
      from + (to - from) * mix;

  void _shake(double now) {
    // The first picture may lie a little before the step of the crash. It
    // already shakes, at full strength, because a crash must be felt at once.
    final age = math.max(0, now - _crashedAt);
    if (reducedMotion || age >= _shakeSeconds) {
      _tiltX = _tiltZ = 0;
      return;
    }
    final left = 1 - age / _shakeSeconds;
    final tilt = _shakeTilt * left * left;
    _tiltX = tilt * math.sin(age * 70);
    _tiltZ = tilt * math.cos(age * 55);
  }

  /// The tilt goes first, because placing the camera is what takes it up.
  void _placeCamera(double tiltX, double tiltZ) => _renderer
    ..tiltCamera(x: tiltX, z: tiltZ)
    ..placeCamera(
      depth: _cameraDepth,
      fieldOfView: _balance.physics.verticalFovDegrees,
    );

  /// Where a tap at [point] aims, in metres sideways for each metre down: at
  /// what would be drawn there without the shake.
  ///
  /// The shake turns around faster than a finger can follow, and the player
  /// sees it a few frames late. So the middle of it is what a player aims at.
  ({double x, double z}) slopeAt(Offset point) {
    if (!isShaking) return _renderer.slopeAt(point);
    _placeCamera(0, 0);
    final slope = _renderer.slopeAt(point);
    _placeCamera(_tiltX, _tiltZ);
    return slope;
  }

  void _drawWalls(GameState state, double camera) {
    final look = WorldLook.of(world: state.world, room: state.room);
    if (!identical(look, _look)) {
      _look = look;
      _renderer.setFog(color: look.dark, start: fogStart, end: fogEnd);
      for (final wall in _walls) {
        wall
          ..show(_models.wall, look.wall)
          ..visible = true;
      }
    }
    final first = camera ~/ _sectionMetres;
    for (var i = first; i < first + _wallSections; i++) {
      _walls[i % _wallSections].moveTo(
        x: 0,
        depth: (i + 0.5) * _sectionMetres,
        z: 0,
      );
    }
  }

  void _drawPanes(GameState state, double camera) {
    var used = 0;
    _remains.begin();
    final panes = state.panes;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      // Throws if the pane could not be drawn broken, so that a missing model
      // is noticed as soon as the pane is there and not only when it breaks.
      _models.brokenPane(pane.type, pane.pattern);
      if (!_inView(pane.depth, camera)) continue;
      final hits = switch (pane.type) {
        PaneType.flat => 1,
        PaneType.thick => _balance.thickPaneHits,
      };
      if (!pane.isWhole || pane.hitsLeft < hits) {
        // Cracked glass is all of its shards in place, so the cracks are the
        // white edges between them.
        _remains.show(pane);
      } else if (used < _panes.length) {
        _panes[used++]
          ..show(_models.pane(pane.type), ItemLooks.glass(pane.type))
          ..visible = true
          ..moveTo(x: 0, depth: pane.depth, z: 0)
          ..turnTo(x: 0, y: -pane.angle, z: 0);
      } else {
        _reportTooMany('whole panes', _panes.length);
      }
    }
    _remains.end();
    _hideFrom(_panes, used);
  }

  void _drawGems(GameState state, double camera, double now) {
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
        ..show(_models.gem(gem.kind), _look!.gems[gem.kind.index])
        ..visible = true
        ..moveTo(x: gem.x, depth: gem.depth, z: gem.z)
        ..turnTo(
          x: 0,
          y: gem.id + now * _gemTurnsPerSecond * 2 * math.pi,
          z: 0,
        );
    }
    _hideFrom(_gems, used);
  }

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
        ..show(_models.powerUp(item.kind), ItemLooks.powerUps[item.kind.index])
        ..visible = true
        ..moveTo(x: item.x, depth: item.depth, z: item.z)
        // Rocks, so that the ring never turns edge on and disappears.
        ..turnTo(x: 0.6 * math.sin(now * 3), y: 0, z: 0);
    }
    _hideFrom(_powerUps, used);
  }

  void _drawBalls(GameState state, double camera, double mix) {
    for (var i = 0; i < maxLiveBalls; i++) {
      final ball = state.balls[i];
      final slot = _balls[i];
      // A new ball has no earlier position. Its place may still hold that of
      // the ball before it, which would draw a streak across the screen.
      final part = _newBalls[i] ? 1.0 : mix;
      final depth = _mix(ball.previousDepth, ball.depth, part);
      slot.visible = ball.active && depth - camera > _nearestBall;
      if (!slot.visible) continue;
      slot
        ..show(_models.ball, ItemLooks.ball)
        ..fade = math.min(1, (depth - camera - _nearestBall) / _ballFade)
        ..moveTo(
          x: _mix(ball.previousX, ball.x, part),
          depth: depth,
          z: _mix(ball.previousZ, ball.z, part),
        );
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

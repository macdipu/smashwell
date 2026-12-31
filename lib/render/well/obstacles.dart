import 'dart:math' as math;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/flying_metal.dart';
import 'package:smashwell/render/well/glass_place.dart';
import 'package:smashwell/render/well/link_lines.dart';
import 'package:smashwell/render/well/obstacle_looks.dart';
import 'package:smashwell/render/well/obstacle_models.dart';
import 'package:smashwell/render/well/picture_gravity.dart';
import 'package:smashwell/render/well/wind_dust.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Draws doors with their buttons, rods, the dust of wind, and the lines on
/// panes and between them that say what kind of glass it is.
///
/// Like the rest of the scene, what is in the state is drawn from the state
/// alone. Events only start the pieces that fly apart.
class Obstacles {
  Obstacles(
    SceneRenderer renderer,
    this._models,
    this._balance, {
    required PictureGravity gravity,
    required this.viewEnd,
    required this.tooMany,
  }) {
    _lines = renderer.addSlots(_mostLines, _models.openingRing, _hidden);
    _heartLines = renderer.addSlots(
      _models.heartLines.length,
      _models.thickLine,
      _hidden,
    );
    _links = LinkLines(renderer, _models, viewEnd: viewEnd, tooMany: tooMany);
    _dust = WindDust(
      renderer,
      _models.dust,
      viewEnd: viewEnd,
      shaftRadius: _balance.physics.shaftRadius,
    );
    _halves = renderer.addSlots(2 * _mostDoors, _models.door, _hidden);
    _buttons = renderer.addSlots(2 * _mostDoors, _models.button, _hidden);
    _rods = renderer.addSlots(
      _mostRods * _balance.rodCount,
      _models.rods,
      _hidden,
    );
    _flying = FlyingMetal(
      renderer.addSlots(FlyingMetal.capacity, _models.rods, _hidden),
      gravity: gravity,
    );
  }

  /// Where pieces that come loose now fall to.
  PictureGravity get gravity => _flying.gravity;
  set gravity(PictureGravity value) => _flying.gravity = value;

  static const SceneLook _hidden = ObstacleLooks.door;

  // As many as can be in view. Doors are 4 s apart. Rods have no such rule.
  static const _mostLines = 24;
  static const _mostDoors = 4;
  static const _mostRods = 8;

  /// How far the lines are above the origin of a pane, which is 0.03 m below
  /// the top of thick glass. The rest keeps the glass from hiding them when
  /// they are far away.
  static const _lineLift = 0.05;

  /// The same for the Heart pane, whose top is 0.06 m above its origin.
  static const _heartLineLift = 0.08;

  /// From this share of the way out on, the halves of an opening door fade.
  /// They are gone when they are out of the shaft, so they do not cut through
  /// what stands around it.
  static const _fadesFrom = 0.4;

  final ObstacleModels _models;
  final Balance _balance;

  /// Nothing further from the camera than this is drawn.
  final double viewEnd;

  /// Called with what there is too much of, and how much can be drawn.
  final void Function(String what, int most) tooMany;

  late final List<SceneSlot> _lines;
  late final List<SceneSlot> _heartLines;
  late final LinkLines _links;
  late final WindDust _dust;
  late final List<SceneSlot> _halves;
  late final List<SceneSlot> _buttons;
  late final List<SceneSlot> _rods;
  late final FlyingMetal _flying;

  /// The last door that the camera burst through. Its halves fly now.
  int? _burstDoor;

  /// Forgets everything about the last run.
  void clear() {
    _burstDoor = null;
    _flying.clear();
  }

  /// Starts the pieces of a door or rods that broke, [now] seconds into the
  /// run. Call it right after the step of the [event].
  void broke(GameState state, PaneBroken event, {required double now}) {
    final crash = event.cause == BreakCause.crash;
    if (event.obstacle == ObstacleType.rods) {
      _dropRods(state, event.paneId, crash: crash, now: now);
    } else if (event.obstacle == ObstacleType.door && crash) {
      _burstOpen(state, event.paneId, now: now);
    }
    // A door whose button broke slides open, which the state holds.
  }

  void _burstOpen(GameState state, int id, {required double now}) {
    final door = state.doors.firstWhere((door) => door.id == id);
    _burstDoor = id;
    for (var part = 0; part < 2; part++) {
      final side = part == 0 ? -1 : 1;
      _flying.releaseHalf(
        _models.door,
        ObstacleLooks.door,
        part: part,
        owner: id,
        side: side,
        // The rules have already moved them out of the way.
        x: side * door.previousSlide,
        depth: door.depth,
        reach: _balance.physics.shaftRadius,
        fallSpeed: state.fallSpeed,
        now: now,
      );
    }
  }

  void _dropRods(
    GameState state,
    int id, {
    required bool crash,
    required double now,
  }) {
    final rods = state.rods.firstWhere((rods) => rods.id == id);
    for (var rod = 0; rod < _balance.rodCount; rod++) {
      final direction = _directionOf(rods, rod);
      _flying.releaseRod(
        _models.rods,
        ObstacleLooks.rods,
        owner: id,
        rod: rod,
        x: _balance.physics.shaftRadius * math.cos(direction),
        depth: rods.depth,
        z: _balance.physics.shaftRadius * math.sin(direction),
        turn: direction + rods.swing,
        crash: crash,
        fallSpeed: state.fallSpeed,
        now: now,
      );
    }
  }

  double _directionOf(RodsState rods, int rod) =>
      rods.turn + rod * 2 * math.pi / _balance.rodCount;

  /// Places everything between the last two steps: at 0 as before the last one,
  /// at 1 as after it. [now] is in seconds into the run, whose [seed] gives the
  /// colours of Endless. [isOpen] says which depths lie in an open world.
  void draw(
    GameState state, {
    required double camera,
    required double mix,
    required double now,
    int seed = 0,
    bool Function(double depth)? isOpen,
  }) {
    final ring = ObstacleLooks.openingRing(
      world: state.world,
      room: state.room,
      seed: seed,
    );
    _drawLines(state, camera, mix, ring, isOpen: isOpen);
    _drawHeartLines(state, camera);
    _links.draw(state, camera, ring);
    _dust.draw(state, camera, now: now);
    _drawDoors(state, camera, mix);
    _drawRods(state, camera, mix);
    _flying.draw(now: now, cameraDepth: camera);
  }

  static double _mix(double from, double to, double mix) =>
      from + (to - from) * mix;

  bool _inView(double depth, double camera) =>
      depth >= camera && depth - camera < viewEnd;

  /// A ring at the opening of a gap or rotating pane, and a second line inside
  /// the rim of thick glass: one line for each hit that it takes. Only whole
  /// glass has them, because a line could lie where the glass has gone. A gap
  /// pane has its ring only in an open world.
  void _drawLines(
    GameState state,
    double camera,
    double mix,
    SceneLook ring, {
    required bool Function(double depth)? isOpen,
  }) {
    var used = 0;
    final panes = state.panes;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      if (!pane.isWhole || !_inView(pane.depth, camera)) continue;
      final distance = switch (pane.type) {
        PaneType.gap when isOpen?.call(pane.depth) ?? false =>
          _balance.gapDistance,
        PaneType.rotating => _balance.rotatingDistance,
        _ => null,
      };
      final isThick =
          pane.type == PaneType.thick &&
          pane.hitsLeft == _balance.thickPaneHits;
      if (distance == null && !isThick) continue;
      if (used == _lines.length) {
        tooMany('panes with lines', _mostLines);
        break;
      }
      final reach = (distance ?? 0) * _balance.physics.shaftRadius;
      final angle = _mix(pane.previousAngle, pane.angle, mix);
      _lines[used++]
        ..show(switch (pane.type) {
          PaneType.gap => _models.gapRing,
          PaneType.rotating => _models.openingRing,
          _ => _models.thickLine,
        }, distance == null ? ObstacleLooks.thickLine : ring)
        ..visible = true
        ..moveTo(
          x: pane.x + reach * math.cos(angle),
          depth: glassOriginDepth(pane) - _lineLift,
          z: pane.z + reach * math.sin(angle),
        );
    }
    _hideFrom(_lines, used);
  }

  /// One line for each hit that the Heart pane takes, with its rim, as on thick
  /// glass. The inner ones go first. Its glass is all there until it breaks, so
  /// no line can lie where there is none.
  void _drawHeartLines(GameState state, double camera) {
    var used = 0;
    final panes = state.panes;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      if (pane.type != PaneType.heart || !_inView(pane.depth, camera)) continue;
      // There is only one in a run.
      while (used < math.min(pane.hitsLeft - 1, _heartLines.length)) {
        _heartLines[used]
          ..show(_models.heartLines[used], ObstacleLooks.thickLine)
          ..visible = true
          ..moveTo(
            x: pane.x,
            depth: glassOriginDepth(pane) - _heartLineLift,
            z: pane.z,
          );
        used++;
      }
      break;
    }
    _hideFrom(_heartLines, used);
  }

  void _drawDoors(GameState state, double camera, double mix) {
    var halves = 0;
    var buttons = 0;
    final doors = state.doors;
    final way = _balance.physics.shaftRadius;
    for (var i = 0; i < doors.length; i++) {
      final door = doors[i];
      // The button is above the door, so it comes into view first.
      if (!door.isButtonBroken && _inView(door.buttonDepth, camera)) {
        if (buttons == _buttons.length) {
          tooMany('doors', _mostDoors);
          break;
        }
        for (var part = 0; part < 2; part++) {
          _buttons[buttons++]
            ..show(
              _models.button,
              part == 0 ? ObstacleLooks.buttonGlass : ObstacleLooks.buttonSign,
              part: part,
            )
            ..visible = true
            ..moveTo(x: door.buttonX, depth: door.buttonDepth, z: door.buttonZ);
        }
      }
      final slide = _mix(door.previousSlide, door.slide, mix);
      if (!_inView(door.depth, camera) ||
          slide >= way ||
          door.id == _burstDoor) {
        continue;
      }
      if (halves == _halves.length) {
        tooMany('doors', _mostDoors);
        break;
      }
      final fade = (1 - slide / way) / (1 - _fadesFrom);
      for (var part = 0; part < 2; part++) {
        _halves[halves++]
          ..show(_models.door, ObstacleLooks.door, part: part)
          ..visible = true
          ..fade = math.min(1, fade)
          ..moveTo(x: part == 0 ? -slide : slide, depth: door.depth, z: 0);
      }
    }
    _hideFrom(_halves, halves);
    _hideFrom(_buttons, buttons);
  }

  void _drawRods(GameState state, double camera, double mix) {
    var used = 0;
    final all = state.rods;
    final file = _models.rods.originOf(0);
    final hinge = _balance.physics.shaftRadius;
    for (var i = 0; i < all.length; i++) {
      final rods = all[i];
      if (rods.isBroken || !_inView(rods.depth, camera)) continue;
      if (used == _rods.length) {
        tooMany('sets of rods', _mostRods);
        break;
      }
      final swing = _mix(rods.previousSwing, rods.swing, mix);
      for (var rod = 0; rod < _balance.rodCount; rod++) {
        final direction = _directionOf(rods, rod);
        _rods[used++]
          ..show(_models.rods, ObstacleLooks.rods)
          ..visible = true
          ..moveTo(
            x: hinge * math.cos(direction) - file.x,
            depth: rods.depth,
            z: hinge * math.sin(direction) - file.z,
          )
          // The state turns from +x towards +z, the renderer the other way.
          ..turnTo(x: 0, y: -(direction + swing), z: 0);
      }
    }
    _hideFrom(_rods, used);
  }

  static void _hideFrom(List<SceneSlot> slots, int first) {
    for (var i = first; i < slots.length; i++) {
      slots[i].visible = false;
    }
  }
}

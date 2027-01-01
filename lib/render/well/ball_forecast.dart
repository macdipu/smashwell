import 'dart:math' as math;
import 'dart:typed_data';

import 'package:smashwell_core/smashwell_core.dart';

/// Works out where a ball goes by the rules, and what it meets first. It only
/// reads the state.
///
/// It moves the ball step by step as the rules do, and everything that moves
/// by itself too. What other balls will break on the way is not known, so look
/// again when something broke.
class BallForecast {
  BallForecast(this._balance, Iterable<ShardLayout> glass) {
    for (final layout in glass) {
      (_glass[layout.type] ??= {})[layout.pattern] = layout;
    }
  }

  final Balance _balance;
  final Map<PaneType, Map<int, ShardLayout>> _glass = {};
  PhysicsBalance get _physics => _balance.physics;

  /// As many steps as a ball can live.
  late final int most = stepsIn(_physics.ballLifeSeconds);

  /// Three numbers for each step: x, depth and z. The first is now.
  late final Float64List _path = Float64List(3 * (most + 1));
  double x(int step) => _path[3 * step];
  double depth(int step) => _path[3 * step + 1];
  double z(int step) => _path[3 * step + 2];

  /// The speed after each step, in the same way.
  late final Float64List _speeds = Float64List(3 * (most + 1));

  /// The last step that was worked out.
  int steps = 0;

  /// The step in which it meets something, or -1. The path of that step is the
  /// one it would have without.
  int contactStep = -1;

  /// What it meets, by its number in the state, and how deep that is.
  int contactId = -1;
  double contactDepth = 0;

  /// The first step in which it bounces off the wall, or -1.
  int wallStep = -1;

  /// The steps in which it goes through a pane without touching it, from the
  /// first on.
  final List<int> passes = [];

  double _x = 0;
  double _depth = 0;
  double _z = 0;
  double _vx = 0;
  double _vDepth = 0;
  double _vz = 0;

  /// The speed at the start, in metres a second.
  double vx = 0;
  double vDepth = 0;
  double vz = 0;

  static const double _dt = 1 / stepsPerSecond;

  /// Looks ahead for a ball that lives for [left] more steps. Its speed is
  /// that after [gone] steps of the look [before], which was right until now.
  /// Without one it is that of its last step, so nothing may have been in its
  /// way there.
  void look(
    GameState state,
    BallState ball,
    int left, {
    BallForecast? before,
    int gone = 0,
  }) {
    final half = _physics.ballGravity * _dt / 2;
    _x = ball.x;
    _depth = ball.depth;
    _z = ball.z;
    _vx = (ball.x - ball.previousX) / _dt;
    _vDepth = (ball.depth - ball.previousDepth) / _dt + half;
    _vz = (ball.z - ball.previousZ) / _dt;
    _blow(_windAt(state, ball.previousDepth));
    if (before != null) {
      _vx = before._speeds[3 * gone];
      _vDepth = before._speeds[3 * gone + 1];
      _vz = before._speeds[3 * gone + 2];
    }
    vx = _vx;
    vDepth = _vDepth;
    vz = _vz;
    contactStep = contactId = wallStep = -1;
    passes.clear();
    _keep(0);
    steps = math.min(most, math.max(0, left));
    for (var step = 1; step <= steps; step++) {
      _vDepth += half;
      final wind = _windAt(state, _depth);
      _blow(wind);
      _move(state, step);
      _vDepth += half;
      _blow(wind);
      _keep(step);
      if (contactStep >= 0) {
        steps = step;
        return;
      }
      if (_depth + _physics.ballRadius <
          state.cameraDepth + state.fallSpeed * step * _dt) {
        steps = step;
        return;
      }
    }
  }

  void _keep(int step) {
    _path[3 * step] = _x;
    _path[3 * step + 1] = _depth;
    _path[3 * step + 2] = _z;
    _speeds[3 * step] = _vx;
    _speeds[3 * step + 1] = _vDepth;
    _speeds[3 * step + 2] = _vz;
  }

  static WindState? _windAt(GameState state, double depth) {
    final winds = state.winds;
    for (var i = 0; i < winds.length; i++) {
      final wind = winds[i];
      if (depth < wind.depth) return null;
      if (depth < wind.bottomDepth) return wind;
    }
    return null;
  }

  void _blow(WindState? wind) {
    if (wind == null) return;
    final push = _balance.windPush * _dt / 2;
    _vx += push * math.cos(wind.turn);
    _vz += push * math.sin(wind.turn);
  }

  /// Through one step, from wall to wall.
  void _move(GameState state, int step) {
    final reach = _physics.shaftRadius - _physics.ballRadius;
    var left = _dt;
    for (var i = 0; i < 8 && left > 0; i++) {
      final wall = _timeToWall(reach);
      final used = math.min(left, wall);
      if (contactStep < 0) {
        final met = meets(
          state,
          step,
          x: _x,
          depth: _depth,
          z: _z,
          toX: _x + _vx * used,
          toDepth: _depth + _vDepth * used,
          toZ: _z + _vz * used,
        );
        if (met >= 0) {
          contactStep = step;
          contactId = met;
          contactDepth = _metDepth;
        } else if (_passed && (passes.isEmpty || passes.last < step - 1)) {
          passes.add(step);
        } else if (_passed) {
          passes.last = step;
        }
      }
      _x += _vx * used;
      _depth += _vDepth * used;
      _z += _vz * used;
      final square = _x * _x + _z * _z;
      if (square > reach * reach) {
        final scale = reach / math.sqrt(square);
        _x *= scale;
        _z *= scale;
      }
      left -= used;
      if (wall > used || contactStep >= 0) continue;
      if (wallStep < 0) wallStep = step;
      final turn =
          2 * (_vx * _x + _vz * _z) / math.max(1e-12, _x * _x + _z * _z);
      _vx = (_vx - turn * _x) * _physics.ballBounce;
      _vz = (_vz - turn * _z) * _physics.ballBounce;
      _vDepth *= _physics.ballBounce;
    }
  }

  double _timeToWall(double reach) {
    final a = _vx * _vx + _vz * _vz;
    if (a == 0) return double.infinity;
    final b = _x * _vx + _z * _vz;
    final c = _x * _x + _z * _z - reach * reach;
    final root = b * b - a * c;
    return root < 0 ? double.infinity : math.max(0, (math.sqrt(root) - b) / a);
  }

  double _metDepth = 0;

  /// Whether the last [meets] was in the plane of a pane that it did not touch.
  bool _passed = false;

  double _least = 2;
  int _met = -1;
  void _offer(double share, int id, double depth) {
    if (share >= _least) return;
    _least = share;
    _met = id;
    _metDepth = depth;
  }

  /// The number of the first thing that a ball touches on a straight way in
  /// one step, the one that is [ahead] steps from now. -1 if there is none.
  int meets(
    GameState state,
    int ahead, {
    required double x,
    required double depth,
    required double z,
    required double toX,
    required double toDepth,
    required double toZ,
  }) {
    _least = 2;
    _met = -1;
    _passed = false;
    final radius = _physics.ballRadius;
    final (dx, dDepth, dz) = (toX - x, toDepth - depth, toZ - z);
    final from = math.min(depth, toDepth);
    final to = math.max(depth, toDepth);
    final panes = state.panes;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      if (pane.depth > to + 1) break;
      if (pane.depth < from - 1) continue;
      _meetPane(state, ahead, pane, x, depth, z, dx, dDepth, dz);
    }
    final gems = state.gems;
    for (var i = 0; i < gems.length; i++) {
      final gem = gems[i];
      if (gem.depth > to + 1) break;
      if (gem.isBroken || gem.depth < from - 1) continue;
      var (gemX, gemZ, moveX, moveZ) = (gem.x, gem.z, 0.0, 0.0);
      if (gem.isCircling) {
        final part =
            2 *
            math.pi /
            (_balance.beatSeconds(_balance.circlingGemTurnBeats) *
                stepsPerSecond);
        final (cos, sin) = (math.cos(part * ahead), math.sin(part * ahead));
        final (endX, endZ) = (
          gem.x * cos - gem.z * sin,
          gem.x * sin + gem.z * cos,
        );
        final (back, side) = (math.cos(part), math.sin(part));
        gemX = endX * back + endZ * side;
        gemZ = endZ * back - endX * side;
        moveX = endX - gemX;
        moveZ = endZ - gemZ;
      }
      _offer(
        _shareToBall(
          x - gemX,
          depth - gem.depth,
          z - gemZ,
          dx - moveX,
          dDepth,
          dz - moveZ,
          _physics.gemRadius + radius,
        ),
        gem.id,
        gem.depth,
      );
    }
    final items = state.powerUps;
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item.isCollected || item.depth < from - 1 || item.depth > to + 1) {
        continue;
      }
      _offer(
        _shareToBall(
          x - item.x,
          depth - item.depth,
          z - item.z,
          dx,
          dDepth,
          dz,
          _physics.powerUpRadius + radius,
        ),
        item.id,
        item.depth,
      );
    }
    final doors = state.doors;
    for (var i = 0; i < doors.length; i++) {
      final door = doors[i];
      if (!door.isButtonBroken &&
          door.buttonDepth > from - 1 &&
          door.buttonDepth < to + 1) {
        _offer(
          _shareToBall(
            x - door.buttonX,
            depth - door.buttonDepth,
            z - door.buttonZ,
            dx,
            dDepth,
            dz,
            _balance.buttonRadius + radius,
          ),
          door.id,
          door.buttonDepth,
        );
      }
      _meetDoor(ahead, door, x, depth, z, dx, dDepth, dz);
    }
    final rods = state.rods;
    for (var i = 0; i < rods.length; i++) {
      if (rods[i].isBroken) continue;
      _meetRods(ahead, rods[i], x, depth, z, dx, dDepth, dz);
    }
    return _met;
  }

  /// How much of the way is done when a ball comes [reach] near to a place,
  /// from which everything is measured. 2 if it never does.
  static double _shareToBall(
    double x,
    double depth,
    double z,
    double dx,
    double dDepth,
    double dz,
    double reach,
  ) {
    final b = x * dx + depth * dDepth + z * dz;
    if (b >= 0) return 2;
    final c = x * x + depth * depth + z * z - reach * reach;
    if (c <= 0) return 0;
    final a = dx * dx + dDepth * dDepth + dz * dz;
    final root = b * b - a * c;
    if (root < 0) return 2;
    final share = c / (math.sqrt(root) - b);
    return share <= 1 ? share : 2;
  }

  /// In how many places a ball is tested on its way through a pane, and by how
  /// much it is made larger, so that none slips through between them. A ball
  /// that only just misses then counts as one that hits.
  static const _tests = 8;
  static const _slack = 0.01;

  final Float64List _shiftX = Float64List(32);
  final Float64List _shiftZ = Float64List(32);

  void _meetPane(
    GameState state,
    int ahead,
    PaneState pane,
    double x,
    double depth,
    double z,
    double dx,
    double dDepth,
    double dz,
  ) {
    final glass = _glass[pane.type]![pane.pattern]!;
    final half = glass.thickness / 2;
    final radius = _physics.ballRadius;
    final reach = half + radius;
    final away = depth - pane.depth;
    final hasOpening =
        pane.type == PaneType.gap ||
        pane.type == PaneType.rotating ||
        pane.type == PaneType.iris;
    // Where it comes into reach and goes out of it again.
    double enter;
    double leave;
    if (dDepth == 0) {
      if (away.abs() > reach) return;
      (enter, leave) = (0, 1);
    } else {
      final one = (-reach - away) / dDepth;
      final other = (reach - away) / dDepth;
      enter = math.max(0, math.min(one, other));
      leave = math.min(1, math.max(one, other));
      if (enter > leave) return;
    }
    if (pane.isWhole && !hasOpening) {
      // As in the rules, a ball belongs to the side that it is nearer to, and
      // only meets glass that it moves towards.
      if (away <= 0 ? dDepth <= 0 : dDepth >= 0) return;
      final (atX, atZ) = (x + dx * enter, z + dz * enter);
      final most = glass.radius + radius;
      if (atX * atX + atZ * atZ <= most * most) {
        _offer(enter, pane.id, pane.depth);
      }
      return;
    }
    var released = 0;
    for (var id = 0; id < glass.count; id++) {
      if (pane.isReleased(id)) released |= 1 << id;
    }
    if (glass.remaining(released) == 0) return;
    _passed = true;
    var angle = pane.angle;
    if (pane.type == PaneType.rotating && pane.isWhole) {
      angle += ahead * (pane.angle - pane.previousAngle);
    }
    final isIris = pane.type == PaneType.iris;
    if (isIris) {
      final opening = pane.isWhole ? _openingIn(state, ahead) : pane.opening;
      for (var id = 0; id < glass.count; id++) {
        final (middleX, middleZ) = glass.outlineOf(id).areaCentre;
        final blade = _balance.irisBlades.bladeAt(middleX, middleZ);
        _shiftX[id] = _balance.irisBlades.shiftX(blade, opening);
        _shiftZ[id] = _balance.irisBlades.shiftZ(blade, opening);
      }
    }
    final (cos, sin) = (math.cos(angle), math.sin(angle));
    for (var i = 0; i < _tests; i++) {
      final share = enter + (leave - enter) * i / (_tests - 1);
      final beside = (away + dDepth * share).abs() - half;
      final own = beside <= 0
          ? radius
          : math.sqrt(math.max(0, radius * radius - beside * beside));
      final (px, pz) = (x + dx * share - pane.x, z + dz * share - pane.z);
      final touched = glass.touching(
        released,
        x: px * cos + pz * sin,
        z: pz * cos - px * sin,
        radius: own + _slack,
        shiftX: isIris ? _shiftX : null,
        shiftZ: isIris ? _shiftZ : null,
      );
      if (touched == 0) continue;
      _offer(share, pane.id, pane.depth);
      return;
    }
  }

  /// How far iris panes are open, so many steps from now. See "Iris pane" in
  /// `docs/gameplay.md`.
  double _openingIn(GameState state, int ahead) {
    final (open, closed) = (_balance.irisOpenBeats, _balance.irisClosedBeats);
    final all = open + closed;
    final turns =
        (state.step + ahead) / (_balance.beatSeconds(all) * stepsPerSecond);
    final away = ((turns - turns.floor()) * all - (closed + open / 2)).abs();
    final beats = math.min(away, all - away);
    final widest = _balance.irisSize * _physics.shaftRadius;
    final change = (open / 2 - beats) / _balance.irisMoveBeats;
    return (_physics.cameraRadius + change * widest).clamp(0.0, widest);
  }

  void _meetDoor(
    int ahead,
    DoorState door,
    double x,
    double depth,
    double z,
    double dx,
    double dDepth,
    double dz,
  ) {
    final half = _balance.doorThickness / 2;
    final radius = _physics.ballRadius;
    final away = depth - door.depth;
    if (math.min(away, away + dDepth) > half + radius ||
        math.max(away, away + dDepth) < -half - radius) {
      return;
    }
    var slide = door.slide;
    if (door.isButtonBroken) {
      slide +=
          ahead *
          _physics.cameraRadius /
          stepsIn(_balance.levels.doorOpenSeconds);
    }
    if (slide >= _physics.shaftRadius) return;
    // Only the part of the step in which it is near enough.
    var (enter, leave) = (0.0, 1.0);
    if (dDepth != 0) {
      final one = (-half - radius - away) / dDepth;
      final other = (half + radius - away) / dDepth;
      enter = math.max(0, math.min(one, other));
      leave = math.min(1, math.max(one, other));
    }
    final near = radius + _slack;
    for (var i = 0; i < _tests; i++) {
      final share = enter + (leave - enter) * i / (_tests - 1);
      final up = away + dDepth * share;
      final beside = up - up.clamp(-half, half);
      for (var side = -1; side <= 1; side += 2) {
        // Each half begins at its straight edge and never ends.
        final over = math.min<double>(0, side * (x + dx * share) - slide);
        final isNear = over * over + beside * beside <= near * near;
        // Not away from a half that it has just hit. One that is drawn beside
        // its path can also be in it already.
        final closing =
            over * side * dx + beside * dDepth < 0 || over == 0 && beside == 0;
        if (isNear && closing) {
          _offer(share, door.id, door.depth);
          return;
        }
      }
    }
    _passed = true;
  }

  void _meetRods(
    int ahead,
    RodsState rods,
    double x,
    double depth,
    double z,
    double dx,
    double dDepth,
    double dz,
  ) {
    final reach = _balance.rodRadius + _physics.ballRadius;
    final away = depth - rods.depth;
    if (math.min(away, away + dDepth) > reach ||
        math.max(away, away + dDepth) < -reach) {
      return;
    }
    final swing = _swingIn(rods, ahead);
    for (var i = 0; i < _tests; i++) {
      final share = i / (_tests - 1);
      final (px, pz) = (x + dx * share, z + dz * share);
      final up = away + dDepth * share;
      for (var rod = 0; rod < _balance.rodCount; rod++) {
        final hinge = rods.turn + rod * 2 * math.pi / _balance.rodCount;
        final (hingeX, hingeZ) = (
          _physics.shaftRadius * math.cos(hinge),
          _physics.shaftRadius * math.sin(hinge),
        );
        final (alongX, alongZ) = (
          -math.cos(hinge + swing),
          -math.sin(hinge + swing),
        );
        final along = ((px - hingeX) * alongX + (pz - hingeZ) * alongZ).clamp(
          0.0,
          _balance.rodLength,
        );
        final besideX = px - hingeX - alongX * along;
        final besideZ = pz - hingeZ - alongZ * along;
        final square = besideX * besideX + besideZ * besideZ + up * up;
        // Away from a rod that it has just hit.
        final closing = besideX * dx + besideZ * dz + up * dDepth < 0;
        final near = reach + _slack;
        if (square <= near * near && closing) {
          _offer(share, rods.id, rods.depth);
          return;
        }
      }
    }
    _passed = true;
  }

  /// How far rods have swung, so many steps from now.
  double _swingIn(RodsState rods, int ahead) {
    if (rods.swing == rods.previousSwing) return rods.swing;
    final widest = _balance.rodSwingDegrees * math.pi / 180;
    final part = math.asin((rods.swing / widest).clamp(-1.0, 1.0)) / math.pi;
    final done =
        (rods.swing > rods.previousSwing ? part : 1 - part) +
        ahead / (_balance.beatSeconds(_balance.rodSwingBeats) * stepsPerSecond);
    return done < 1 ? widest * math.sin(math.pi * done) : 0;
  }
}

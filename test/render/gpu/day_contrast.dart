import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import 'open_stage.dart';
import 'stands_out.dart';

typedef _Lab = (double, double, double);

double _far(_Lab a, _Lab b) {
  final (x, y, z) = (a.$1 - b.$1, a.$2 - b.$2, a.$3 - b.$3);
  return math.sqrt(x * x + y * y + z * z);
}

double _median(List<double> values) {
  final sorted = values.toList()..sort();
  final half = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[half]
      : (sorted[half - 1] + sorted[half]) / 2;
}

/// A picture of a phone, 1080x2340, as colours of OKLab.
class _Picture {
  _Picture(this.data);

  static const int width = OpenStage.width * 3;
  static const int height = OpenStage.height * 3;

  final ByteData data;

  static final List<double> _linear = [
    for (var i = 0; i < 256; i++)
      if (i / 255 <= 0.04045)
        i / 255 / 12.92
      else
        math.pow((i / 255 + 0.055) / 1.055, 2.4).toDouble(),
  ];

  static double _cube(double value) => math.pow(value, 1 / 3).toDouble();

  bool has(int x, int y) => x >= 0 && y >= 0 && x < width && y < height;

  _Lab at(int x, int y) {
    final i = (y * width + x) * 4;
    final (r, g, b) = (
      _linear[data.getUint8(i)],
      _linear[data.getUint8(i + 1)],
      _linear[data.getUint8(i + 2)],
    );
    final l = _cube(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    final m = _cube(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    final s = _cube(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    return (
      0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
      1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
      0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    );
  }

  /// Whether a pixel shows something that [other] does not.
  bool differs(_Picture other, int x, int y) {
    final i = (y * width + x) * 4;
    for (var c = 0; c < 3; c++) {
      // 0.012 of the full range.
      if ((data.getUint8(i + c) - other.data.getUint8(i + c)).abs() > 3) {
        return true;
      }
    }
    return false;
  }
}

/// Measures how well things of play stand out by day, in the pictures of the
/// engine and by the rules of `tools/assets/preview_valley.py`, against the
/// limits of `daylight` in `tools/assets/style.json`.
class DayContrast {
  DayContrast(this.stage);

  final OpenStage stage;

  static final Map<String, dynamic> _limits =
      ((jsonDecode(File('tools/assets/style.json').readAsStringSync())
                  as Map<String, dynamic>)['daylight']
              as Map<String, dynamic>)['limits']
          as Map<String, dynamic>;
  static double _limit(String name) => (_limits[name] as num).toDouble();

  /// The least of each thing, and where that was.
  final Map<String, ({double value, String where})> _least = {};
  final List<String> _faults = [];

  /// By how many whole panes are before them: how many panes of runs were
  /// measured, and how many of them had less than the limit somewhere.
  final Map<int, int> panes = {};
  final Map<int, int> fainter = {};

  void _keep(String what, double value, String where) {
    final before = _least[what];
    if (before == null || value < before.value) {
      _least[what] = (value: value, where: where);
    }
  }

  void _need(String what, double value, String limit, String where) {
    _keep(what, value, where);
    if (!(value >= _limit(limit))) {
      _faults.add(
        '$what: ${value.toStringAsFixed(3)}, at least ${_limit(limit)}, $where',
      );
    }
  }

  void expectNoFaults() {
    for (final MapEntry(:key, :value) in _least.entries) {
      debugPrint(
        'by day, $key: ${value.value.toStringAsFixed(3)}, ${value.where}',
      );
    }
    _faults.forEach(debugPrint);
    expect(_faults, isEmpty);
  }

  /// Metres from the middle of the picture to its upper edge, for each metre
  /// ahead.
  double get _halfView =>
      math.tan(stage.balance.physics.verticalFovDegrees * math.pi / 360);

  double _scale(double away) => stage.scaleAt(away) * 3;

  /// All things one by one, with the camera at a place in a room.
  Future<void> measure({
    required int world,
    required int room,
    required double into,
  }) async {
    stage.lookClosely();
    final (:start, :length) = roomOf(stage, world, room);
    final where = 'world $world, room $room, ${into.toStringAsFixed(1)} m in';
    FakeState state() => openState(
      world: world,
      room: room,
      start: start,
      depth: length,
      into: into,
    );
    Future<_Picture> draw(void Function(FakeState state) put) async {
      final now = state();
      put(now);
      return _Picture(await stage.draw(now));
    }

    // Two panes, as far apart as in the picture of the style. What real rooms
    // have is measured by [measureRun].
    const panes = [12.5, 27.5];
    stage.scene.restart();
    final glass = await draw((state) {
      for (final (i, away) in panes.indexed) {
        state.panes.add(FakePane(id: 1 + i, depth: state.cameraDepth + away));
      }
    });
    for (final away in panes) {
      final (:least, :places) = _rim(glass, away);
      expect(places, greaterThan(100));
      _need('glass at ${away.round()} m', least, 'glassInPicture', where);
    }

    for (final away in [7.0, 15.0, 30.0]) {
      await _measureThings(state, away, where);
    }
  }

  /// Things behind whole panes: one 2 m before them, or that and others 5 m
  /// apart, as in real rooms. NO RULE SAYS HOW WELL THEY MUST STAND OUT THERE,
  /// so they are only written down.
  Future<void> measureBehindGlass({
    required int world,
    required int room,
    required double into,
  }) async {
    stage.lookClosely();
    final (:start, :length) = roomOf(stage, world, room);
    final where = 'world $world, room $room, ${into.toStringAsFixed(1)} m in';
    for (final (away, panes) in [
      (7.0, [5.0]),
      (15.0, [5.0, 10.0]),
      (30.0, [5.0, 10.0, 15.0]),
    ]) {
      FakeState state() {
        final state = openState(
          world: world,
          room: room,
          start: start,
          depth: length,
          into: into,
        );
        for (final (i, pane) in panes.indexed) {
          state.panes.add(FakePane(id: 1 + i, depth: state.cameraDepth + pane));
        }
        return state;
      }

      await _measureThings(state, away, where, behind: panes.length);
    }
  }

  /// All things [away] metres from the camera. Those [behind] panes, which the
  /// [state] has, need to reach no limit.
  Future<void> _measureThings(
    FakeState Function() state,
    double away,
    String where, {
    int behind = 0,
  }) async {
    Future<_Picture> draw(void Function(FakeState state) put) async {
      final now = state();
      put(now);
      return _Picture(await stage.draw(now));
    }

    final at = behind == 0
        ? 'at ${away.round()} m'
        : 'at ${away.round()} m behind $behind panes';
    void judge(String what, double value, String limit) => behind == 0
        ? _need(what, value, limit, where)
        : _keep(what, value, where);
    final empty = await draw((_) {});
    const names = [...GemKind.values, ...PowerUpKind.values];
    // Nine places. All kinds together, each three times over the turns, or
    // it would take hours.
    for (var turn = 0; turn < 3; turn++) {
      final kinds = <(double, double, Object)>[
        for (var i = 0; i < 9; i++)
          (
            (i % 3 - 1) * 1.4,
            (i ~/ 3 - 1) * 1.4,
            names[(i + 2 * turn + i ~/ 3) % names.length],
          ),
      ];
      final image = await draw((state) {
        for (final (i, (x, z, kind)) in kinds.indexed) {
          final depth = state.cameraDepth + away;
          if (kind is GemKind) {
            state.gems.add(
              FakeGem(id: 1 + i, depth: depth, x: x, z: z, kind: kind),
            );
          } else if (state.powerUps.length < 4) {
            state.powerUps.add(
              FakePowerUp(
                id: 1 + i,
                depth: depth,
                x: x,
                z: z,
                kind: kind as PowerUpKind,
              ),
            );
          }
        }
      });
      for (final (x, z, kind) in kinds) {
        final spot = _spot(image, empty, x, z, away, radius: 0.42);
        if (spot == null) continue;
        final name = '${(kind as Enum).name} $at';
        if (kind is GemKind) {
          judge('$name, body', spot.body, 'gems');
          if (spot.body < _limit('rimBelow')) {
            judge('$name, rim', spot.rim, 'rim');
          }
        } else {
          judge(name, spot.clear, 'powerUps');
        }
      }
    }
    final world = state().world;
    for (final isFree in [false, true]) {
      // Near the axis, where real paths are, and all over the picture, where
      // arcs lead: over the sky, and down to the snow. Only over turned land,
      // because no arc begins anywhere else.
      final hasArcs = behind == 0 && stage.source.turned.containsKey(world);
      for (final isHigh in [false, if (hasArcs) true]) {
        final reach = isHigh ? away * _halfView : 1.4;
        final thrown = _withBalls(
          state(),
          away,
          isFree: isFree,
          across: isHigh ? 0.3 * reach : reach,
          rows: isHigh
              ? [-0.75 * reach, -0.4 * reach, math.min(0.6 * reach, 11)]
              : [-reach, 0, reach],
        );
        final image = _Picture(await stage.draw(thrown));
        for (final ball in thrown.balls.where((ball) => ball.active)) {
          final spot = _spot(image, empty, ball.x, ball.z, away, radius: 0.15)!;
          final name =
              '${isFree ? 'free ball' : 'ball'}${isHigh ? ' on an arc' : ''}';
          judge('$name $at', spot.clear, isFree ? 'freeBall' : 'ball');
        }
      }
    }
  }

  /// Whole panes that are 6 to 34 m away in a [state] of a real run, seen
  /// through all the glass before them, without what flies in front of them.
  /// The limit holds for those with at most [mostBefore] others before them.
  /// All others are only written down. Gives how many there were.
  Future<int> measureRun(GameState state, {required int mostBefore}) async {
    final whole = [
      for (final pane in state.panes)
        if (pane.isWhole)
          if (pane.depth - state.cameraDepth case final away
              when away > 0 && away < 34)
            away,
    ];
    if (!whole.any((away) => away > 6)) return 0;
    // Broken glass before a pane hides parts of its rim, which is no matter of
    // colours.
    final only = openState(
      world: state.world,
      room: state.room,
      start: state.roomStartDepth,
      depth: state.roomEndDepth - state.roomStartDepth,
      into: state.cameraDepth - state.roomStartDepth,
    );
    only.panes.addAll([
      for (final pane in state.panes)
        if (pane.isWhole) FakePane(id: pane.id, depth: pane.depth),
    ]);
    stage.lookClosely();
    final image = _Picture(await stage.draw(only));
    for (final away in whole) {
      if (away <= 6) continue;
      final before = whole.where((other) => other < away).length;
      final least = _rim(image, away).least;
      panes[before] = (panes[before] ?? 0) + 1;
      if (least < _limit('glassInPicture')) {
        fainter[before] = (fainter[before] ?? 0) + 1;
      }
      final what = 'glass in a run behind $before panes';
      final where =
          'world ${state.world}, room ${state.room}, step ${state.step}, '
          '${away.toStringAsFixed(1)} m away of '
          '${whole.map((away) => away.toStringAsFixed(1)).join(', ')}';
      if (before <= mostBefore) {
        _need(what, least, 'glassInPicture', where);
      } else {
        _keep(what, least, where);
      }
    }
    return whole.where((away) => away > 6).length;
  }

  /// Nine balls that were thrown for free or not. The scene knows that from the
  /// events alone.
  FakeState _withBalls(
    FakeState state,
    double away, {
    required bool isFree,
    required double across,
    required List<double> rows,
  }) {
    for (var i = 0; i < 9; i++) {
      final (x, z) = ((i % 3 - 1) * across, rows[i ~/ 3]);
      final depth = state.cameraDepth + away;
      state.balls[i]
        ..active = true
        ..id = 1 + i
        ..x = x
        ..previousX = x
        ..z = z
        ..previousZ = z
        ..depth = depth
        ..previousDepth = depth;
    }
    stage.scene
      ..restart()
      ..afterStep(state, [
        BallThrown(ballsInThrow: 9, cost: isFree ? 0 : 1, ballsLeft: 0),
      ]);
    return state;
  }

  /// How far the clearer line of a rim is from what lies beside it, at the
  /// worst of 720 places.
  ({double least, int places}) _rim(_Picture image, double away) {
    final scale = _scale(away);
    var (least, places) = (double.infinity, 0);
    for (var k = 0; k < 720; k++) {
      final a = k * math.pi / 360;
      (int, int) at(double r) => (
        (_Picture.width / 2 + r * math.sin(a) * scale - 0.5).round(),
        (_Picture.height / 2 - r * math.cos(a) * scale - 0.5).round(),
      );
      final inside = [for (var i = 0; i < 23; i++) at(2.78 + 0.01 * i)];
      final around = [
        for (var n = 1; n <= 5; n++) at(3.02 + 6 / scale * n / 4),
      ];
      if (![...inside, ...around].every((p) => image.has(p.$1, p.$2))) continue;
      final beside = [for (final (x, y) in around) image.at(x, y)];
      final middle = (
        _median([for (final p in beside) p.$1]),
        _median([for (final p in beside) p.$2]),
        _median([for (final p in beside) p.$3]),
      );
      var best = 0.0;
      for (final (x, y) in inside) {
        best = math.max(best, _far(image.at(x, y), middle));
      }
      least = math.min(least, best);
      places++;
    }
    return (least: least, places: places);
  }

  /// How far a thing is from what was behind it: the middle of its inner
  /// pixels, and the mean of the clearest third and of the clearest tenth. Null
  /// if it is not there.
  ({double body, double clear, double rim})? _spot(
    _Picture image,
    _Picture empty,
    double x,
    double z,
    double away, {
    required double radius,
  }) {
    final scale = _scale(away);
    final (cx, cy) = (
      _Picture.width / 2 + x * scale,
      _Picture.height / 2 + z * scale,
    );
    final half = (0.62 * scale).ceil() + 3;
    final there = <(int, int)>[];
    var behind = (0.0, 0.0, 0.0);
    for (var py = cy.floor() - half; py < cy.floor() + half; py++) {
      for (var px = cx.floor() - half; px < cx.floor() + half; px++) {
        if (!image.has(px, py) || !image.differs(empty, px, py)) continue;
        there.add((px, py));
        final (l, a, b) = empty.at(px, py);
        behind = (behind.$1 + l, behind.$2 + a, behind.$3 + b);
      }
    }
    if (there.isEmpty) return null;
    final count = there.length;
    behind = (behind.$1 / count, behind.$2 / count, behind.$3 / count);
    final all = <double>[];
    final inner = <double>[];
    for (final (px, py) in there) {
      final far = _far(image.at(px, py), behind);
      all.add(far);
      final (dx, dy) = (px + 0.5 - cx, py + 0.5 - cy);
      final reach = 0.75 * radius * scale;
      if (dx * dx + dy * dy < reach * reach) inner.add(far);
    }
    all.sort((a, b) => b.compareTo(a));
    double clearest(int share) {
      final take = math.max(1, count ~/ share);
      return all.take(take).reduce((a, b) => a + b) / take;
    }

    if (inner.isEmpty) return null;
    return (body: _median(inner), clear: clearest(3), rim: clearest(10));
  }
}

// Measures the prototype of the open worlds: how well things stand out, whether
// pieces pop into view, and what a frame costs.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/open_world/open_world.dart';
import 'package:smashwell/render/open_world/place.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/scene_space.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import '../well/watched_renderer.dart';
import 'harness.dart';
import 'open_world_stage.dart';

/// Also draws the present well, and times both. Slow.
const _compare = bool.fromEnvironment('COMPARE');

/// Numbers of [Place.all] to measure, from 1. The dark ones, unless a run asks
/// for others.
const _worlds = String.fromEnvironment('WORLDS', defaultValue: '4,5,6');

const _width = 1080;
const _height = 2340;

typedef Lab = ({double l, double a, double b});

/// OKLab as in tools/assets/lib/colours.py.
Lab _oklab(double r, double g, double b) {
  double linear(double v) =>
      v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  double root(double v) => math.pow(v, 1 / 3).toDouble();
  final (lr, lg, lb) = (linear(r), linear(g), linear(b));
  final l = root(0.4122214708 * lr + 0.5363325363 * lg + 0.0514459929 * lb);
  final m = root(0.2119034982 * lr + 0.6806995451 * lg + 0.1073969566 * lb);
  final s = root(0.0883024619 * lr + 0.2817188376 * lg + 0.6299787005 * lb);
  return (
    l: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    a: 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    b: 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  );
}

double _apart(Lab a, Lab b) => math.sqrt(
  math.pow(a.l - b.l, 2) + math.pow(a.a - b.a, 2) + math.pow(a.b - b.b, 2),
);

Lab _labAt(List<int> picture, int pixel) => _oklab(
  picture[pixel * 4] / 255,
  picture[pixel * 4 + 1] / 255,
  picture[pixel * 4 + 2] / 255,
);

int _change(List<int> a, List<int> b, int pixel) {
  var most = 0;
  for (var i = pixel * 4; i < pixel * 4 + 3; i++) {
    most = math.max(most, (a[i] - b[i]).abs());
  }
  return most;
}

/// The OKLab distance between a thing and what was behind it: the mean over
/// the [share] of its pixels that stand out most. [within] is a radius around
/// the middle in pixels.
double _standsOut(
  List<int> without,
  List<int> with_, {
  double share = 1,
  double within = double.infinity,
}) {
  final found = <double>[];
  for (var y = 0; y < _height; y++) {
    for (var x = 0; x < _width; x++) {
      final (dx, dy) = (x - _width / 2, y - _height / 2);
      if (dx * dx + dy * dy > within * within) continue;
      final pixel = y * _width + x;
      if (_change(without, with_, pixel) < 6) continue;
      found.add(_apart(_labAt(without, pixel), _labAt(with_, pixel)));
    }
  }
  if (found.isEmpty) return double.nan;
  found.sort((a, b) => b.compareTo(a));
  final count = math.max(1, (found.length * share).round());
  return found.take(count).reduce((a, b) => a + b) / count;
}

/// Pixels for one metre, [away] metres down.
double _pixels(double away) =>
    _height / 2 / math.tan(37.5 * math.pi / 180) / away;

/// Every part of a gem or ball counts, but of glass only its edges.
final Map<String, (double, void Function(FakeState, double))> _things = {
  for (final kind in GemKind.values)
    kind.name: (
      1,
      (state, away) => state.gems.add(
        FakeGem(
          id: 3,
          depth: state.cameraDepth + away,
          x: 0.9,
          z: -1.2,
          kind: kind,
        ),
      ),
    ),
  'ball': (
    1,
    (state, away) => state.balls[0]
      ..active = true
      ..x = -0.8
      ..previousX = -0.8
      ..z = 1.2
      ..previousZ = 1.2
      ..depth = state.cameraDepth + away
      ..previousDepth = state.cameraDepth + away,
  ),
  'glass edges': (
    0.25,
    (state, away) => state.panes.add(
      FakePane(id: 1, depth: state.cameraDepth + away, pattern: 2)
        ..released.add(0),
    ),
  ),
};

void main() {
  if (!setUpGpuTests('open world numbers')) return;

  final weak = <String>[];

  Future<void> clarity(
    Stage stage,
    int world,
    String name, {
    Map<String, double>? limits,
  }) async {
    const depths = <double>[40, 460];
    final empty = <double, List<int>>{};
    for (final depth in depths) {
      await stage.show(emptyState(world, depth));
      empty[depth] = await stage.bytes();
    }
    for (final MapEntry(key: thing, value: (share, add)) in _things.entries) {
      final line = StringBuffer('$name, $thing:');
      for (final away in [7.0, 15.0, 30.0]) {
        var least = double.infinity;
        for (final depth in depths) {
          final without = empty[depth]!;
          final state = emptyState(world, depth);
          add(state, away);
          await stage.show(state);
          final found = _standsOut(
            without,
            await stage.bytes(),
            share: share,
            // Inside the ring.
            within: thing.startsWith('glass')
                ? 2.85 * _pixels(away)
                : double.infinity,
          );
          least = math.min(least, found);
        }
        line.write(' ${away.round()} m ${least.toStringAsFixed(3)}');
        if (limits != null) {
          final limit = limits[thing] ?? limits['gems']!;
          if (least < limit) {
            weak.add('$name, $thing at $away m: $least, under $limit');
          }
        }
      }
      debugPrint('$line');
    }
  }

  testWidgets('glass, gems and the ball stand out', (tester) async {
    final stage = await Stage.open(tester);
    for (final world in _worlds.split(',').map(int.parse)) {
      await clarity(
        stage,
        world,
        'open ${Place.names[world - 1]}',
        // Gems and ball as in standOut in tools/assets/style.json. Edges of
        // glass as drawn, with their tint, had 0.255 or more in the well. The
        // bright places do not keep these: their numbers are only printed.
        limits: world >= 4
            ? {'glass edges': 0.25, 'gems': 0.14, 'ball': 0.22}
            : null,
      );
    }
    expect(weak, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 20)));

  testWidgets('nothing pops into view', (tester) async {
    final stage = await Stage.open(tester);
    for (final world in _worlds.split(',').map(int.parse)) {
      var worst = 0.0;
      var share = 0.0;
      var pieces = 0;
      for (var depth = 60.0; depth < 660; depth += 23) {
        final state = emptyState(world, depth);
        await stage.show(state);
        final with_ = await stage.bytes();
        // Everything that came into the scene in the last 2 m.
        final fresh = [
          for (final slot in stage.renderer.slots)
            if (slot.visible &&
                slot.look.edgeStrength <= 0 &&
                placeOf(slot).y - state.cameraDepth % SceneSpace.originStep >
                    OpenWorld.reach - 2)
              slot,
        ];
        pieces += fresh.length;
        for (final slot in fresh) {
          slot.visible = false;
        }
        await stage.redraw();
        final without = await stage.bytes();
        for (final slot in fresh) {
          slot.visible = true;
        }
        var changed = 0;
        for (var pixel = 0; pixel < _width * _height; pixel++) {
          if (_change(with_, without, pixel) < 2) continue;
          final apart = _apart(_labAt(with_, pixel), _labAt(without, pixel));
          worst = math.max(worst, apart);
          if (apart > 0.02) changed++;
        }
        share = math.max(share, changed / (_width * _height));
      }
      debugPrint(
        'new pieces in ${Place.names[world - 1]}: $pieces, at most '
        '${worst.toStringAsFixed(3)} from what is behind, over 0.02 on '
        '${(share * 100).toStringAsFixed(2)}% of the picture',
      );
      expect(pieces, greaterThan(5));
      expect(worst, lessThan(0.08));
    }
  }, timeout: const Timeout(Duration(minutes: 20)));

  testWidgets('the surroundings stay inside their budget', (tester) async {
    final stage = await Stage.open(tester);
    for (final world in _worlds.split(',').map(int.parse)) {
      var calls = 0;
      var triangles = 0;
      var callsWithPanes = 0;
      var trianglesWithPanes = 0;
      var tris = 0;
      var frames = 0;
      for (var depth = 0.0; depth < worldMetres; depth += 7) {
        final state = emptyState(world, depth);
        await stage.show(state);
        final stats = stage.renderer.stats;
        calls = math.max(calls, stats.drawCalls);
        triangles = math.max(triangles, stats.triangles);
        tris += stats.triangles;
        frames++;
        if (frames % 8 != 0) continue;
        // More panes than any room has in view: one every 6 m.
        for (var i = 0; i < 10; i++) {
          state.panes.add(
            FakePane(id: i, depth: state.cameraDepth + 3 + 6 * i),
          );
        }
        await stage.show(state);
        callsWithPanes = math.max(
          callsWithPanes,
          stats.drawCalls - state.panes.length,
        );
        trianglesWithPanes = math.max(
          trianglesWithPanes,
          stats.triangles - state.panes.length * 214,
        );
      }
      debugPrint(
        '${Place.names[world - 1]}: at most $calls draw calls and $triangles '
        'triangles, ${tris ~/ frames} on average; with 10 rings '
        '$callsWithPanes and $trianglesWithPanes',
      );
      // 145 calls are left for everything else in the worst frame. The place
      // with halos goes over 55, until its rings and motes are batched.
      final limit = world >= 5 ? 90 : 60;
      expect(callsWithPanes, lessThanOrEqualTo(limit));
      expect(trianglesWithPanes, lessThanOrEqualTo(30000));
    }
  }, timeout: const Timeout(Duration(minutes: 20)));

  if (!_compare) return;

  testWidgets('the present well, to compare', (tester) async {
    final stage = await Stage.open(tester, well: true);
    for (final world in [1, 7]) {
      await clarity(stage, world, 'well w0$world');
    }
    for (final world in [1, 7]) {
      final state = fullState(world, 45);
      final ms = await stage.cost(state);
      final stats = stage.renderer.stats;
      debugPrint(
        'well w0$world: ${ms.toStringAsFixed(2)} ms, ${stats.drawCalls} draw '
        'calls, ${stats.triangles} triangles',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 20)));

  testWidgets('what the light costs', (tester) async {
    final stage = await Stage.open(tester);
    final world = Place.names.indexOf('glow') + 1;
    List<SlotPart> lights({required bool? ofRings}) => [
      for (final slot in stage.renderer.slots)
        if (slot.visible && slot.look.finish == SceneFinish.halo)
          if (ofRings == null || (placeOf(slot).x == 0) == ofRings) slot,
    ];
    for (final ofRings in [true, false]) {
      final counts = <int>[];
      final covers = <double>[];
      final largest = <double>[];
      final deepest = <int>[];
      for (var depth = 40.0; depth < 600; depth += 23) {
        await stage.show(fullState(world, depth));
        final camera = stage.renderer.cameraDepth % SceneSpace.originStep;
        var covered = 0;
        var points = 0;
        var most = 0;
        final each = <SlotPart, int>{};
        final found = lights(ofRings: ofRings);
        for (var y = 18; y < _height; y += 36) {
          for (var x = 18; x < _width; x += 36) {
            var count = 0;
            for (final slot in found) {
              final place = placeOf(slot);
              final away = place.y - camera;
              // The shader has faded it out closer than this.
              if (away < 4) continue;
              final scale = _pixels(away);
              final dx = (x - _width / 2) / scale - place.x;
              final dz = (y - _height / 2) / scale - place.z;
              final far = math.sqrt(dx * dx + dz * dz);
              if (far > slot.shape.radius || (ofRings && far < 2.55)) continue;
              count++;
              each[slot] = (each[slot] ?? 0) + 1;
            }
            points++;
            if (count > 0) covered++;
            most = math.max(most, count);
          }
        }
        counts.add(each.length);
        covers.add(100 * covered / points);
        largest.add(100 * each.values.fold<int>(0, math.max) / points);
        deepest.add(most);
      }
      double mean(List<num> list) =>
          list.fold<double>(0, (a, b) => a + b) / list.length;
      debugPrint(
        'light of ${ofRings ? 'rings' : 'things'}: ${mean(counts).round()} in '
        'view, at most ${counts.reduce(math.max)}; covers '
        '${mean(covers).round()}%, at most ${covers.reduce(math.max).round()}%;'
        ' the largest ${mean(largest).round()}%, at most '
        '${largest.reduce(math.max).round()}%; at most '
        '${deepest.reduce(math.max)} on each other',
      );
    }

    // By turns, so that other work on this computer changes all alike.
    final modes = <String, Set<bool?>>{
      'all lights': {},
      'none at rings': {true},
      'none at things': {false},
      'no light': {null},
    };
    final times = {for (final mode in modes.keys) mode: <double>[]};
    for (var round = 0; round < 8; round++) {
      for (final MapEntry(key: mode, value: off) in modes.entries) {
        await stage.show(fullState(world, 45));
        for (final which in off) {
          for (final slot in lights(ofRings: which)) {
            slot.visible = false;
          }
        }
        await stage.redraw();
        await stage.bytes();
        final clock = Stopwatch()..start();
        for (var i = 0; i < 4; i++) {
          await stage.redraw();
          await stage.bytes();
        }
        if (round > 0) {
          times[mode]!.add(clock.elapsedMicroseconds / 4000);
        }
        if (round == 7) {
          final list = times[mode]!..sort();
          debugPrint(
            'light, $mode: ${list[3].toStringAsFixed(1)} ms (from '
            '${list.first.toStringAsFixed(1)} to '
            '${list.last.toStringAsFixed(1)}), '
            '${stage.renderer.stats.drawCalls} draw calls',
          );
        }
      }
    }
  }, timeout: const Timeout(Duration(minutes: 20)));

  testWidgets('what a frame costs', (tester) async {
    final stage = await Stage.open(tester);
    for (final world in _worlds.split(',').map(int.parse)) {
      final name = Place.names[world - 1];
      final ms = await stage.cost(fullState(world, 45));
      final stats = stage.renderer.stats;
      debugPrint(
        'open $name: ${ms.toStringAsFixed(2)} ms, ${stats.drawCalls} draw '
        'calls, ${stats.triangles} triangles, ${_layers(stage)}',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 20)));
}

/// How many see-through things lie over each other, on a grid of 36 pixels.
/// Counts whole outlines, also where something solid hides them.
String _layers(Stage stage) {
  final camera = stage.renderer.cameraDepth % SceneSpace.originStep;
  final discs = <({double x, double z, double away, double from, double to})>[
    // The broken pane.
    (x: 0, z: 0, away: 6.5, from: 0, to: 3),
    for (final slot in stage.renderer.slots)
      if (slot.visible && slot.look.isSeeThrough)
        () {
          final place = placeOf(slot);
          final isBand =
              slot.look.finish == SceneFinish.halo &&
              place.x == 0 &&
              place.z == 0;
          return (
            x: place.x,
            z: place.z,
            away: place.y - camera,
            from: isBand ? 2.55 : 0.0,
            to: slot.look.finish == SceneFinish.glass ? 3.0 : slot.shape.radius,
          );
        }(),
  ];
  var sum = 0;
  var most = 0;
  var points = 0;
  for (var y = 18; y < _height; y += 36) {
    for (var x = 18; x < _width; x += 36) {
      var count = 0;
      for (final disc in discs) {
        if (disc.away <= 0) continue;
        final scale = _pixels(disc.away);
        final dx = (x - _width / 2) / scale - disc.x;
        final dz = (y - _height / 2) / scale - disc.z;
        final far = math.sqrt(dx * dx + dz * dz);
        if (far >= disc.from && far <= disc.to) count++;
      }
      points++;
      sum += count;
      most = math.max(most, count);
    }
  }
  return 'see-through layers ${(sum / points).toStringAsFixed(2)} on average, '
      '$most at most';
}

// Measures the real scene of the open worlds: how well things stand out,
// whether pieces pop into view, and what a frame costs. A kit that is not in
// the repository yet is measured with --dart-define=KIT=<its folder>.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/open_world.dart';
import 'package:smashwell/render/scene_space.dart';
import 'package:smashwell/render/well/in_world.dart';
import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import '../well/watched_renderer.dart';
import 'harness.dart';
import 'open_world_stage.dart';

/// Where to save pictures to judge it by, if given.
const _pictures = String.fromEnvironment('PICTURES');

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
  if (openWorlds.isEmpty) {
    test('open worlds', () {}, skip: 'There is no kit yet.');
    return;
  }
  if (!setUpGpuTests('open worlds')) return;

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
    for (final world in openWorlds) {
      await clarity(
        stage,
        world,
        'world $world',
        // Gems and ball as in standOut in tools/assets/style.json. Edges of
        // glass as drawn, with their tint, had 0.255 or more in the well.
        limits: {'glass edges': 0.25, 'gems': 0.14, 'ball': 0.22},
      );
    }
    expect(weak, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 20)));

  testWidgets('nothing pops into view', (tester) async {
    final stage = await Stage.open(tester);
    for (final world in openWorlds) {
      var worst = 0.0;
      var share = 0.0;
      var pieces = 0;
      for (var depth = 60.0; depth < 660; depth += 45) {
        final state = emptyState(world, depth);
        await stage.show(state);
        final with_ = await stage.bytes();
        // Everything that came into the scene in the last 2 m.
        final fresh = [
          for (final slot in stage.renderer.slots)
            if (slot.visible &&
                slot.look.edgeStrength <= 0 &&
                placeOf(slot).y -
                        slot.shape.surface.aabb.max.y -
                        state.cameraDepth % SceneSpace.originStep >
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
        'new pieces in world $world: $pieces, at most '
        '${worst.toStringAsFixed(3)} from what is behind, over 0.02 on '
        '${(share * 100).toStringAsFixed(2)}% of the picture',
      );
      expect(pieces, greaterThan(5));
      expect(worst, lessThan(0.08));
    }
  }, timeout: const Timeout(Duration(minutes: 20)));

  testWidgets('the surroundings stay inside their budget', (tester) async {
    final stage = await Stage.open(tester);
    for (final world in openWorlds) {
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
        if (frames % 4 != 0) continue;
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
        'world $world: at most $calls draw calls and $triangles '
        'triangles, ${tris ~/ frames} on average; with 10 rings '
        '$callsWithPanes and $trianglesWithPanes',
      );
      expect(callsWithPanes, lessThanOrEqualTo(70));
      expect(trianglesWithPanes, lessThanOrEqualTo(30000));
    }
  }, timeout: const Timeout(Duration(minutes: 20)));

  testWidgets('the whole game stays inside its limits', (tester) async {
    final stage = await Stage.open(tester);
    final balance = Balance.parse(
      File('assets/config/balance.json').readAsStringSync(),
    );
    for (final world in openWorlds) {
      final sim = InWorldSim(world, ScriptedGameSim(balance));
      stage.scene.restart();
      var calls = 0;
      var callsStep = 0;
      var triangles = 0;
      while (sim.state.phase != RunPhase.ended) {
        stage.scene.afterStep(sim.state, sim.step());
        // Often enough to meet every pane that breaks: shards fly for a second.
        if (sim.state.step % 6 != 0) continue;
        stage.scene.draw(sim.state, 1);
        await stage.redraw();
        final stats = stage.renderer.stats;
        if (stats.drawCalls > calls) {
          calls = stats.drawCalls;
          callsStep = sim.state.step;
        }
        triangles = math.max(triangles, stats.triangles);
      }
      debugPrint(
        'scripted run in world $world: at most $calls draw calls, at step '
        '$callsStep, and $triangles triangles',
      );
      expect(calls, lessThanOrEqualTo(200));
      expect(triangles, lessThanOrEqualTo(60000));
    }
  }, timeout: const Timeout(Duration(minutes: 10)));

  if (_pictures == '') return;

  testWidgets('pictures', (tester) async {
    final stage = await Stage.open(tester);
    for (final world in openWorlds) {
      for (final depth in [45.0, 380.0, 660.0]) {
        final state = fullState(world, depth);
        // One of them with an opening.
        state.panes[1] = FakePane(
          id: 2,
          depth: state.cameraDepth + 14,
          angle: 0.9,
          type: PaneType.gap,
        );
        await stage.show(state);
        final name = 'w${'$world'.padLeft(2, '0')}_open_${depth.round()}';
        File('$_pictures/$name.png')
            .writeAsBytesSync(await stage.bytes(png: true));
        final stats = stage.renderer.stats;
        debugPrint(
          '$name: ${stats.drawCalls} draw calls, ${stats.triangles} triangles',
        );
      }
    }
  });
}

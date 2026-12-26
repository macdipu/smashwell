// Endless in the real scene: walled wells as today, and open worlds with the
// models of world 2 in place of all other kits. Pictures come with
// --dart-define=PICTURES=<folder>, and 24 worlds instead of a few with
// --dart-define=ENDLESS_WORLDS=24.

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/colour_maths.dart';
import 'package:smashwell/render/open_world/endless_world.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell_core/smashwell_core.dart';

import 'harness.dart';
import 'open_stage.dart';
import 'stands_out.dart';

const _worlds = int.fromEnvironment('ENDLESS_WORLDS', defaultValue: 3);
const _seed = int.fromEnvironment('ENDLESS_SEED', defaultValue: 2026);

/// The nearest of 10,000 seeds in endless_world_test.dart to a limit: glass,
/// amber, jade, star and power-ups.
const _nearestWalled = [(9073, 4), (4961, 1), (5906, 1), (5348, 1), (4317, 1)];
const _nearestOpen = [(293, 2), (5755, 2), (5387, 3), (8978, 3), (9714, 2)];

void main() {
  if (!setUpGpuTests('Endless')) return;
  final all = {for (var world = 1; world <= 24; world++) world};
  final kinds = [
    ('walled', KitLibrary.made, _nearestWalled),
    ('open', all, _nearestOpen),
  ];

  for (final (name, open, nearest) in kinds) {
    testWidgets('24 $name worlds in a row look different', (tester) async {
      final stage = OpenStage(tester, open);
      await stage.open();
      if (OpenStage.large) stage.showLarge();
      stage.scene.seed = _seed;
      final seen = <int, List<Color>>{};
      for (var room = 1; room <= 24; room++) {
        final (:start, :length) = roomOf(stage, 0, room);
        final state = openState(
          world: 0,
          room: room,
          start: start,
          depth: length,
          into: 0.4 * length,
        );
        fillUsual(state);
        final id = EndlessWorld.idOf(_seed, room);
        expect(stage.kits.has(id), name == 'open');
        final image = await stage.draw(
          state,
          '${name}_${'$room'.padLeft(2, '0')}',
        );
        expect(stage.renderer.walls(stage.models).isEmpty, name == 'open');
        // The colours at the same 160 places.
        seen[room] = [
          for (var y = 0; y < 16; y++)
            for (var x = 0; x < 10; x++)
              Color.fromARGB(
                255,
                pixel(image, 18 + 36 * x, 24 + 48 * y, OpenStage.width)[0],
                pixel(image, 18 + 36 * x, 24 + 48 * y, OpenStage.width)[1],
                pixel(image, 18 + 36 * x, 24 + 48 * y, OpenStage.width)[2],
              ),
        ];
      }
      double apart(int a, int b) {
        var sum = 0.0;
        for (final (i, colour) in seen[a]!.indexed) {
          sum += colourDistance(colour, seen[b]![i]);
        }
        return sum / seen[a]!.length;
      }

      final pairs = [
        for (var a = 1; a <= 24; a++)
          for (var b = a + 1; b <= 24; b++) (apart(a, b), a, b),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      final next = [
        for (final pair in pairs)
          if (pair.$3 == pair.$2 + 1) pair,
      ];
      final middle = pairs[pairs.length ~/ 2];
      debugPrint(
        '$name: most alike ${pairs.first}, in a row ${next.first}, '
        'middle $middle',
      );
      // With one hue for all worlds, light and strength alone make them differ:
      // by 0.020, 0.050 and 0.080 walled, 0.016, 0.036 and 0.056 open.
      final least = name == 'open' ? (0.018, 0.04, 0.065) : (0.027, 0.07, 0.1);
      expect(pairs.first.$1, greaterThan(least.$1));
      expect(next.first.$1, greaterThan(least.$2));
      expect(middle.$1, greaterThan(least.$3));
    });

    testWidgets('everything stands out in $name worlds', (tester) async {
      final stage = OpenStage(tester, open);
      await stage.open();
      final found = <String, (double, String)>{};
      for (final (seed, room) in [
        ...nearest,
        for (var i = 0; i < _worlds; i++) (_seed + i ~/ 6, 1 + i % 6),
      ]) {
        stage.scene.seed = seed;
        final least = await expectStandsOut(
          stage,
          0,
          [room],
          places: const [0.4],
          depths: _worlds < 24 ? const [7] : const [7, 15, 30],
        );
        for (final MapEntry(:key, :value) in least.entries) {
          final known = found[key];
          if (known == null || value < known.$1) {
            found[key] = (value, 'seed $seed, room $room');
          }
        }
      }
      for (final MapEntry(:key, value: (value, where)) in found.entries) {
        debugPrint('$name, $key: ${value.toStringAsFixed(3)} ($where)');
      }
    }, timeout: const Timeout(Duration(hours: 1)));
  }

  testWidgets('the fullest rooms of Endless and their borders are inside the '
      'limits', (tester) async {
    final stage = OpenStage(tester, all);
    await stage.open();
    stage.scene.seed = _seed;
    var most = (calls: 0, triangles: 0);
    var land = (calls: 0, triangles: 0);
    for (final room in [1, 2, 3, 4, 5, 6]) {
      final (:start, :length) = roomOf(stage, 0, room);
      for (final into in [
        for (var part = 0.02; part < 0.8; part += 0.12) part * length,
        // Two open worlds are in view.
        length - 55,
        length - 30,
        length - 8,
      ]) {
        stage.scene.restart();
        final state = openState(
          world: 0,
          room: room,
          start: start,
          depth: length,
          into: into,
        );
        fillAll(state);
        stage.breakThree(state, exploding: true);
        await stage.draw(state);
        most = larger(most, (calls: stage.calls, triangles: stage.triangles));
        land = larger(land, await stage.costOf(stage.renderer.land));
        stage.breakGems(state, steps: 0, kind: GemKind.jade);
        await stage.draw(state);
        most = larger(most, (calls: stage.calls, triangles: stage.triangles));
      }
    }
    debugPrint('fullest rooms of Endless: at most $most, of the world $land');
    expect(most.calls, inInclusiveRange(100, mostCalls));
    expect(most.triangles, lessThanOrEqualTo(mostTriangles));
    expect(land.calls, inInclusiveRange(20, mostLandCalls));
    expect(land.triangles, inInclusiveRange(20000, mostLandTriangles));
  });
}

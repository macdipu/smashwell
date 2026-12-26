// Burst, Rain and what they do, with the real rules, in real pixels. Pictures
// come with --dart-define=PICTURES=<folder>.
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import '../well/obstacle_room.dart';
import 'harness.dart';
import 'in_world.dart';
import 'open_stage.dart';

/// See the test that uses it.
const _lowest = [1, 7, 12, 14, 22];

void main() {
  if (!setUpGpuTests('power-ups')) return;

  /// Plays the test room as a player would who hits everything.
  Future<void> play(
    OpenStage stage,
    int world, {
    required Future<void> Function(GameState state, List<GameEvent> events)
    after,
  }) async {
    final sim = stage.rooms.start(stage.rooms.powerUpRoom());
    stage.scene.restart();
    final state = sim.state;
    var next = 0;
    while (state.phase == RunPhase.playing && state.cameraDepth < 100) {
      if (state.heldPowerUp != null) sim.usePowerUp();
      if (state.step >= next) {
        bool near(double depth, double reach) =>
            depth > state.cameraDepth + 3 && depth < state.cameraDepth + reach;
        final item = state.powerUps
            .where((item) => !item.isCollected && near(item.depth, 9))
            .firstOrNull;
        final gem = state.gems
            .where((gem) => !gem.isBroken && near(gem.depth, 9))
            .firstOrNull;
        final pane = state.panes
            .where((pane) => pane.isWhole && near(pane.depth, 9))
            .firstOrNull;
        if ((item ?? gem ?? pane) != null) next = state.step + 40;
        if (item != null) {
          throwAt(sim, item.x, item.depth, item.z);
        } else if (gem != null) {
          throwAt(sim, gem.x, gem.depth, gem.z);
        } else if (pane != null) {
          throwAt(sim, 0.4, pane.depth, 0.3);
        }
      }
      final events = sim.step();
      stage.scene.afterStep(state, events);
      await after(InWorld(world, state, room: 3), events);
    }
  }

  // Nearest, where they have the least. The lowest worlds of all 24,
  // or all of them with --dart-define=ALL_WORLDS=true.
  testWidgets('power-ups stand out in walled worlds', (tester) async {
    final stage = OpenStage(tester, {});
    await stage.open();
    stage.lookClosely();
    const down = 7.0;
    // Of openState.
    const into = 40.0;
    const all = bool.fromEnvironment('ALL_WORLDS');
    final worlds = all ? [for (var w = 1; w <= 24; w++) w] : _lowest;
    final low = <String>[];
    for (final world in worlds) {
      final found = <String, double>{};
      for (final (where, glass) in [
        ('', null),
        (' on glass', 1.5),
        (' behind glass', -1.5),
      ]) {
        FakeState state() {
          final made = openState(world: world, start: 0);
          if (glass != null) {
            made.panes.add(FakePane(id: 1, depth: into + down + glass));
          }
          return made;
        }

        stage.scene.restart();
        final full = state();
        for (final kind in PowerUpKind.values) {
          full.powerUps.add(
            FakePowerUp(
              id: kind.index,
              depth: into + down,
              x: kind.index - 1,
              z: kind.index.isEven ? 1 : -1,
              kind: kind,
            ),
          );
        }
        final behind = await stage.draw(state());
        final image = await stage.draw(full, 'stand_out_w$world$where');
        void measure(String what, double x, double z) => found['$what$where'] =
            stage.contrast(behind, image, down, x: x, z: z, within: 0.7);
        for (final item in full.powerUps) {
          measure(item.kind.name, item.x, item.z);
        }
      }
      debugPrint(
        'walled $world: ${found.entries.map((e) => '${e.key} '
            '${e.value.toStringAsFixed(3)}').join(', ')}',
      );
      for (final MapEntry(:key, :value) in found.entries) {
        if (value < 0.14) low.add('world $world, $key: $value');
      }
    }
    expect(low, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 20)));

  // Metal mirrors the walls, so a ball looks different at every place.
  for (final (where, open, worlds) in [
    ('walled', const <int>{}, [for (var w = 1; w <= 24; w++) w]),
    ('open', const {2, 12}, const [2, 12]),
  ]) {
    testWidgets('free balls stand out and are unlike paid ones in $where '
        'worlds', (tester) async {
      final stage = OpenStage(tester, open);
      await stage.open();
      stage.lookClosely();
      const down = 7.0;
      const into = 40.0;
      const places = [
        (1.0, 1.0),
        (-1.7, 0.0),
        (0.0, 0.0),
        (0.3, -2.1),
        (-1.0, -1.0),
      ];
      final low = <String>[];
      var (leastSeen, leastUnlike) = (double.infinity, double.infinity);
      for (final world in worlds) {
        for (final (glassAt, glass) in [
          ('no glass', null),
          ('on glass', 1.5),
          ('behind glass', -1.5),
        ]) {
          Future<ByteData> shot({int? cost}) {
            final state = openState(world: world, start: 0);
            if (glass != null) {
              state.panes.add(FakePane(id: 1, depth: into + down + glass));
            }
            stage.scene.restart();
            if (cost != null) {
              for (final (i, (x, z)) in places.indexed) {
                state.balls[i]
                  ..active = true
                  ..id = 5 + i
                  ..x = x
                  ..previousX = x
                  ..z = z
                  ..previousZ = z
                  ..depth = into + down
                  ..previousDepth = into + down;
              }
              stage.scene.afterStep(state, [
                BallThrown(
                  ballsInThrow: places.length,
                  cost: cost,
                  ballsLeft: 9,
                ),
              ]);
            }
            return stage.draw(state);
          }

          final behind = await shot();
          final paid = await shot(cost: 1);
          final free = await shot(cost: 0);
          for (final (x, z) in places) {
            double from(ByteData other, double within) =>
                stage.contrast(other, free, down, x: x, z: z, within: within);
            final (seen, unlike) = (from(behind, 0.4), from(paid, 0.3));
            leastSeen = math.min(leastSeen, seen);
            leastUnlike = math.min(leastUnlike, unlike);
            final at = 'world $world, $glassAt, ($x, $z)';
            if (seen < 0.16) low.add('$at: stands out by $seen');
            if (unlike < 0.12) low.add('$at: $unlike from a paid ball');
          }
        }
      }
      debugPrint(
        'free balls, $where: stand out by at least '
        '${leastSeen.toStringAsFixed(3)}, at least '
        '${leastUnlike.toStringAsFixed(3)} from a paid ball',
      );
      expect(low, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 20)));
  }

  testWidgets('a free ball costs one draw call, also while it fades in', (
    tester,
  ) async {
    final stage = OpenStage(tester, {});
    await stage.open();
    for (final down in [1.6, 7.0]) {
      stage.scene.restart();
      final state = openState(world: 6, start: 0);
      state.balls.first
        ..active = true
        ..id = 5
        ..depth = state.cameraDepth + down
        ..previousDepth = state.cameraDepth + down;
      stage.scene.afterStep(state, const [
        BallThrown(ballsInThrow: 1, cost: 0, ballsLeft: 9),
      ]);
      await stage.draw(state);
      final ball = stage.renderer
          .showing(stage.models.ball, look: ItemLooks.freeBall)
          .single;
      expect(ball.fade, down < 2 ? lessThan(1) : 1);
      expect((await stage.costOf([ball])).calls, 1);
    }
  });

  // As in the guideline for flashing light: what counts is where the relative
  // luminance changes by 0.1 or more. The brightest world of all 24, or the
  // three brightest in finer steps with --dart-define=ALL_WORLDS=true.
  testWidgets('explosions light up under a quarter of any 10 degrees', (
    tester,
  ) async {
    final stage = OpenStage(tester, {});
    await stage.open();
    const across = OpenStage.width;
    const along = OpenStage.height;
    // On a phone 6.6 cm wide, 30 cm from the eye.
    final radius = 300 * math.tan(5 * math.pi / 180) / 66 * across;

    List<double> light(ByteData image) => [
      for (var i = 0; i < across * along; i++)
        Color.fromARGB(
          255,
          image.getUint8(i * 4),
          image.getUint8(i * 4 + 1),
          image.getUint8(i * 4 + 2),
        ).computeLuminance(),
    ];

    /// The largest share of a circle that changed.
    double lit(List<double> before, List<double> after) {
      // Counts from the left edge, so that a row of a circle is one difference.
      final counts = [
        for (var y = 0; y < along; y++) List.filled(across + 1, 0),
      ];
      for (var y = 0; y < along; y++) {
        for (var x = 0; x < across; x++) {
          final i = y * across + x;
          final changed =
              (after[i] - before[i]).abs() >= 0.1 &&
              math.min(before[i], after[i]) < 0.8;
          counts[y][x + 1] = counts[y][x] + (changed ? 1 : 0);
        }
      }
      var most = 0;
      for (var middleY = 0; middleY < along; middleY += 8) {
        for (var middleX = 0; middleX <= across; middleX += 8) {
          var count = 0;
          final top = math.max(0, (middleY - radius).ceil());
          for (var y = top; y < math.min(along, middleY + radius); y++) {
            final up = (y - middleY).toDouble();
            final half = math.sqrt(math.max(0, radius * radius - up * up));
            count +=
                counts[y][math.min(across, (middleX + half).round())] -
                counts[y][math.max(0, (middleX - half).round())];
          }
          most = math.max(most, count);
        }
      }
      return most / (math.pi * radius * radius);
    }

    var worst = 0.0;
    final wrong = <String>[];
    const all = bool.fromEnvironment('ALL_WORLDS');
    for (final world in all ? const [1, 7, 12] : const [7]) {
      // Balls of a throw, each this many metres from the axis. Two throws.
      for (final (name, throws) in const [
        ('one', [(step: 0, balls: 1, away: 0.0)]),
        ('four close together', [(step: 0, balls: 4, away: 0.5)]),
        ('four', [(step: 0, balls: 4, away: 1.0)]),
        (
          'eight in two steps',
          [(step: 0, balls: 4, away: 1.4), (step: 1, balls: 4, away: 1.0)],
        ),
        (
          'eight, 6 steps apart',
          [(step: 0, balls: 4, away: 1.4), (step: 6, balls: 4, away: 1.0)],
        ),
      ]) {
        for (final down
            in all ? const [4.0, 5.0, 6.0, 8.0] : const [4.0, 6.0]) {
          stage.scene.restart();
          final state = openState(world: world, start: 0);
          final before = light(await stage.draw(state));
          var most = 0.0;
          for (var step = 0; step < 22; step++) {
            stage.scene.afterStep(state, [
              for (final (i, thrown) in throws.indexed)
                if (thrown.step == step)
                  for (var ball = 0; ball < thrown.balls; ball++)
                    BallExploded(
                      x: thrown.away * math.cos(ball * math.pi / 2 + i * 0.8),
                      depth: state.cameraDepth + down,
                      z: thrown.away * math.sin(ball * math.pi / 2 + i * 0.8),
                    ),
            ]);
            if (step % (all ? 2 : 4) != 0) continue;
            most = math.max(most, lit(before, light(await stage.draw(state))));
          }
          worst = math.max(worst, most);
          debugPrint(
            'w$world, $name at $down m: '
            '${(100 * most).toStringAsFixed(1)}% of a circle',
          );
          // It must still be seen.
          if (most > 0.25 || most < 0.001) {
            wrong.add('w$world, $name at $down m: $most');
          }
        }
      }
    }
    debugPrint('at most ${(100 * worst).toStringAsFixed(1)}% of a circle');
    expect(wrong, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 10)));

  testWidgets('frame times with explosions', (tester) async {
    if (!const bool.fromEnvironment('COST')) {
      markTestSkipped('Measures with --dart-define=COST=true.');
      return;
    }
    final stage = OpenStage(tester, {2});
    await stage.open();
    stage.showLarge();
    // More than any room has, and four explosions that clear three panes.
    // In turns, because other programs slow the computer down now and then.
    final times = <String, List<double>>{};
    for (var round = 0; round < 12; round++) {
      for (final (what, breaks, exploding) in [
        ('nothing breaks', false, false),
        ('three panes break', true, false),
        ('three panes break by explosions', true, true),
      ]) {
        stage.scene.restart();
        final state = openState(room: 3, start: 996, into: 60);
        fillAll(state);
        if (breaks) stage.breakThree(state, exploding: exploding);
        await stage.draw(state);
        expect(stage.renderer.flashes, hasLength(exploding ? 4 : 0));
        final key =
            '$what, ${stage.calls} draw calls, ${stage.triangles} triangles';
        (times[key] ??= []).add(await stage.frameTime(state));
      }
    }
    for (final MapEntry(:key, :value) in times.entries) {
      value.sort();
      debugPrint(
        '$key: least ${value.first.toStringAsFixed(1)} ms a frame, middle '
        '${value[value.length ~/ 2].toStringAsFixed(1)} ms',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10)));

  for (final world in [1, 2]) {
    testWidgets('the test room in world $world', (tester) async {
      final stage = OpenStage(tester, {2});
      await stage.open();
      if (OpenStage.large) stage.showLarge();
      var flash = -1;
      var most = 0;
      var cleared = 0;
      final seen = <String>{};
      final tag = 'w0$world';
      await play(
        stage,
        world,
        after: (state, events) async {
          final step = state.step;
          final broken = events.whereType<PaneBroken>().length;
          if (events.any((e) => e is BallExploded)) {
            flash = step;
            cleared = math.max(cleared, broken);
          }
          final age = step - flash;
          final isNew = events.any(
            (e) => e is PowerUpCollected || e is BallThrown,
          );
          final flashing =
              flash > 0 && const {0, 2, 5, 9, 14, 18, 30}.contains(age);
          if (!flashing && !isNew && step % 30 != 0) return;
          await stage.draw(state, '${tag}_${'$step'.padLeft(4, '0')}');
          most = math.max(most, stage.calls);
          if (stage.renderer.flashes.isNotEmpty) seen.add('flash');
          for (final slot in stage.renderer.showing(stage.models.ball)) {
            seen.add(slot.look == ItemLooks.freeBall ? 'free ball' : 'ball');
          }
          for (final kind in PowerUpKind.values) {
            if (stage.renderer.showing(stage.models.powerUp(kind)).isNotEmpty) {
              seen.add(kind.name);
            }
          }
        },
      );
      debugPrint('$tag: $seen, at most $cleared panes at once, $most calls');
      expect(seen, {'burst', 'rain', 'flash', 'ball', 'free ball'});
      expect(cleared, greaterThanOrEqualTo(3));
      expect(most, lessThanOrEqualTo(200));
    });
  }
}

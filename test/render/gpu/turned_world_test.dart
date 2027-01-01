// The turned world in the real scene: what it costs, and that its land and sky
// have no holes and never jump.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/turned_world/turned_place.dart';
import 'package:smashwell/render/turned_world/turned_style.dart';
import 'package:smashwell/render/well/flying_shards.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../app/runs/game_levels.dart';
import '../open_world/kits.dart';
import '../well/fake_sim.dart';
import '../well/watched_renderer.dart';
import 'harness.dart';
import 'open_stage.dart';
import 'stands_out.dart';
import 'turned_stage.dart';

const _slopes = [0.0, 5.0, 10.0];

/// A small old phone, a usual one, a very tall one and a small tablet.
const _screens = [
  Size(180, 320),
  Size(180, 390),
  Size(180, 420),
  Size(300, 400),
];

/// The most that the land may cost with its sky, pieces and gates, and all of a
/// picture. See "The turned world" in docs/architecture.md.
const _mostLandCalls = 22;
const _mostLandTriangles = 20000;
const Cost _mostHolders = (calls: 6, triangles: 3000);

void main() {
  if (!setUpGpuTests('the turned world')) return;

  /// The end of world 1 and the first 1,000 m.
  const end = 1100.0;

  FakeState at(double camera) => FakeState()
    ..cameraDepth = camera
    ..previousCameraDepth = camera;

  for (final slope in _slopes) {
    for (final size in _screens) {
      testWidgets('at a slope of $slope the land has no hole at $size', (
        tester,
      ) async {
        final stage = TurnedStage(tester, slope: slope, size: size);
        await stage.open();
        // Only the ground, without haze, in front of a colour that it never
        // has.
        final style = TurnedStyle.snowVillage.atSlope(slope);
        stage.renderer
          ..setFog(
            color: const Color(0xFFFF00FF),
            start: 100000000,
            end: 1000000000,
          )
          ..setDaylight(
            Daylight(
              slope: style.slope,
              sunHeight: 1,
              sunTurn: 0,
              sunlight: const Color(0xFF404040),
              shade: const Color(0xFFC0C0C0),
              hazeEnd: 1000000000,
              calm: 0,
            ),
          );
        final grounds = _land(stage.renderer).skip(3).toList();
        expect(grounds, hasLength(TurnedPlace.groundsInView));
        final (width, height) = (stage.width, stage.height);
        final scale =
            height /
            2 /
            math.tan(stage.balance.physics.verticalFovDegrees * math.pi / 360);
        for (var camera = 0.0; camera < end; camera += 6.7) {
          stage.scene.draw(at(camera), 1);
          for (final part in <PlacedPart>[
            ...stage.renderer.slots,
            for (final group in stage.renderer.groups) ...group.parts.cast(),
          ]) {
            part.visible = grounds.contains(part);
          }
          final image = await stage.picture();
          var holes = 0;
          for (var y = height ~/ 2; y < height; y += 2) {
            for (var x = 0; x < width; x += 2) {
              final (side, down) = (
                (x + 0.5 - width / 2) / scale,
                (y + 0.5 - height / 2) / scale,
              );
              // Where the line of sight meets the usual ground. The ground is
              // as wide as the view up to 180 m, and hills hide less than 4 m.
              final away = (style.metresAbove + 4) / math.max(down, 1e-6);
              if (away > 180 || side.abs() * away > 105) continue;
              final [r, g, b, _] = pixel(image, x, y, width);
              if (r > 200 && g < 60 && b > 200) holes++;
            }
          }
          expect(holes, 0, reason: 'at $camera m');
        }
      });
    }

    testWidgets('at a slope of $slope land and sky never jump', (tester) async {
      final stage = TurnedStage(
        tester,
        slope: slope,
        size: const Size(180, 390),
      );
      await stage.open();
      var most = (share: 0.0, camera: 0.0);
      var shimmer = 0.0;
      Future<ByteData> from(double camera) async {
        stage.scene.draw(at(camera), 1);
        return await stage.picture();
      }

      // Two pictures 1 cm apart, all over the world. Every border of a ground
      // and the move of the scene at 1,000 m lie between such a pair.
      for (var n = 1; n * 2 < end; n++) {
        final before = await from(n * 2 - 0.005);
        final own = _changed(before, await from(n * 2 + 0.005));
        if (own < 0.002) {
          if (own > most.share) most = (share: own, camera: n * 2.0);
          continue;
        }
        // Edges of houses and firs near the camera shimmer in every step, in a
        // picture as small as this. A jump changes more than the step before.
        final usual = _changed(await from(n * 2 - 0.015), before);
        shimmer = math.max(shimmer, usual);
        final jump = own - usual;
        if (jump > most.share) most = (share: jump, camera: n * 2.0);
      }
      debugPrint(
        'slope $slope: at most ${(most.share * 100).toStringAsFixed(3)}% of '
        'the pixels jump, at ${most.camera} m; edges shimmer by at most '
        '${(shimmer * 100).toStringAsFixed(3)}%',
      );
      expect(most.share, lessThan(0.002));
      // What goes on and off in every step is no jump, but far more than edges.
      expect(shimmer, lessThan(0.006));
    });
  }

  testWidgets('the fullest Calm room is inside the limits', (tester) async {
    final stage = OpenStage.turned(tester, all: true);
    await stage.open();
    const start = 720 + 2 * 138.0;
    const none = (calls: 0, triangles: 0);
    var (glass, gems, all, land) = (none, none, none, none);
    final parts = <String, Cost>{};
    for (var into = 0.0; into < 138; into += 12) {
      stage.scene.restart();
      final state = openState(room: 3, start: start, into: into);
      fillAll(state);
      stage.breakThree(state, exploding: true);
      await stage.draw(state);
      expect(stage.scene.liveShards, FlyingShards.capacity);
      glass = larger(glass, (calls: stage.calls, triangles: stage.triangles));
      final scenery = <PlacedPart>[
        ..._land(stage.renderer),
        for (final group in stage.renderer.groups) ...group.parts.cast(),
      ];
      land = larger(land, await stage.costOf(scenery));
      for (final (name, own) in [
        ('sky', _land(stage.renderer).take(1)),
        ('mountains', _land(stage.renderer).skip(1).take(2)),
        ('ground', _land(stage.renderer).skip(3)),
        (
          'pieces',
          stage.renderer.groups.take(8).expand((group) => group.parts),
        ),
        (
          'holders',
          stage.renderer.groups.skip(8).expand((group) => group.parts),
        ),
      ]) {
        parts[name] = larger(
          parts[name] ?? none,
          await stage.costOf(own.cast()),
        );
      }

      stage.breakGems(state, steps: 0, kind: GemKind.jade);
      await stage.draw(state);
      all = larger(all, (calls: stage.calls, triangles: stage.triangles));
      for (final steps in [0, 2, 12]) {
        stage.scene.restart();
        final state = openState(room: 3, start: start, into: into);
        fillAll(state);
        stage.breakGems(state, steps: steps);
        await stage.draw(state);
        gems = larger(gems, (calls: stage.calls, triangles: stage.triangles));
      }
    }
    debugPrint(
      'fullest Calm room over land: $glass with glass flying, $gems with gems, '
      '$all with both; of the land $land: $parts',
    );
    for (final cost in [glass, gems, all]) {
      expect(cost.calls, lessThanOrEqualTo(mostCalls));
      expect(cost.triangles, lessThanOrEqualTo(mostTriangles));
    }
    expect(land.calls, inInclusiveRange(10, _mostLandCalls));
    expect(land.triangles, inInclusiveRange(5000, _mostLandTriangles));
    expect(parts['holders']!.calls, lessThanOrEqualTo(_mostHolders.calls));
    expect(
      parts['holders']!.triangles,
      lessThanOrEqualTo(_mostHolders.triangles),
    );
  });

  testWidgets('only the holders in use are drawn', (tester) async {
    final stage = TurnedStage(tester, slope: 5, size: const Size(180, 390));
    await stage.open();
    final gates = stage.renderer.groups.skip(8).toList();
    int faces(int kind) =>
        (gates[kind].parts.first as PlacedPart).shape.triangleCount;
    Future<Cost> cost(List<double> depths) async {
      // The kinds begin anew, with the first.
      stage.scene.restart();
      stage.scene.draw(at(100), 1);
      await stage.picture();
      final (calls, triangles) = (stage.calls, stage.triangles);
      final state = at(100);
      for (final (i, depth) in depths.indexed) {
        state.panes.add(FakePane(id: i, depth: depth));
      }
      stage.scene
        ..restart()
        ..draw(state, 1);
      for (final slot in stage.renderer.slots) {
        if (!_land(stage.renderer).contains(slot)) slot.visible = false;
      }
      await stage.picture();
      return (
        calls: stage.calls - calls,
        triangles: stage.triangles - triangles,
      );
    }

    expect(await cost([110]), (calls: 1, triangles: faces(0)));
    expect(await cost([110, 120, 130, 140]), (
      calls: 3,
      triangles: 2 * faces(0) + faces(1) + faces(2),
    ));
    // The fourth is coming into view, and is the first copy of its kind. The
    // draw call of the solid one goes past it.
    expect(await cost([110, 120, 130, 160]), (
      calls: 4,
      triangles: 3 * faces(0) + faces(1) + faces(2),
    ));
  });

  // The veil that Surroundings asks for, in real pixels: over sky, land, walls
  // and halos, but not over things of play.
  for (final (name, source) in [
    ('an open world', BorrowedKits.ofGame()),
    ('a walled one', BorrowedKits(const {}, turned: TurnedStyle.made)),
  ]) {
    testWidgets('a veil hides the change to $name', (tester) async {
      final stage = TurnedStage(
        tester,
        size: const Size(180, 390),
        source: source,
      );
      await stage.open();
      final speed = stage.balance.worldSpeed(1);
      final next = stage.balance.worldSpeed(2);
      FakeState place(int world, int room, double into) => at(1000 + into)
        ..world = world
        ..room = room
        ..roomStartDepth = 1000
        ..roomEndDepth = 1138;
      Future<ByteData> show(FakeState state, {bool gem = false}) async {
        if (gem) {
          state.gems.add(FakeGem(id: 1, depth: state.cameraDepth + 9));
        }
        await tester.runAsync(() async {
          stage.scene.draw(state, 1);
          await stage.kits.allSettled();
          for (var i = 0; i < 40; i++) {
            stage.kits.uploadOne(stage.renderer);
          }
          stage.kits.forgetFailures();
          stage.scene.draw(state, 1);
        });
        return await stage.picture();
      }

      final haze = TurnedStyle.snowVillage.haze;
      final wanted = [
        for (final part in [haze.r, haze.g, haze.b]) (part * 255).round(),
      ];
      // How far the picture is from the haze: on average, and at the worst
      // pixel.
      ({double mean, int most}) far(ByteData image) {
        var (sum, most) = (0, 0);
        for (var y = 0; y < stage.height; y++) {
          for (var x = 0; x < stage.width; x++) {
            final p = pixel(image, x, y, stage.width);
            var far = 0;
            for (var c = 0; c < 3; c++) {
              far = math.max(far, (p[c] - wanted[c]).abs());
            }
            sum += far;
            most = math.max(most, far);
          }
        }
        return (mean: sum / stage.width / stage.height, most: most);
      }

      final clear = far(await show(place(1, 6, 138 - 3.5 * speed)));
      final half = far(await show(place(1, 6, 138 - 1.5 * speed)));
      final last = far(await show(place(1, 6, 138 - 0.001)));
      final first = far(await show(place(2, 1, 0.001)));
      final after = far(await show(place(2, 1, 3.5 * next)));
      debugPrint(
        'far from the haze: $clear, half closed $half, at the border $last and '
        '$first, open again $after',
      );
      expect(clear.mean, greaterThan(30));
      expect(half.mean, inInclusiveRange(0.3 * clear.mean, 0.7 * clear.mean));
      expect(last.most, lessThan(4));
      expect(first.most, lessThan(4));
      expect(after.mean, greaterThan(30));
      // A gem is as clear as ever.
      expect(
        far(await show(place(1, 6, 138 - 0.001), gem: true)).most,
        greaterThan(100),
      );
    });
  }

  testWidgets('a run goes from world 1 into world 2 while its kit loads', (
    tester,
  ) async {
    final stage = OpenStage.turned(tester);
    await stage.open();
    final (:scene, :kits) = (scene: stage.scene, kits: stage.kits);
    final sim = await Future.value(
      gameRuns(gameBalance(startBalls: 1000000), firstSeed: 7).start(),
    );
    final state = sim.state;
    await tester.runAsync(
      () async => await scene.prepare(state, limit: KitLibrary.loadLimit),
    );
    scene.restart();
    final player = SelfPlayer();
    final watch = Stopwatch();
    // Milliseconds of the longest frame, and of its part that places things.
    final frames = <String, ({double all, double placing, int count})>{};
    var wait = Duration.zero;
    int? readyAt;
    int? borderAt;
    while (state.world == 1 || state.room == 1) {
      player.play(sim);
      watch
        ..reset()
        ..start();
      scene
        ..afterStep(state, sim.step())
        ..draw(state, 1);
      final placing = watch.elapsedMicroseconds / 1000;
      // Sends all to the GPU.
      await tester.pump(const Duration(microseconds: 16667));
      final all = watch.elapsedMicroseconds / 1000;
      final isLoading = state.world == 1 && state.room >= 5 && readyAt == null;
      if (isLoading && kits.isReady(2)) readyAt = state.step;
      if (state.world == 2) borderAt ??= state.step;
      // The first ones run code that was never used before.
      final name = state.step < 60
          ? 'first second'
          : isLoading
          ? 'while world 2 loads'
          : 'world ${state.world}, room ${state.room}';
      final before = frames[name] ?? (all: 0.0, placing: 0.0, count: 0);
      frames[name] = (
        all: math.max(before.all, all),
        placing: math.max(before.placing, placing),
        count: before.count + 1,
      );
      if (!isLoading) continue;
      // What holds this up would hold up the next frame.
      await tester.runAsync(() async {
        watch.reset();
        await Future<void>.delayed(const Duration(milliseconds: 1));
        if (watch.elapsed > wait) wait = watch.elapsed;
      });
    }
    String ms(double time) => time.toStringAsFixed(1);
    for (final MapEntry(:key, value: (:all, :placing, :count))
        in frames.entries) {
      debugPrint(
        '$key: $count frames, at most ${ms(all)} ms, of that ${ms(placing)} '
        'ms to place things',
      );
    }
    debugPrint(
      'the kit of world 2 was ready ${(borderAt! - readyAt!) / 60} s before '
      'the border; the longest wait between frames was '
      '${ms(wait.inMicroseconds / 1000)} ms',
    );
    // Long before anyone could wait for it. The well behind a lost kit would
    // show here too.
    expect(borderAt - readyAt, greaterThan(20 * stepsPerSecond));
    expect(kits[2], isNotNull);
    expect(stage.renderer.walls(stage.models), isEmpty);
  });
}

/// The sky, the two rows of mountains and the grounds, in this order.
Iterable<PlacedPart> _land(WatchedRenderer renderer) => renderer.slots.where(
  (slot) =>
      slot.look.finish == SceneFinish.scenery ||
      slot.look.finish == SceneFinish.sky,
);

/// The share of pixels that differ by more than a tenth of the full range.
double _changed(ByteData a, ByteData b) {
  var count = 0;
  for (var i = 0; i < a.lengthInBytes; i += 4) {
    for (var c = 0; c < 3; c++) {
      if ((a.getUint8(i + c) - b.getUint8(i + c)).abs() > 25) {
        count++;
        break;
      }
    }
  }
  return count / (a.lengthInBytes / 4);
}

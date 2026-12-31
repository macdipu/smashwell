// The turned world in the real scene: what it costs, and that its land and sky
// have no holes and never jump.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/turned_world/turned_place.dart';
import 'package:smashwell/render/turned_world/turned_style.dart';
import 'package:smashwell/render/well/flying_shards.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import '../well/watched_renderer.dart';
import 'day_contrast.dart';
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
      ByteData? before;
      // Two pictures 1 cm apart, all over the world. Every border of a ground
      // and the move of the scene at 1,000 m lie between such a pair.
      for (var n = 1; n * 2 < end; n++) {
        for (final camera in [n * 2 - 0.005, n * 2 + 0.005]) {
          stage.scene.draw(at(camera), 1);
          final image = await stage.picture();
          if (camera > n * 2) {
            final share = _changed(before!, image);
            if (share > most.share) most = (share: share, camera: camera);
          }
          before = image;
        }
      }
      debugPrint(
        'slope $slope: at most ${(most.share * 100).toStringAsFixed(3)}% of '
        'the pixels change at once, at ${most.camera} m',
      );
      expect(most.share, lessThan(0.002));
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

  /// Places in every room of world 1, and how many metres into it.
  final calmPlaces = [
    for (var room = 1; room <= roomsPerWorld; room++)
      for (final into in [8.0, 38.0, 68.0, 98.0]) (room: room, into: into),
  ];

  // The limits of the style file, measured as preview_valley.py does.
  testWidgets('things of play stand out in all rooms of world 1', (
    tester,
  ) async {
    final day = DayContrast(OpenStage.turned(tester));
    await day.stage.open();
    for (final (:room, :into) in calmPlaces) {
      await day.measure(world: 1, room: room, into: into);
    }
    day.expectNoFaults();
  }, timeout: const Timeout(Duration(minutes: 10)));

  testWidgets('things of play stand out across the change to world 2', (
    tester,
  ) async {
    final day = DayContrast(OpenStage.turned(tester));
    await day.stage.open();
    final length = day.stage.balance.roomDepth(1);
    // The haze closes over the last three seconds and opens over the next.
    for (final left in [30.0, 22.0, 16.0, 11.0, 5.0, 0.5]) {
      await day.measure(world: 1, room: 6, into: length - left);
    }
    for (final into in [0.5, 5.0, 11.0, 16.0, 22.0, 26.0, 40.0]) {
      await day.measure(world: 2, room: 1, into: into);
    }
    day.expectNoFaults();
  }, timeout: const Timeout(Duration(minutes: 10)));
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

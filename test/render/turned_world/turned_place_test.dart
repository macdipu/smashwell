// The land of the turned world, with its real shapes and no GPU: where it is,
// that it has no holes and that nothing jumps or comes too close.
import 'dart:io';
import 'dart:math' as math;

import 'package:flame_3d/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/flame3d/well_camera.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/scene_space.dart';
import 'package:smashwell/render/turned_world/turned_kit.dart';
import 'package:smashwell/render/turned_world/turned_place.dart';
import 'package:smashwell/render/well/obstacle_looks.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../open_world/kits.dart';
import '../well/fake_sim.dart';
import '../well/watched_renderer.dart';
import 'dry_renderer.dart';

const _slopes = [0.0, 5.0, 10.0];

/// Pictures of a phone that is wide, a usual one and one that is very tall.
const _aspects = [0.75, 0.4615, 0.42];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  final fov = balance.physics.verticalFovDegrees;

  /// All of world 1, and the 1,000 m after which the scene is moved.
  final worldEnd = roomsPerWorld * balance.roomDepth(1);
  final end = worldEnd + 300;

  late DryRenderer renderer;
  late TurnedPlace place;
  late TurnedKit kit;
  final tooMany = <String>[];

  Future<void> open(double slope) async {
    renderer = DryRenderer();
    kit = await readTurnedKit(renderer, slope: slope);
    tooMany.clear();
    place = TurnedPlace(
      renderer,
      kit,
      fogEnd: WellScene.fogEnd,
      tooMany: (what, most) => tooMany.add('$most $what'),
    );
  }

  FakeState at(double camera) => FakeState()
    ..cameraDepth = camera
    ..previousCameraDepth = camera;

  void draw(double camera, [FakeState? state]) {
    renderer.placeCamera(depth: camera, fieldOfView: fov);
    place.draw(state ?? at(camera), camera);
  }

  // As the place adds them.
  SlotPart sky() => renderer.slots[0];
  List<SlotPart> backdrops() => renderer.slots.sublist(1, 1 + 2);
  List<SlotPart> grounds() =>
      renderer.slots.sublist(3, 3 + TurnedPlace.groundsInView);
  List<List<PlacedPart>> pieces() => [
    for (final group in renderer.groups.take(kit.pieces.length))
      group.parts.cast(),
  ];
  List<List<PlacedPart>> gates() => [
    for (final group in renderer.groups.skip(kit.pieces.length))
      group.parts.cast(),
  ];

  /// The corners of a part, in metres right, down the flight and below it.
  List<Vector3> cornersOf(PlacedPart part) {
    final at = part.shape.surface.positions;
    final origin = part.space.originDepth;
    return [
      for (var i = 0; i < at.length; i += 3)
        if (part.matrix.transformed3(Vector3(at[i], at[i + 1], at[i + 2]))
            case final p)
          Vector3(p.x, origin - p.y, p.z),
    ];
  }

  /// How near the faces of a part come to the axis, seen along it.
  double nearest(PlacedPart part) {
    final corners = cornersOf(part);
    final order = part.shape.surface.indices;
    var least = double.infinity;
    for (var i = 0; i < order.length; i += 3) {
      final face = [
        for (var c = 0; c < 3; c++)
          if (corners[order[i + c]] case final p) (p.x, p.z),
      ];
      var (left, right) = (false, false);
      for (var c = 0; c < 3; c++) {
        final (ax, az) = face[c];
        final (bx, bz) = face[(c + 1) % 3];
        final (dx, dz) = (bx - ax, bz - az);
        final square = dx * dx + dz * dz;
        final along = square == 0
            ? 0.0
            : (-(ax * dx + az * dz) / square).clamp(0.0, 1.0);
        final (x, z) = (ax + dx * along, az + dz * along);
        least = math.min(least, math.sqrt(x * x + z * z));
        final side = ax * bz - az * bx;
        if (side > 0) left = true;
        if (side < 0) right = true;
      }
      // The axis goes through the face.
      if (left != right) least = 0;
    }
    return least;
  }

  test('up and ahead of the land are turned by the slope', () {
    for (final degrees in _slopes) {
      final slope = degrees * math.pi / 180;
      final part = PlacedPart(ModelShape.sky(), SceneSpace())..slope = slope;
      void expectWay(Vector3 inFile, {double up = 0, double ahead = 0}) {
        final way = part.matrix.rotated3(inFile);
        final given = SceneSpace.fromLand(
          right: 0,
          up: up,
          ahead: ahead,
          slope: slope,
        );
        expect(way.x, closeTo(0, 1e-6));
        expect(way.y, closeTo(given.y, 1e-6));
        expect(way.z, closeTo(given.z, 1e-6));
      }

      expectWay(Vector3(0, 1, 0), up: 1);
      expectWay(Vector3(0, 0, -1), ahead: 1);
      // The horizon is over the middle of the picture by the slope, so the sky
      // has 50, 44 and 39% of it.
      final way = SceneSpace.fromLand(right: 0, up: 0, ahead: 1, slope: slope);
      final height = -way.z / -way.y / math.tan(fov * math.pi / 360);
      expect(
        (1 - height) / 2,
        closeTo({0.0: 0.5, 5.0: 0.443, 10.0: 0.385}[degrees]!, 0.002),
      );
    }
  });

  test(
    'every piece of ground fits every other, also after half a turn',
    () async {
      await open(5);
      const half = TurnedKit.groundMetres / 2;
      // The line at an end, by its place to the side.
      Map<double, double> line(
        SceneModel model,
        double z, {
        bool turned = false,
      }) {
        final at = (model as LoadedModel).shapes.single.surface.positions;
        return {
          for (var i = 0; i < at.length; i += 3)
            if ((at[i + 2] - z).abs() < 1e-4)
              (turned ? -at[i] : at[i]): at[i + 1],
        };
      }

      final first = line(kit.grounds.first, half);
      expect(first.length, greaterThan(20));
      for (final ground in kit.grounds) {
        for (final found in [
          line(ground, half),
          line(ground, -half),
          line(ground, half, turned: true),
          line(ground, -half, turned: true),
        ]) {
          final sides = found.keys.toList()..sort();
          final expected = first.keys.toList()..sort();
          expect(sides.length, expected.length);
          for (var i = 0; i < sides.length; i++) {
            expect(sides[i], closeTo(expected[i], 1e-4));
            expect(found[sides[i]], closeTo(first[expected[i]]!, 1e-4));
          }
        }
        // And has no hole of its own.
        for (var x = -109.5; x < 110; x += 3.7) {
          for (var z = -39.9; z < 40; z += 2.3) {
            expect(ground.heightAt(x, z), isNotNull, reason: '$x, $z');
          }
        }
      }
    },
  );

  test('neighbouring grounds are never the same, and none comes in a fixed '
      'order', () {
    final seen = <String>{};
    for (var number = 1; number < 200; number++) {
      final own = TurnedPlace.groundAt(number, 4);
      expect(own.variant, isNot(TurnedPlace.groundAt(number - 1, 4).variant));
      // Three in a row, which would show a short pattern.
      seen.add(
        [
          for (var i = 0; i < 3; i++)
            TurnedPlace.groundAt(number + i, 4).toString(),
        ].join(),
      );
    }
    expect(seen.length, greaterThan(100));
  });

  test('sky, mountains and ground are there over a whole world', () async {
    for (final slope in _slopes) {
      await open(slope);
      for (var camera = 0.0; camera < end; camera += 3.3) {
        draw(camera);
        for (final part in [sky(), ...backdrops()]) {
          expect(part.visible, isTrue);
          final eye = placeOf(part);
          expect(eye.y + part.space.originDepth, closeTo(camera, 1e-3));
          for (final corner in cornersOf(part)) {
            // Or the camera would cut it off.
            expect(corner.y - camera, lessThan(1000));
          }
        }
        // One after the other from the camera to the end of the haze and on.
        final starts = [
          for (final part in grounds())
            placeOf(part).y +
                part.space.originDepth -
                TurnedKit.groundMetres / 2,
        ]..sort();
        expect(starts.first, lessThanOrEqualTo(camera + 1e-3));
        for (var i = 1; i < starts.length; i++) {
          expect(
            starts[i] - starts[i - 1],
            closeTo(TurnedKit.groundMetres, 1e-3),
          );
        }
        expect(
          starts.last + TurnedKit.groundMetres,
          greaterThan(camera + place.style.hazeEnd + 70),
        );
        // It follows the flight.
        for (final part in grounds()) {
          expect(placeOf(part).z, closeTo(place.style.metresAbove, 1e-5));
        }
      }
    }
  });

  test('the sky fills the picture on every screen, also in a crash', () async {
    for (final slope in _slopes) {
      await open(slope);
      draw(500);
      final corners = cornersOf(sky());
      for (final aspect in _aspects) {
        for (final tilt in [-0.035, 0.035]) {
          final camera = WellCamera(sky().space)
            ..viewport.size = Vector2(1000 * aspect, 1000)
            ..tiltX = tilt
            ..tiltZ = tilt
            ..placeAt(depth: 500, fieldOfView: fov);
          for (final x in [0.0, 1000 * aspect]) {
            for (final y in [0.0, 1000.0]) {
              final to = camera.slopeAt(x, y);
              final away = corners.first.y - 500;
              expect(
                (to.x * away).abs(),
                lessThan(corners.map((c) => c.x).reduce(math.max)),
              );
              expect(
                (to.z * away).abs(),
                lessThan(corners.map((c) => c.z).reduce(math.max)),
              );
            }
          }
        }
      }
    }
  });

  for (final slope in _slopes) {
    test('at a slope of $slope nothing jumps or appears in view', () async {
      await open(slope);

      /// Where a part stands, whatever the origin of the scene is.
      List<double>? placeNow(PlacedPart part) => !part.visible
          ? null
          : [
              ...part.matrix.storage.take(13),
              part.space.originDepth - part.matrix.entry(1, 3),
              part.matrix.entry(2, 3),
            ];

      /// Whether any screen shows a part.
      bool isSeen(PlacedPart part, double camera) {
        final wide = _aspects.reduce(math.max);
        final up = math.tan(fov * math.pi / 360) + 0.05;
        // Its corners, as from the camera.
        final all = cornersOf(part);
        bool outside(double Function(Vector3 p, double down) over) =>
            all.every((p) => over(p, p.y - camera) > 0);
        return !(all.every((p) => p.y <= camera) ||
            outside((p, down) => p.x - up * wide * down - 0.05) ||
            outside((p, down) => -p.x - up * wide * down - 0.05) ||
            outside((p, down) => p.z - up * down - 0.05) ||
            outside((p, down) => -p.z - up * down - 0.05));
      }

      const step = 0.4;
      var changes = 0;
      draw(0);
      var before = [for (final kind in pieces()) kind.map(placeNow).toList()];
      for (var camera = step; camera < end; camera += step) {
        // What is about to go, before it does.
        final all = pieces();
        final next = <(PlacedPart, List<double>?, bool)>[];
        for (final (kind, parts) in all.indexed) {
          for (final (i, part) in parts.indexed) {
            next.add((
              part,
              before[kind][i],
              part.visible &&
                  placeOf(part).y + part.space.originDepth < camera + 5 &&
                  isSeen(part, camera - step),
            ));
          }
        }
        draw(camera);
        for (final (part, was, wasSeen) in next) {
          final now = placeNow(part);
          final isSame =
              (was == null) == (now == null) &&
              (was == null ||
                  [
                    for (final i in [0, 1, 2, 4, 5, 6, 8, 9, 10, 12, 13, 14])
                      (was[i] - now![i]).abs(),
                  ].every((change) => change < 1e-3));
          if (isSame) continue;
          changes++;
          expect(wasSeen, isFalse, reason: 'it goes in view at $camera');
          if (now == null) continue;
          // All haze there, so nobody sees it come.
          expect(
            cornersOf(part).map((p) => p.y).reduce(math.min) - camera,
            greaterThan(place.style.hazeEnd - 8),
            reason: 'it comes in view at $camera',
          );
        }
        before = [for (final kind in all) kind.map(placeNow).toList()];
      }
      expect(changes, greaterThan(100));
    });

    test('at a slope of $slope the middle of the flight is free', () async {
      await open(slope);
      var least = double.infinity;
      var count = 0;
      for (var camera = 0.0; camera < 3 * worldEnd; camera += 60) {
        draw(camera);
        for (final part in [
          ...grounds(),
          ...pieces().expand((parts) => parts).where((part) => part.visible),
        ]) {
          least = math.min(least, nearest(part));
          count++;
        }
      }
      expect(count, greaterThan(1000));
      expect(least, greaterThan(TurnedPlace.freeMetres - 0.01));
      // What holds a pane may be nearer, but never in front of its glass.
      draw(
        100,
        at(100)
          ..panes.addAll([
            for (var i = 0; i < 3; i++) FakePane(id: i, depth: 105 + 6.0 * i),
          ]),
      );
      for (final gate in gates()) {
        expect(gate.first.visible, isTrue);
        expect(nearest(gate.first), greaterThan(2.85));
      }
    });
  }

  test('each pane, door and set of rods has one holder, which comes into view '
      'softly', () async {
    await open(5);
    List<PlacedPart> shown() =>
        gates().expand((parts) => parts).where((part) => part.visible).toList();
    final state = at(200)
      ..panes.addAll([
        FakePane(id: 1, depth: 210),
        FakePane(id: 2, depth: 216, type: PaneType.linked, link: 2),
        FakePane(id: 3, depth: 217, type: PaneType.linked, link: 2),
        FakePane(id: 4, depth: 200 + WellScene.fogEnd - 1),
        // Not in view, before and behind.
        FakePane(id: 5, depth: 200 + WellScene.fogEnd + 1),
        FakePane(id: 6, depth: 199),
      ])
      ..doors.add(FakeDoor(id: 8, depth: 230));
    draw(200, state);
    final depths = [for (final part in shown()) placeOf(part).y]..sort();
    expect(depths, [210, 216, 230, 200 + WellScene.fogEnd - 1]);
    for (final part in shown()) {
      final far = placeOf(part).y > 260;
      expect(part.fade, far ? lessThan(0.1) : 1);
    }
    draw(200);
    expect(shown(), isEmpty);
  });

  test(
    'linked panes get no new holder when the first of them is gone',
    () async {
      await open(5);
      // The link is the number of the first one, as in the rules, which drop a
      // pane as soon as the camera reaches it.
      final panes = [
        for (var i = 0; i < 4; i++)
          FakePane(
            id: 4 + i,
            depth: 210 + 3.0 * i,
            type: PaneType.linked,
            link: 4,
          ),
      ];
      for (var camera = 200.0; camera < 222; camera += 0.5) {
        draw(
          camera,
          at(camera)..panes.addAll(panes.where((pane) => pane.depth > camera)),
        );
        final shown = [
          for (final gate in gates())
            for (final part in gate)
              if (part.visible) placeOf(part).y,
        ];
        expect(shown, camera < 210 ? [210] : isEmpty, reason: 'at $camera m');
      }
    },
  );

  test('one pane after the other has the next kind of holder', () async {
    await open(5);
    // Gems and power-ups take numbers too, and the panes of a room come at
    // once.
    final panes = [
      for (final (i, id) in const [3, 6, 9, 13, 15, 18, 20, 24, 27].indexed)
        FakePane(id: id, depth: 210 + 7.0 * i),
      FakePane(id: 30, depth: 273, type: PaneType.linked, link: 30),
      FakePane(id: 31, depth: 276, type: PaneType.linked, link: 30),
      FakePane(id: 33, depth: 280),
    ];
    Map<double, int> fly() {
      final kinds = <double, int>{};
      for (var camera = 200.0; camera < 285; camera += 0.5) {
        draw(
          camera,
          at(camera)..panes.addAll(panes.where((pane) => pane.depth > camera)),
        );
        for (final (kind, gate) in gates().indexed) {
          for (final part in gate) {
            if (!part.visible) continue;
            final depth = placeOf(part).y;
            expect(kinds[depth] ??= kind, kind, reason: 'it changes');
          }
        }
      }
      return kinds;
    }

    final first = fly();
    final inOrder = first.keys.toList()..sort();
    expect(
      [for (final depth in inOrder) first[depth]],
      [0, 1, 2, 0, 1, 2, 0, 1, 2, 0, 1],
    );
    // The next run begins anew.
    place.restart();
    expect(fly(), first);
  });

  test(
    'the origin of the scene moves every 1,000 m and nothing else does',
    () async {
      await open(5);
      final state = at(1000)..panes.add(FakePane(id: 1, depth: 1012));
      List<PlacedPart> all() => [
        ...renderer.slots,
        for (final group in renderer.groups) ...group.parts.cast<PlacedPart>(),
      ].where((part) => part.visible).toList();
      Map<PlacedPart, Vector3> fromCamera(double camera) => {
        for (final part in all())
          part:
              part.matrix.getTranslation() -
              Vector3(0, part.space.yFromDepth(camera), 0),
      };
      draw(999.999, state);
      final before = fromCamera(999.999);
      final origin = renderer.slots.first.space.originDepth;
      draw(1000.001, state);
      expect(renderer.slots.first.space.originDepth, origin + 1000);
      final after = fromCamera(1000.001);
      var same = 0;
      for (final MapEntry(key: part, value: was) in before.entries) {
        // Behind the camera a piece may take its next place in this very step.
        if (was.y > 5) continue;
        expect((after[part]! - was).length, lessThan(0.005));
        same++;
      }
      expect(same, greaterThan(40));
    },
  );

  test(
    'a ninth holder of one kind is reported, and the others are drawn',
    () async {
      await open(5);
      // Every third pane has the same kind.
      final state = at(200)
        ..panes.addAll([
          for (var i = 0; i < 25; i++) FakePane(id: i, depth: 202 + 1.5 * i),
        ]);
      draw(200, at(200)..panes.addAll(state.panes.take(24)));
      expect(tooMany, isEmpty);
      draw(200, state);
      expect(tooMany, ['8 holders of one kind']);
      for (final gate in gates()) {
        expect(gate.where((part) => part.visible), hasLength(8));
      }
    },
  );

  group('in the scene', () {
    late DryRenderer renderer;
    late WellScene scene;

    setUp(() async {
      renderer = DryRenderer();
      scene = WellScene(
        renderer,
        await WellModels.load(renderer),
        balance,
        kits: KitLibrary(BorrowedKits.allTurned()),
      );
      await scene.prepare(FakeState(), limit: KitLibrary.loadLimit);
    });

    /// The kind of holder of each depth that has one now.
    Map<double, int> holders() => {
      for (final (kind, group)
          in renderer.groups.sublist(renderer.groups.length - 3).indexed)
        for (final part in group.parts.cast<PlacedPart>())
          if (part.visible) placeOf(part).y: kind,
    };

    FakeState withPanes(int firstId, int count, {double apart = 6}) => at(100)
      ..panes.addAll([
        for (var i = 0; i < count; i++)
          FakePane(id: firstId + i, depth: 105 + apart * i),
      ]);

    test('a restart begins the holders of the land anew', () {
      // One pane more than kinds, so that the next one would have another.
      scene.draw(withPanes(1, 1), 1);
      expect(holders(), {105: 0});
      scene.draw(withPanes(50, 1), 1);
      expect(holders(), {105: 1});
      scene
        ..restart()
        ..draw(withPanes(50, 1), 1);
      expect(holders(), {105: 0});
    });

    test(
      'too many holders of one kind are an error of the app, once a run',
      () {
        final errors = <FlutterErrorDetails>[];
        final report = FlutterError.onError;
        FlutterError.onError = errors.add;
        addTearDown(() => FlutterError.onError = report);
        for (var run = 1; run <= 2; run++) {
          scene.restart();
          for (var i = 0; i < 3; i++) {
            scene.draw(withPanes(1, 25, apart: 1.5), 1);
          }
          expect(errors, hasLength(run));
        }
        FlutterError.onError = report;
        expect(
          errors.first.exceptionAsString(),
          contains('More than 8 holders of one kind are in view'),
        );
      },
    );
  });

  group('what falls apart', () {
    Future<(DryRenderer, WellScene)> game(double? slope) async {
      final renderer = DryRenderer();
      final models = await WellModels.load(renderer);
      final kits = KitLibrary(
        slope == null
            ? AssetKits(const {})
            : BorrowedKits.allTurned(slope: slope),
      );
      final scene = WellScene(renderer, models, balance, kits: kits);
      final state = FakeState();
      await scene.prepare(state, limit: KitLibrary.loadLimit);
      return (renderer, scene..draw(state, 1));
    }

    /// Where the pieces are after a pane and a gem broke, by their number.
    List<Vector3> fly(
      (DryRenderer, WellScene) game,
      int steps, {
      bool crash = false,
    }) {
      final (renderer, scene) = game;
      final pane = FakePane(id: 3, depth: 60);
      final state = FakeState()..panes.add(pane);
      scene
        ..restart()
        ..afterStep(state, [
          PaneBroken(
            paneId: 3,
            type: PaneType.flat,
            cause: crash ? BreakCause.crash : BreakCause.ball,
            releasedShards: const [0, 1, 2, 3, 4, 5],
            x: 0.4,
            depth: 60,
            z: -0.3,
          ),
          const GemBroken(
            gemId: 5,
            kind: GemKind.amber,
            ballsGained: 1,
            ballsLeft: 30,
            streak: 1,
            x: 1,
            depth: 58,
            z: 0.5,
          ),
        ]);
      for (var i = 0; i < steps; i++) {
        scene.afterStep(state, const []);
      }
      scene.draw(state, 1);
      expect(scene.liveShards, 14);
      return [
        for (final slot in renderer.slots)
          if (slot.visible &&
              slot.look.finish != SceneFinish.scenery &&
              slot.look.finish != SceneFinish.sky &&
              slot.look.finish != SceneFinish.wall &&
              // By day every gem has a rim.
              !slot.look.rimOnly)
            placeOf(slot),
      ];
    }

    /// Where the pieces of a set of rods and of a door are, some time after
    /// they broke.
    List<Vector3> flyMetal(
      (DryRenderer, WellScene) game,
      int steps, {
      required bool crash,
    }) {
      final (renderer, scene) = game;
      final state = FakeState()
        ..doors.add(FakeDoor(id: 4, depth: 50))
        ..rods.add(FakeRods(id: 5, depth: 60, turn: 0.4));
      final cause = crash ? BreakCause.crash : BreakCause.ball;
      scene
        ..restart()
        ..afterStep(state, [
          // Only a crash makes a door fall apart.
          if (crash)
            PaneBroken.door(paneId: 4, cause: cause, x: 0, depth: 50, z: 0),
          PaneBroken.rods(paneId: 5, cause: cause, x: 0, depth: 60, z: 0),
        ]);
      // They are gone from the state, so only the pieces are left.
      state.doors.clear();
      state.rods.clear();
      for (var i = 0; i < steps; i++) {
        scene.afterStep(state, const []);
      }
      scene.draw(state, 1);
      return [
        for (final look in [ObstacleLooks.door, ObstacleLooks.rods])
          for (final slot in renderer.slots)
            if (slot.visible && slot.look == look) placeOf(slot),
      ];
    }

    test('rods and doors fall to the ground of the land too', () async {
      final gravity = balance.physics.ballGravity;
      for (final degrees in _slopes) {
        final before = await game(null);
        final slope = degrees * math.pi / 180;
        final after = await game(degrees);
        for (final crash in [false, true]) {
          for (final steps in [0, 20, 60]) {
            final age = steps / stepsPerSecond;
            final way = gravity * age * age / 2;
            final old = flyMetal(before, steps, crash: crash);
            final now = flyMetal(after, steps, crash: crash);
            expect(old, hasLength(balance.rodCount + (crash ? 2 : 0)));
            expect(now, hasLength(old.length));
            for (var i = 0; i < now.length; i++) {
              final moved = now[i] - old[i];
              expect(moved.x, closeTo(0, 1e-4));
              expect(moved.y, closeTo(way * (math.sin(slope) - 1), 1e-3));
              expect(moved.z, closeTo(way * math.cos(slope), 1e-3));
            }
          }
        }
      }
    });

    test(
      'falls to the ground of the land, by the same way as before',
      () async {
        final gravity = balance.physics.ballGravity;
        for (final degrees in _slopes) {
          // Both new, because the places of pieces are taken in turn.
          final before = await game(null);
          final slope = degrees * math.pi / 180;
          final after = await game(degrees);
          for (final crash in [false, true]) {
            for (final steps in [0, 20, 60]) {
              final age = steps / stepsPerSecond;
              final way = gravity * age * age / 2;
              final old = fly(before, steps, crash: crash);
              final now = fly(after, steps, crash: crash);
              expect(now.length, old.length);
              expect(now.length, greaterThanOrEqualTo(14));
              for (var i = 0; i < now.length; i++) {
                final moved = now[i] - old[i];
                // The pane itself does not fall.
                if (steps > 0 && moved.length < 1e-6) continue;
                expect(moved.x, closeTo(0, 1e-4));
                expect(moved.y, closeTo(way * (math.sin(slope) - 1), 1e-3));
                expect(moved.z, closeTo(way * math.cos(slope), 1e-3));
              }
            }
          }
        }
      },
    );
  });
}

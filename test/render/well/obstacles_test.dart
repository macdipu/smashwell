// The obstacles of worlds 3 to 6 with the real rules and models, and no GPU:
// what is drawn must be where the state has it, at every moment.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flame_3d/core.dart' show Vector3;
import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/obstacle_looks.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../app/oklch.dart';
import 'fake_sim.dart';
import 'obstacle_room.dart';
import 'watched_renderer.dart';

/// Without a GPU, the fog has nowhere to go.
class _Renderer extends WatchedRenderer {
  @override
  void setFog({
    required Color color,
    required double start,
    required double end,
  }) {}
}

/// Every corner of a part in the scene, with depth instead of height.
List<Vector3> _cornersOf(PlacedPart part) {
  final positions = part.shape.surface.positions;
  return [
    for (var i = 0; i < positions.length; i += 3)
      () {
        final at = part.matrix.transformed3(
          Vector3(positions[i], positions[i + 1], positions[i + 2]),
        );
        return Vector3(at.x, -at.y, at.z);
      }(),
  ];
}

/// Distance on the level from the axis to the line from a to b.
double _toLine(double ax, double az, double bx, double bz) {
  final (ex, ez) = (bx - ax, bz - az);
  final square = ex * ex + ez * ez;
  final t = square == 0 ? 0.0 : (-(ax * ex + az * ez) / square).clamp(0.0, 1.0);
  final (x, z) = (ax + ex * t, az + ez * t);
  return math.sqrt(x * x + z * z);
}

/// How near a part comes to the axis on the level. 0 if it covers it.
double _nearestToAxis(PlacedPart part) {
  final corners = _cornersOf(part);
  final indices = part.shape.surface.indices;
  var nearest = double.infinity;
  for (var i = 0; i < indices.length; i += 3) {
    final t = [for (var c = 0; c < 3; c++) corners[indices[i + c]]];
    var positive = 0;
    var negative = 0;
    for (var c = 0; c < 3; c++) {
      final (a, b) = (t[c], t[(c + 1) % 3]);
      nearest = math.min(nearest, _toLine(a.x, a.z, b.x, b.z));
      final side = a.x * b.z - a.z * b.x;
      if (side > 1e-9) positive++;
      if (side < -1e-9) negative++;
    }
    if (positive == 3 || negative == 3) return 0;
  }
  return nearest;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  final rooms = ObstacleRooms(balance);
  final shaft = balance.physics.shaftRadius;

  late _Renderer renderer;
  late WellModels models;
  late WellScene scene;

  setUp(() async {
    renderer = _Renderer();
    models = await WellModels.load(renderer);
    scene = WellScene(renderer, models, balance);
  });

  List<GameEvent> step(GameSim sim) {
    final events = sim.step();
    scene.afterStep(sim.state, events);
    return events;
  }

  void playUntil(GameSim sim, bool Function() done) {
    for (var i = 0; !done(); i++) {
      if (i > 3000) fail('it never happened');
      step(sim);
    }
  }

  List<SlotPart> lines() => [
    for (final slot in renderer.slots)
      if (slot.visible && slot.name == 'ring') slot,
  ];
  List<SlotPart> halves() => renderer.showing(models.obstacles.door);
  List<SlotPart> button() => renderer.showing(models.obstacles.button);
  List<SlotPart> rods() => renderer.showing(models.obstacles.rods);

  GameSim only({
    List<PanePlacement> panes = const [],
    List<DoorPlacement> doors = const [],
    List<RodsPlacement> rods = const [],
  }) => rooms.start(
    RoomPlan(
      world: 6,
      depth: 120,
      speed: 5.8,
      panes: panes,
      doors: doors,
      rods: rods,
    ),
  );

  group('rotating panes', () {
    /// The middle of the opening, from the corners of the pane.
    Vector3 openingOf(PlacedPart pane, double x, double z) {
      final reach = balance.rotatingDistance * shaft;
      final size = balance.rotatingSize * shaft;
      // Only the corners around the opening are this near to its middle.
      final around = [
        for (final corner in _cornersOf(pane))
          if (_length(corner.x - x, corner.z - z) < size + 0.06) corner,
      ];
      expect(around, isNotEmpty);
      expect(reach + size, lessThan(shaft));
      return around.fold(Vector3.zero(), (sum, c) => sum + c) /
          around.length.toDouble();
    }

    test('turn smoothly with the state, and the ring with them', () {
      final sim = only(panes: [rooms.rotating(40, direction: 0.7)]);
      final middle = balance.rotatingDistance * shaft;
      // More than a whole turn, so past the jump of the angle back to 0.
      for (var i = 0; i < 170; i++) {
        step(sim);
        final state = sim.state.panes.single;
        for (final alpha in [0.0, 0.4, 1.0]) {
          scene.draw(sim.state, alpha);
          final pane = renderer.showing(models.pane(PaneType.rotating)).single;
          final place = placeOf(pane);
          expect(place.x, closeTo(state.x, 1e-5));
          expect(place.y, closeTo(40, 1e-5));
          expect(place.z, closeTo(state.z, 1e-5));
          // Turns counted from the start of the run, evenly.
          final angle = 0.7 + (sim.state.step - 1 + alpha) / 150 * 2 * math.pi;
          // The opening is on +x in the file. At the rim, one step is 0.13 m.
          final rim = pane.matrix.transformed3(Vector3(shaft, 0, 0));
          expect(rim.x, closeTo(state.x + shaft * math.cos(angle), 1e-3));
          expect(rim.z, closeTo(state.z + shaft * math.sin(angle), 1e-3));
          final x = state.x + middle * math.cos(angle);
          final z = state.z + middle * math.sin(angle);
          final opening = openingOf(pane, x, z);
          expect(_length(opening.x - x, opening.z - z), lessThan(0.02));
          final ring = placeOf(lines().single);
          expect(_length(ring.x - x, ring.z - z), lessThan(1e-4));
          expect(ring.y, inInclusiveRange(39.9, 39.97));
        }
      }
    });

    test('the ring lies just inside the edge of the glass', () {
      final sim = only(panes: [rooms.rotating(40)]);
      scene.draw(sim.state, 1);
      final ring = lines().single;
      final place = placeOf(ring);
      final reaches = [
        for (final c in _cornersOf(ring)) _length(c.x - place.x, c.z - place.z),
      ];
      final style = _style()['openWorlds'] as Map<String, dynamic>;
      final width = (style['glow'] as Map<String, dynamic>)['gapRingWidth'];
      final edge = balance.rotatingSize * shaft;
      expect(reaches.reduce(math.min), closeTo(edge, 1e-5));
      expect(reaches.reduce(math.max), closeTo(edge + (width as num), 1e-5));
      expect(ring.look, ObstacleLooks.openingRing(_look(6)));
    });

    test('remains and flying shards start where the glass was', () {
      final sim = only(panes: [rooms.rotating(14, direction: 1)]);
      while (sim.state.step < 20) {
        step(sim);
      }
      throwAt(sim, -1.2, 14, -0.6);
      playUntil(sim, () => !sim.state.panes.first.isWhole);
      final pane = sim.state.panes.single;
      expect(_length(pane.x, pane.z), greaterThan(0.4));
      scene.draw(sim.state, 1);
      expect(lines(), isEmpty, reason: 'a ring without glass around it');
      expect(renderer.showing(models.pane(PaneType.rotating)), isEmpty);
      final flying = renderer.showing(
        models.brokenPane(PaneType.rotating, pane.pattern),
      );
      final shards = _outlines('rotating', pane.pattern);
      expect(flying, isNotEmpty);
      expect(renderer.inPlace, isNotEmpty);
      expect(flying.length + renderer.inPlace.length, shards.length);
      _expectShards([...flying, ...renderer.inPlace], shards, pane, 14);

      // What is left has stopped.
      final before = renderer.inPlace.map((p) => p.matrix.clone()).toList();
      for (var i = 0; i < 10; i++) {
        step(sim);
      }
      scene.draw(sim.state, 0.3);
      expect(renderer.inPlace.map((p) => p.matrix), before);
    });
  });

  group('thick glass', () {
    test('is where the rules have it, whole, cracked and broken', () {
      final sim = only(panes: [ObstacleRooms.thick(14)]);
      final half = ShardLayout.parse(_shardFile('thick', 1)).thickness / 2;

      void expectThick(Iterable<PlacedPart> parts) {
        final depths = [
          for (final part in parts)
            for (final corner in _cornersOf(part)) corner.y,
        ];
        expect(depths.reduce(math.min), closeTo(14 - half, 1e-4));
        // The files leave out faces that are never seen, but not of shards.
        expect(depths.reduce(math.max), lessThan(14 + half + 1e-4));
      }

      scene.draw(sim.state, 1);
      expectThick(renderer.showing(models.pane(PaneType.thick)));
      // A second line inside the rim: two lines for two hits.
      final line = lines().single;
      expect(line.look, ObstacleLooks.thickLine);
      expect(placeOf(line).x, 0);
      expect(placeOf(line).y, lessThan(14 - half));

      throwAt(sim, 0.4, 14, 0.4);
      playUntil(sim, () => sim.state.panes.single.hitsLeft == 1);
      scene.draw(sim.state, 1);
      expect(lines(), isEmpty, reason: 'one more hit breaks it');
      final pane = sim.state.panes.single;
      final shards = _outlines('thick', pane.pattern);
      expect(renderer.inPlace, hasLength(shards.length));
      expectThick(renderer.inPlace);
      _expectShards(renderer.inPlace, shards, pane, 14);
      expect(
        [
          for (final part in renderer.inPlace)
            for (final corner in _cornersOf(part)) corner.y,
        ].reduce(math.max),
        closeTo(14 + half, 1e-4),
      );

      throwAt(sim, 0.4, 14, 0.4);
      playUntil(sim, () => !pane.isWhole);
      scene.draw(sim.state, 1);
      final flying = renderer.showing(
        models.brokenPane(PaneType.thick, pane.pattern),
      );
      expect(flying, isNotEmpty);
      expectThick([...flying, ...renderer.inPlace]);
      _expectShards([...flying, ...renderer.inPlace], shards, pane, 14);
    });
  });

  group('doors', () {
    test('close the shaft until the button is hit, then slide apart', () {
      final sim = only(doors: [ObstacleRooms.door(24)]);
      for (var i = 0; i < 30; i++) {
        step(sim);
      }
      scene.draw(sim.state, 0.5);
      expect(halves().map(placeOf), [Vector3(0, 24, 0), Vector3(0, 24, 0)]);
      expect(halves().map((h) => h.name), ['half_left', 'half_right']);
      expect(halves().map((h) => h.fade), [1, 1]);
      expect(button().map((b) => b.name), ['glass', 'sign']);
      for (final part in button()) {
        expect((placeOf(part) - Vector3(1, 16, 1.5)).length, lessThan(1e-5));
      }

      throwAt(sim, 1, 16, 1.5);
      playUntil(sim, () => sim.state.doors.single.isButtonBroken);
      final hit = sim.state.step;
      scene.draw(sim.state, 1);
      expect(button(), isEmpty);
      expect(scene.liveGlints, greaterThan(0));

      var last = 0.0;
      while (sim.state.doors.isNotEmpty) {
        step(sim);
        for (final alpha in [0.0, 0.5, 1.0]) {
          scene.draw(sim.state, alpha);
          if (halves().isEmpty) continue;
          final wanted =
              (sim.state.step - hit - 1 + alpha) *
              balance.physics.cameraRadius /
              60;
          final [left, right] = halves();
          expect(placeOf(right).x, closeTo(wanted, 1e-4));
          expect(placeOf(left).x, closeTo(-wanted, 1e-4));
          // Solid at least until the camera fits, then ever fainter.
          if (wanted <= balance.physics.cameraRadius) expect(left.fade, 1);
          last = wanted;
        }
      }
      expect(last, greaterThan(balance.physics.cameraRadius));
    });

    test('fade on their way out and are gone with their last part', () {
      final door = _Door(depth: 20)..isButtonBroken = true;
      final state = FakeState()..doors.add(door);
      var last = 1.0;
      for (var share = 0.0; share < 1; share += 0.05) {
        door.slide = door.previousSlide = share * shaft;
        scene.draw(state, 1);
        final fade = halves().first.fade;
        expect(halves().last.fade, fade);
        expect(fade, lessThanOrEqualTo(last));
        last = fade;
      }
      expect(last, lessThan(0.1));
      door.slide = door.previousSlide = shaft;
      scene.draw(state, 1);
      expect(halves(), isEmpty);
    });

    test('fly apart ahead of a camera that bursts through', () {
      final sim = only(doors: [ObstacleRooms.door(12)]);
      playUntil(sim, () => sim.state.doors.single.slide > 0);
      // Pictures of this step are drawn up to a step late. Each half is there
      // once, at its place before the crash, or too near to be seen.
      for (final alpha in [0.0, 0.5, 1.0]) {
        scene.draw(sim.state, alpha);
        expect(halves(), isEmpty);
      }
      var seen = 0;
      for (var i = 1; i < 100; i++) {
        step(sim);
        scene.draw(sim.state, 1);
        for (final half in halves()) {
          seen++;
          final side = half.name == 'half_left' ? -1 : 1;
          for (final corner in _cornersOf(half)) {
            expect(corner.y, greaterThan(renderer.cameraDepth));
            expect(side * corner.x, greaterThan(-0.15));
          }
        }
        // After a third of a second the camera sees through between them.
        if (i == 20) {
          expect(halves(), hasLength(2));
          for (final half in halves()) {
            expect(
              _nearestToAxis(half),
              greaterThan(balance.physics.cameraRadius),
            );
          }
        }
      }
      expect(seen, greaterThan(60));
      expect(halves(), isEmpty);
    });
  });

  group('rods', () {
    /// Every corner of each rod lies around the line that the rules have.
    void expectRodsAt(RodsState state, double swing) {
      expect(rods(), hasLength(balance.rodCount));
      for (final (i, rod) in rods().indexed) {
        final direction = state.turn + i * 2 * math.pi / balance.rodCount;
        final hinge = Vector3(
          shaft * math.cos(direction),
          state.depth,
          shaft * math.sin(direction),
        );
        final along = Vector3(
          -math.cos(direction + swing),
          0,
          -math.sin(direction + swing),
        );
        var least = double.infinity;
        var most = 0.0;
        for (final corner in _cornersOf(rod)) {
          final arm = corner - hinge;
          final part = arm.dot(along);
          least = math.min(least, part);
          most = math.max(most, part);
          final beside = arm - along * part;
          expect(beside.length, lessThan(balance.rodRadius + 1e-4));
        }
        expect(least, closeTo(-balance.rodRadius, 1e-3));
        expect(most, closeTo(balance.rodLength + balance.rodRadius, 1e-3));
      }
    }

    test('hang still, swing aside and back, and stop with the state', () {
      final sim = only(rods: const [RodsPlacement(depth: 30, turn: 0.4)]);
      while (sim.state.step < 60) {
        step(sim);
      }
      scene.draw(sim.state, 0.5);
      expectRodsAt(sim.state.rods.single, 0);
      throwAt(sim, 1.6, 30, 0.68);
      playUntil(sim, () => sim.state.rods.single.hitsLeft == 1);
      final state = sim.state.rods.single;
      final hit = sim.state.step;
      final most = balance.rodSwingDegrees * math.pi / 180;
      var widest = 0.0;
      for (var i = 1; i <= 155; i++) {
        step(sim);
        for (final alpha in [0.0, 0.5, 1.0]) {
          scene.draw(sim.state, alpha);
          double at(int step) => step - hit >= 150
              ? 0
              : most * math.sin((step - hit) / 150 * math.pi);
          final now = at(sim.state.step);
          final before = at(sim.state.step - 1);
          final swing = before + (now - before) * alpha;
          expectRodsAt(state, swing);
          widest = math.max(widest, swing);
        }
      }
      expect(widest, closeTo(most, 1e-3));
      expect(state.swing, 0);
    });

    test('drop from their hinges when a ball breaks them', () {
      final sim = only(rods: const [RodsPlacement(depth: 14, turn: 0.4)]);
      while (sim.state.step < 20) {
        step(sim);
      }
      throwAt(sim, 1.6, 14, 0.68);
      while (sim.state.step < 28) {
        step(sim);
      }
      throwAt(sim, 1.6, 14, 0.68);
      playUntil(sim, () => sim.state.rods.single.isBroken);
      final state = sim.state.rods.single;
      scene.draw(sim.state, 1);
      expect(state.swing, greaterThan(0));
      expectRodsAt(state, state.swing);
      final hinges = [for (final rod in rods()) placeOf(rod)];
      for (var i = 0; i < 20; i++) {
        step(sim);
      }
      scene.draw(sim.state, 1);
      expect(rods(), hasLength(3));
      for (final (i, rod) in rods().indexed) {
        final place = placeOf(rod);
        expect(_length(place.x - hinges[i].x, place.z - hinges[i].z), 0);
        expect(place.y, greaterThan(hinges[i].y + 0.1));
        // The free end is lower than the hinge.
        final free = _cornersOf(rod)
            .reduce((a, b) => _length(a.x, a.z) < _length(b.x, b.z) ? a : b);
        expect(free.y, greaterThan(place.y + 0.5));
        expect(rod.fade, lessThan(1));
      }
      for (var i = 0; i < 71; i++) {
        step(sim);
      }
      scene.draw(sim.state, 1);
      expect(rods(), isEmpty);
    });
  });

  /// Plays careless throws at everything in the test room, and calls
  /// [onPicture] for each picture, 90 a second.
  void playTestRoom(
    int seed,
    void Function(GameSim sim, List<GameEvent> events) onPicture,
  ) {
    scene.restart();
    final sim = rooms.start(rooms.testRoom(), seed: seed);
    final random = SeededRandom(seed);
    var happened = <GameEvent>[];
    var time = 0.0;
    var next = 20 + random.nextInt(60);
    while (sim.state.phase == RunPhase.playing && sim.state.cameraDepth < 112) {
      time += 60 / 90;
      while (time >= 1) {
        time--;
        if (sim.state.step == next) {
          next += 15 + random.nextInt(60);
          final state = sim.state;
          final targets = [
            for (final pane in state.panes) (0.0, pane.depth, 0.0),
            for (final door in state.doors)
              // Every third player does not know what a button is for.
              if (!door.isButtonBroken && seed % 3 != 0)
                (door.buttonX, door.buttonDepth, door.buttonZ),
            for (final item in state.rods) (1.0, item.depth, 0.5),
          ]..sort((a, b) => a.$2.compareTo(b.$2));
          final ahead = targets.where((t) => t.$2 > state.cameraDepth + 2);
          if (ahead.isNotEmpty) {
            final (x, depth, z) = ahead.first;
            throwAt(
              sim,
              x + random.nextDouble() - 0.5,
              depth,
              z + random.nextDouble() - 0.5,
            );
          }
        }
        happened = [...happened, ...step(sim)];
      }
      scene.draw(sim.state, time);
      onPicture(sim, happened);
      happened = [];
    }
  }

  test('the camera crashes into just what the last picture had in its way', () {
    final camera = balance.physics.cameraRadius;
    final crashed = <ObstacleType, int>{};
    final passed = <ObstacleType, int>{};
    for (var seed = 1; seed <= 12; seed++) {
      final lastSeen = <int, (ObstacleType, double, double)>{};
      playTestRoom(seed, (sim, events) {
        final broken = {
          for (final event in events)
            if (event is PaneBroken && event.cause == BreakCause.crash)
              event.paneId,
        };
        for (final id in [...lastSeen.keys]) {
          final (type, depth, nearest) = lastSeen[id]!;
          if (depth > sim.state.cameraDepth) continue;
          lastSeen.remove(id);
          // A picture is up to a step and a half old, and what turns or slides
          // has moved on a little. Models are not round to the millimetre.
          if ((nearest - camera).abs() < 0.05) continue;
          expect(
            broken.contains(id),
            nearest < camera,
            reason: 'seed $seed: $type $id was open up to $nearest m',
          );
          final count = nearest < camera ? crashed : passed;
          count[type] = (count[type] ?? 0) + 1;
        }
        double nearestOf(Iterable<PlacedPart> parts) =>
            parts.map(_nearestToAxis).fold(double.infinity, math.min);
        bool near(double depth) =>
            depth > sim.state.cameraDepth && depth - renderer.cameraDepth < 0.4;
        for (final pane in sim.state.panes.take(1)) {
          if (!near(pane.depth)) continue;
          lastSeen[pane.id] = (
            pane.type.obstacle,
            pane.depth,
            nearestOf([
              for (final part in [
                ...renderer.showing(models.pane(pane.type)),
                ...renderer.inPlace,
              ])
                if ((placeOf(part).y - pane.depth).abs() < 0.05) part,
            ]),
          );
        }
        for (final door in sim.state.doors.take(1)) {
          if (!near(door.depth)) continue;
          lastSeen[door.id] = (
            ObstacleType.door,
            door.depth,
            nearestOf([
              for (final half in halves())
                if ((placeOf(half).y - door.depth).abs() < 0.01) half,
            ]),
          );
        }
        for (final item in sim.state.rods.take(1)) {
          if (!near(item.depth)) continue;
          lastSeen[item.id] = (
            ObstacleType.rods,
            item.depth,
            nearestOf([
              if (!item.isBroken)
                for (final rod in rods())
                  if ((placeOf(rod).y - item.depth).abs() < 0.01) rod,
            ]),
          );
        }
      });
    }
    // Each of them happened both ways.
    for (final type in [
      ObstacleType.rotatingPane,
      ObstacleType.thickPane,
      ObstacleType.door,
      ObstacleType.rods,
    ]) {
      expect(crashed[type] ?? 0, greaterThan(0), reason: '$type $crashed');
      expect(passed[type] ?? 0, greaterThan(0), reason: '$type $passed');
    }
  });

  test('a picture drawn again without a step is the same', () {
    // This is what a pause is: no steps and the same share of the next one.
    List<Object> picture() => [
      for (final part in [...renderer.slots, ...renderer.batched])
        if (part.visible) ...[part.matrix.clone(), part.fade],
    ];
    var pictures = 0;
    playTestRoom(3, (sim, _) {
      if (pictures++ % 20 != 0) return;
      scene.draw(sim.state, 0.6);
      final first = picture();
      scene.draw(sim.state, 0.6);
      expect(picture(), first);
    });
    expect(pictures, greaterThan(300));
  });

  test('a restart leaves nothing of the old run', () {
    final sim = only(
      doors: [ObstacleRooms.door(12)],
      rods: const [RodsPlacement(depth: 12.1, turn: 0)],
    );
    playUntil(sim, () => sim.state.doors.single.slide > 0);
    for (var i = 0; i < 15; i++) {
      step(sim);
    }
    scene.draw(sim.state, 1);
    expect(halves(), hasLength(2));
    expect(rods(), hasLength(3));
    scene.restart();
    // The same IDs come again.
    final next = only(
      doors: [ObstacleRooms.door(12)],
      rods: const [RodsPlacement(depth: 30, turn: 0)],
    );
    scene.draw(next.state, 0);
    expect(halves().map((h) => placeOf(h).y), [12, 12]);
    expect(rods().map((r) => placeOf(r).y), everyElement(closeTo(30, 1e-4)));
  });

  test('says once when there is too much to draw', () {
    final reported = <String>[];
    final before = FlutterError.onError;
    FlutterError.onError = (details) =>
        reported.add(details.exceptionAsString());
    addTearDown(() => FlutterError.onError = before);
    final state = FakeState();
    for (var i = 0; i < 4; i++) {
      state.doors.add(_Door(id: i, depth: 10.0 + i));
    }
    for (var i = 0; i < 8; i++) {
      state.rods.add(_Rods(id: 10 + i, depth: 10.0 + i));
    }
    scene.draw(state, 1);
    expect(reported, isEmpty, reason: 'exactly full');
    expect(halves(), hasLength(8));
    expect(rods(), hasLength(24));
    state.doors.add(_Door(id: 5, depth: 30));
    state.rods.add(_Rods(id: 30, depth: 30));
    scene
      ..draw(state, 1)
      ..draw(state, 1);
    expect(reported, [contains('4 doors'), contains('8 sets of rods')]);
  });

  test('nothing is drawn beyond the fog', () {
    final state = FakeState()
      ..doors.add(_Door(depth: WellScene.fogEnd + 4))
      ..rods.add(_Rods(id: 2, depth: WellScene.fogEnd + 1));
    scene.draw(state, 1);
    // The button of this door hangs nearer.
    expect(button(), hasLength(2));
    expect(halves(), isEmpty);
    expect(rods(), isEmpty);
  });

  test('all rods in the file are the same shape', () {
    final shapes = (models.obstacles.rods as LoadedModel).shapes;
    expect(shapes, hasLength(balance.rodCount));
    final first = shapes.first.surface.positions;
    for (final (i, shape) in shapes.indexed) {
      final turn = i * 2 * math.pi / balance.rodCount;
      final (cos, sin) = (math.cos(turn), math.sin(turn));
      final points = shape.surface.positions;
      for (var c = 0; c < first.length; c += 3) {
        final (x, y, z) = (first[c], first[c + 1], first[c + 2]);
        final wanted = Vector3(x * cos - z * sin, y, x * sin + z * cos);
        var nearest = double.infinity;
        for (var p = 0; p < points.length; p += 3) {
          final point = Vector3(points[p], points[p + 1], points[p + 2]);
          nearest = math.min(nearest, point.distanceTo(wanted));
        }
        expect(nearest, lessThan(1e-4), reason: 'rod $i');
      }
    }
  });

  test('colours match the style file', () {
    final style = _style();
    Color hex(Object? text) => Color(
      0xFF000000 | int.parse((text! as String).substring(1), radix: 16),
    );
    final parts = style['mechanical'] as Map<String, dynamic>;
    for (final (key, look) in [
      ('door', ObstacleLooks.door),
      ('rods', ObstacleLooks.rods),
      ('button', ObstacleLooks.buttonSign),
    ]) {
      expect(look.color, hex((parts[key] as Map<String, dynamic>)['colour']));
      expect(look.finish, SceneFinish.matte);
    }

    // `gap_ring` in tools/assets/lib/looks.py.
    final open = style['openWorlds'] as Map<String, dynamic>;
    final glow = open['glow'] as Map<String, dynamic>;
    double number(String key) => (glow[key] as num).toDouble();
    Color shown(Color light, double most) {
      final (light: l, :strength, :hue) = toOklch(light);
      final darker = math.min(math.max(l - most, 0) / 0.3, 1);
      final gap = ((hue - 95 + 180) % 360 - 180).abs();
      final turn = number('yellowTurn') * math.max(0, 1 - gap / 30) * darker;
      return fromOklch(
        math.min(l, most),
        math.min(strength, number('strength')),
        hue - turn,
      );
    }

    double apart(Color a, Color b) {
      (double, double, double) lab(Color c) {
        final (:light, :strength, :hue) = toOklch(c);
        final angle = hue * math.pi / 180;
        return (light, strength * math.cos(angle), strength * math.sin(angle));
      }

      final ((l, x, y), (m, u, v)) = (lab(a), lab(b));
      return math.sqrt(
        math.pow(l - m, 2) + math.pow(x - u, 2) + math.pow(y - v, 2),
      );
    }

    final small = number('smallLight');
    bool nearGem(Color light) => ItemLooks.gemColors.any(
      (gem) => apart(shown(light, small), gem) < number('nearGem'),
    );
    final worlds = open['worlds'] as Map<String, dynamic>;
    for (var world = 1; world <= worldCount; world++) {
      final entry =
          worlds['w${'$world'.padLeft(2, '0')}'] as Map<String, dynamic>;
      final lights = [hex(entry['light']), hex(entry['second'])];
      final free = lights.where((light) => !nearGem(light)).firstOrNull;
      final wanted = free != null
          ? shown(free, small)
          : Color.lerp(
              shown(lights.first, 0.8),
              const Color(0xFFFFFFFF),
              number('gapRingWhite'),
            )!;
      final ring = ObstacleLooks.openingRing(_look(world)).color;
      for (final (a, b) in [
        (ring.r, wanted.r),
        (ring.g, wanted.g),
        (ring.b, wanted.b),
      ]) {
        expect(a, closeTo(b, 1.5 / 255), reason: 'world $world');
      }
    }
  });
}

WorldLook _look(int world) => WorldLook.of(world: world, room: 1);

double _length(double x, double z) => math.sqrt(x * x + z * z);

Map<String, dynamic> _style() =>
    jsonDecode(File('tools/assets/style.json').readAsStringSync())
        as Map<String, dynamic>;

String _shardFile(String type, int pattern) =>
    File('assets/models/glass_${type}_break_0$pattern.json').readAsStringSync();

/// The outline of each shard, from its file.
List<List<(double, double)>> _outlines(String type, int pattern) {
  final json = jsonDecode(_shardFile(type, pattern)) as Map<String, dynamic>;
  return [
    for (final shard in (json['shards'] as List).cast<Map<String, dynamic>>())
      [
        for (final corner in (shard['outline'] as List).cast<List<dynamic>>())
          ((corner[0] as num).toDouble(), (corner[1] as num).toDouble()),
      ],
  ];
}

/// Checks every corner of shards against the formula in [PaneState.angle].
void _expectShards(
  List<PlacedPart> parts,
  List<List<(double, double)>> shards,
  PaneState pane,
  double depth,
) {
  final (cos, sin) = (math.cos(pane.angle), math.sin(pane.angle));
  for (final part in parts) {
    final corners = _cornersOf(part);
    for (final (x, z) in shards[int.parse(part.name.substring(6))]) {
      final wantedX = pane.x + x * cos - z * sin;
      final wantedZ = pane.z + x * sin + z * cos;
      final gap = corners
          .map((c) => _length(c.x - wantedX, c.z - wantedZ))
          .reduce(math.min);
      // Beside an opening, the corners of the files are on its bevel.
      final byOpening =
          pane.type == PaneType.rotating && _length(x - 0.45, z) < 0.95;
      expect(gap, lessThan(byOpening ? 0.05 : 2e-4), reason: part.name);
    }
    expect(
      corners.map((c) => (c.y - depth).abs()).reduce(math.max),
      lessThan(0.08),
    );
  }
}

class _Door implements DoorState {
  _Door({required this.depth, this.id = 1});

  @override
  final int id;
  @override
  final double depth;
  @override
  double get buttonX => 1;
  @override
  double get buttonDepth => depth - 8;
  @override
  double get buttonZ => 1;
  @override
  bool isButtonBroken = false;
  @override
  double slide = 0;
  @override
  double previousSlide = 0;
}

class _Rods implements RodsState {
  _Rods({required this.id, required this.depth});

  @override
  final int id;
  @override
  final double depth;
  @override
  double get turn => 0;
  @override
  double get swing => 0;
  @override
  double get previousSwing => 0;
  @override
  int get hitsLeft => 2;
  @override
  bool get isBroken => false;
}

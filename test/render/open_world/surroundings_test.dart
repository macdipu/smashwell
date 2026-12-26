import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/halos.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/open_world/open_colours.dart';
import 'package:smashwell/render/open_world/open_paint.dart';
import 'package:smashwell/render/open_world/open_place.dart';
import 'package:smashwell/render/open_world/route.dart';
import 'package:smashwell/render/open_world/surroundings.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_renderer.dart';
import '../well/fake_sim.dart';
import 'kits.dart';

void main() {
  final balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  late FakeRenderer renderer;
  late KitLibrary kits;
  late Surroundings surroundings;

  Future<void> start(Set<int> open) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    renderer = FakeRenderer();
    kits = KitLibrary(BorrowedKits(open));
    surroundings = Surroundings(
      renderer,
      await WellModels.load(renderer),
      balance,
      kits,
      fogStart: 34,
      fogEnd: 64,
    );
  }

  FakeState at(int world, int room, double into, {double start = 1000}) =>
      FakeState()
        ..world = world
        ..room = room
        ..roomStartDepth = start
        ..roomEndDepth = start + 138
        ..cameraDepth = start + into;

  Future<void> draw(FakeState state) async {
    surroundings.draw(state, state.cameraDepth, now: 0);
    for (final world in [1, 2, 3, 4]) {
      await kits.settled(world);
    }
    for (var i = 0; i < 40; i++) {
      kits.uploadOne(renderer);
    }
    // The game has begun to load rooms before, so nothing was too late.
    kits.forgetFailures();
    surroundings.draw(state, state.cameraDepth, now: 0);
  }

  Iterable<FakePart> shown(SceneFinish finish) => renderer.slots.where(
    (slot) => slot.visible && slot.look?.finish == finish,
  );

  test(
    'the next kit loads in room 5, and the last one is freed in room 2',
    () async {
      await start({2, 3});
      for (final (world, room, loaded) in [
        (1, 4, <int>{}),
        (1, 5, {2}),
        (1, 6, {2}),
        (2, 1, {2}),
        (2, 2, {2}),
        (2, 4, {2}),
        (2, 5, {2, 3}),
        (2, 6, {2, 3}),
        (3, 1, {2, 3}),
        (3, 2, {3}),
        (3, 6, {3}),
        (4, 1, {3}),
        (4, 2, <int>{}),
      ]) {
        await draw(at(world, room, 60));
        expect(kits.loaded, loaded, reason: 'world $world, room $room');
      }
      expect(shown(SceneFinish.land), isEmpty);
    },
  );

  test('what was freed leaves the scene', () async {
    await start({2});
    final before = renderer.slots.length;
    await draw(at(2, 1, 60));
    expect(renderer.slots.length, greaterThan(before));
    await draw(at(4, 2, 60));
    expect(renderer.slots, hasLength(before));
    expect(renderer.groups, isEmpty);
  });

  test('in the app, all worlds and Endless are walled', () async {
    await start({});
    for (var world = 0; world <= 24; world++) {
      for (final room in [1, 6, 30]) {
        await draw(at(world, room, 60));
        expect(shown(SceneFinish.wall), isNotEmpty);
        expect(shown(SceneFinish.land), isEmpty);
        // Changes at once, as before there were open worlds.
        final look = WorldLook.of(world: world, room: room);
        expect(renderer.fog, look.fog);
        expect(surroundings.look, same(look));
      }
    }
    expect(kits.loaded, isEmpty);
  });

  test('the fog changes over 3 s if one of the worlds is open', () async {
    await start({2});
    final (well, open) = (
      WorldLook.of(world: 1, room: 1).fog,
      WorldLook.open(2).fog,
    );
    await draw(at(2, 1, 0));
    expect(renderer.fog, well);
    // World 2 falls at 4.6 m/s.
    await draw(at(2, 1, 6.9));
    expect(renderer.fog!.g, closeTo((well.g + open.g) / 2, 0.01));
    await draw(at(2, 1, 13.9));
    expect(renderer.fog, open);
  });

  test(
    'walls end where an open world begins, and begin where it ends',
    () async {
      await start({2});
      await draw(at(1, 6, 120));
      final walls = shown(SceneFinish.wall).toList();
      expect(walls, isNotEmpty);
      expect(walls.every((wall) => wall.depth < 1138), isTrue);
      expect(shown(SceneFinish.land), isNotEmpty);

      await draw(at(2, 6, 120));
      final next = shown(SceneFinish.wall).toList();
      expect(next, isNotEmpty);
      expect(next.every((wall) => wall.depth > 1138), isTrue);
      // In their own colours before the camera is there.
      expect(next.first.look, WorldLook.of(world: 3, room: 1).wall);
    },
  );

  List<FakePart> frames() => [
    for (final group in renderer.groups)
      if (identical(group.model, kits[2]!.frame))
        for (final part in group.parts)
          if (part.visible) part,
  ];

  /// Where the open side of a frame points. It is at +x in the model.
  ({double x, double z}) openSide(FakePart frame) =>
      (x: math.cos(frame.turn), z: -math.sin(frame.turn));

  test('the open side of a frame is where something needs the room', () async {
    await start({2});
    final rods = FakeRods(id: 1, depth: 1090, turn: 0.3);
    final state = at(2, 3, 60)
      ..panes.add(
        FakePane(id: 1, depth: 1070, type: PaneType.rotating, x: 0.4, z: -0.3),
      )
      ..doors.add(FakeDoor(id: 1, depth: 1080))
      ..rods.add(rods);
    await draw(state);
    final [pane, door, around] = frames();
    // Opposite to the middle of the pane.
    expect(openSide(pane).x, closeTo(-0.8, 1e-9));
    expect(openSide(pane).z, closeTo(0.6, 1e-9));
    // The halves slide along x.
    expect(openSide(door).x, closeTo(0, 1e-9));
    // In the middle between two hinges.
    final side = openSide(around);
    final nearest = [
      for (var rod = 0; rod < balance.rodCount; rod++)
        math.cos(rods.turn + rod * 2 * math.pi / balance.rodCount) * side.x +
            math.sin(rods.turn + rod * 2 * math.pi / balance.rodCount) * side.z,
    ].reduce(math.max);
    expect(nearest, closeTo(math.cos(math.pi / balance.rodCount), 1e-9));
  });

  test('linked panes have one frame, at the first of them', () async {
    await start({2});
    final state = at(2, 3, 60);
    for (final (i, link) in [7, 7, 7, null, 8, 8].indexed) {
      state.panes.add(FakePane(id: i, depth: 1070.0 + 2 * i, link: link));
    }
    await draw(state);
    expect(frames().map((frame) => frame.depth), [1070, 1076, 1078]);
  });

  test('the pieces of a landmark that goes on fit on each other', () async {
    await start({2});
    final columns = <double, FakePart>{};
    var pieces = 0;
    for (final (room, into) in [(1, 60.0), (2, 0.0), (3, 90.0), (6, 40.0)]) {
      await draw(at(2, room, into, start: 1000 + 138.0 * (room - 1)));
      final kit = kits[2]!;
      final stem = kit.marks[kit.plan.goesOn.single - 1].model;
      final depths = <double, List<double>>{};
      for (final slot in shown(SceneFinish.land)) {
        if (!identical(slot.model, stem)) continue;
        final column = math.atan2(slot.z, slot.x);
        final first = columns[column] ??= FakePart()
          ..x = slot.x
          ..z = slot.z
          ..turn = slot.turn;
        expect((slot.x, slot.z), (first.x, first.z));
        expect(slot.turn, first.turn);
        (depths[column] ??= []).add(slot.depth);
        pieces++;
      }
      for (final column in depths.values) {
        column.sort();
        for (var i = 1; i < column.length; i++) {
          expect(column[i] - column[i - 1], OpenPlace.markMetres);
        }
      }
    }
    expect(columns, hasLength(2));
    expect(pieces, greaterThan(12));
  });

  test('no prop is in the way of a door, whatever stood there', () async {
    await start({2});
    renderer.landTriangles = 100;
    var without = 0;
    // Each step is longer than the pool, so that every place gets a new prop.
    for (final hasDoor in [false, true]) {
      for (var depth = 1000.0; depth < 9000; depth += 63) {
        final state = at(2, 3, 0, start: depth);
        final doors = [
          for (var i = 0; i < 4; i++)
            FakeDoor(id: i, depth: depth + 6 + 11 * i),
        ];
        if (hasDoor) state.doors.addAll(doors);
        if (kits[2] == null) {
          await draw(state);
        } else {
          surroundings.draw(state, depth, now: 0);
        }
        final things = {for (final thing in kits[2]!.things) thing.model};
        final inTheWay = shown(SceneFinish.land).where(
          (slot) =>
              things.contains(slot.model) &&
              slot.x.abs() < 8 &&
              slot.z.abs() < 4.5 &&
              doors.any(
                (door) =>
                    slot.depth - door.depth > -1 &&
                    slot.depth - door.depth < 3.5,
              ),
        );
        if (hasDoor) {
          expect(inTheWay, isEmpty, reason: '$depth');
        } else {
          without += inTheWay.length;
        }
      }
    }
    expect(without, greaterThan(100));
  });

  test('the light changes over 3 s from room to room', () async {
    await start({2});
    final colours = OpenColours.of(2);
    final own = OpenColours.kits[2];
    // In room 6, Test, the second light takes over.
    for (final room in [3, 6]) {
      final (from, to) = (RoomLight.of(room - 1), RoomLight.of(room));
      expect(from.glow, isNot(to.glow));
      expect(from.second, isNot(to.second));
      final seen = <Color>{};
      for (final (into, share) in [(0.0, 0.0), (6.9, 0.5), (13.9, 1.0)]) {
        await draw(at(2, room, into));
        final wanted = OpenPaint(
          colours,
          glow: from.glow + (to.glow - from.glow) * share,
          second: from.second + (to.second - from.second) * share,
          lead: from.lead + (to.lead - from.lead) * share,
          own: own,
        );
        final frame = renderer.groups.firstWhere(
          (group) => identical(group.model, kits[2]!.frame),
        );
        final received = frame.look.land!.received;
        expect(
          received,
          wanted.near.land!.received,
          reason: 'room $room, $into m',
        );
        seen.add(received);
        expect(frame.look.color, wanted.near.color);
      }
      expect(seen, hasLength(3));
    }
  });

  test('halos are as strong as the light that leads', () async {
    await start({2});
    final state = at(2, 6, 60)..panes.add(FakePane(id: 1, depth: 1084));
    await draw(state);
    final place = OpenPlace(renderer, kits[2]!, balance);
    final route = Route(balance.worldCount)..follow(state);
    final halos = Halos(
      renderer,
      fovDegrees: balance.physics.verticalFovDegrees,
      aspect: balance.levels.narrowestScreen,
    );
    List<(bool, double)> show(double glow, double second, double lead) {
      place.light(glow, second, lead);
      halos.begin();
      place.draw(state, route, state.cameraDepth, Allowance(), halos, now: 0);
      halos.end(state.cameraDepth, Halos.most);
      return [for (final halo in halos.shown) (halo.isFrame, halo.strength)];
    }

    final full = show(1, 0.5, 0);
    expect(full.where((halo) => halo.$1), isNotEmpty);
    expect(full.where((halo) => !halo.$1), isNotEmpty);
    // The share of the main light no longer counts in Test.
    expect(show(0.5, 1, 1), full);
    expect(show(0.5, 1, 0), isNot(full));
  });

  test('a change of either light or the lead reaches all looks', () async {
    await start({2});
    await draw(at(2, 6, 60));
    final colours = OpenColours.of(2);
    final kit = kits[2]!;
    renderer.slots.clear();
    renderer.groups.clear();
    final place = OpenPlace(renderer, kit, balance);
    final frame = renderer.groups.first;
    final points = renderer.groups.skip(renderer.groups.length - 2);
    final ground = renderer.slots.first;
    for (final (glow, second, lead) in [
      (0.5, 0.4, 1.0),
      // Only the second light, then only the lead, then only the main one.
      (0.5, 1.0, 1.0),
      (0.5, 1.0, 0.2),
      (0.9, 1.0, 0.2),
    ]) {
      place
        ..light(glow, second, lead)
        ..drawGround(1000, Allowance(), progress: 0, extraHaze: 0);
      final wanted = OpenPaint(
        colours,
        glow: glow,
        second: second,
        lead: lead,
        own: OpenColours.kits[2],
      );
      final reason = '$glow, $second, $lead';
      expect(
        frame.look.land!.received,
        wanted.near.land!.received,
        reason: reason,
      );
      expect(ground.model, same(kit.ground));
      expect(
        ground.look!.land!.received,
        wanted.ground(0).land!.received,
        reason: reason,
      );
      // The points of the main light, then those of the second.
      expect(
        [for (final group in points) group.look.land!.glow],
        [
          for (final light in [colours.light, colours.second])
            OpenColours.shown(light, small: true),
        ],
      );
    }
  });

  test('a kit that is not there in time leaves its world walled', () async {
    await start({2, 3});
    // The camera is there, and nothing was loaded before.
    final state = at(2, 1, 60);
    surroundings.draw(state, state.cameraDepth, now: 0);
    expect(shown(SceneFinish.wall), isNotEmpty);
    await kits.settled(2);
    for (var i = 0; i < 40; i++) {
      kits.uploadOne(renderer);
    }
    surroundings.draw(state, state.cameraDepth, now: 0);
    expect(shown(SceneFinish.wall), isNotEmpty);
    expect(shown(SceneFinish.land), isEmpty);
    // The next world comes into view.
    final end = at(2, 6, 138 - 63);
    surroundings.draw(end, end.cameraDepth, now: 0);
    expect(kits.has(3), isFalse);
    // The next run has it at once.
    expect(surroundings.prepare(state, limit: KitLibrary.againLimit), isNull);
    surroundings.draw(state, state.cameraDepth, now: 0);
    expect(shown(SceneFinish.land), isNotEmpty);
    expect(shown(SceneFinish.wall), isEmpty);
  });

  test('a gap pane has a ring in an open world, and none in a well', () async {
    await start({2});
    final models = await WellModels.load(renderer);
    final scene = WellScene(renderer, models, balance, kits: kits);
    for (final (world, rings) in [(2, 1), (1, 0)]) {
      final state = at(world, 3, 60)
        ..panes.add(FakePane(id: 1, depth: 1070, type: PaneType.gap));
      scene.draw(state, 1);
      await kits.settled(2);
      for (var i = 0; i < 40; i++) {
        kits.uploadOne(renderer);
      }
      kits.forgetFailures();
      scene.draw(state, 1);
      expect(
        renderer.slots.where(
          (slot) =>
              slot.visible && identical(slot.model, models.obstacles.gapRing),
        ),
        hasLength(rings),
        reason: 'world $world',
      );
    }
  });

  test('props give way first if there are too many triangles', () async {
    await start({2});
    renderer.landTriangles = 1000;
    await draw(at(2, 3, 60));
    expect(surroundings.trianglesLeft, greaterThanOrEqualTo(0));
    final kit = kits[2]!;
    int count(Iterable<SceneModel> models) =>
        shown(SceneFinish.land).where((s) => models.contains(s.model)).length;
    expect(count([kit.ground]), 1);
    final marks = count([for (final mark in kit.marks) mark.model]);
    final things = count([for (final thing in kit.things) thing.model]);
    expect(marks, greaterThan(4));
    expect(
      (1 + marks + things) * 1000,
      lessThanOrEqualTo(Allowance.mostTriangles),
    );
    // Cheaper ones all fit.
    await start({2});
    renderer.landTriangles = 100;
    await draw(at(2, 3, 60));
    final more = [for (final thing in kits[2]!.things) thing.model];
    expect(count(more), greaterThan(things));
  });
}

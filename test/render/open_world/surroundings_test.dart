import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/open_world/open_place.dart';
import 'package:smashwell/render/open_world/surroundings.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/well_models.dart';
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

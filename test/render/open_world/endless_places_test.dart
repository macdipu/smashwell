import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/endless_world.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/open_world/open_colours.dart';
import 'package:smashwell/render/open_world/open_place.dart';
import 'package:smashwell/render/open_world/surroundings.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/obstacle_looks.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_renderer.dart';
import '../well/fake_sim.dart';
import 'kits.dart';

/// How Endless is drawn: a new world in each room.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  final all = {for (var world = 1; world <= 24; world++) world};
  const seed = 41;
  const depth = 360.0;

  late FakeRenderer renderer;
  late BorrowedKits source;
  late KitLibrary kits;
  late Surroundings surroundings;

  Future<void> start(Set<int> open) async {
    renderer = FakeRenderer();
    source = BorrowedKits(open);
    kits = KitLibrary(source);
    surroundings = Surroundings(
      renderer,
      await WellModels.load(renderer),
      balance,
      kits,
      fogStart: 34,
      fogEnd: 64,
      tooMany: (what, most) => fail('more than $most $what'),
    )..seed = seed;
  }

  FakeState at(int world, int room, double into) {
    final start = 38124 + (world == 0 ? room - 1 : room - 7) * depth;
    return FakeState()
      ..world = world
      ..room = room
      ..roomStartDepth = start
      ..roomEndDepth = start + depth
      ..cameraDepth = start + into
      ..previousCameraDepth = start + into;
  }

  int idOf(int room) => EndlessWorld.idOf(seed, room);

  /// Draws once all that this asks for is there.
  Future<void> draw(FakeState state) async {
    surroundings.draw(state, state.cameraDepth, now: 0);
    await kits.allSettled();
    for (var i = 0; i < 60; i++) {
      kits.uploadOne(renderer);
    }
    kits.forgetFailures();
    surroundings.draw(state, state.cameraDepth, now: 0);
  }

  Iterable<FakePart> shown(SceneFinish finish) => renderer.slots.where(
    (slot) => slot.visible && slot.look?.finish == finish,
  );

  test('with only the kit of world 2, all of Endless is walled, in the colours '
      'of the seed', () async {
    await start(KitLibrary.made);
    final fogs = <Color>{};
    for (final other in [seed, 42]) {
      surroundings.seed = other;
      for (var room = 1; room <= 30; room++) {
        surroundings.draw(at(0, room, 60), at(0, room, 60).cameraDepth, now: 0);
        final look = EndlessWorld.of(other, room).walls;
        expect(surroundings.look, same(look));
        expect(renderer.fog, look.fog);
        expect(shown(SceneFinish.wall), isNotEmpty);
        expect(shown(SceneFinish.wall).first.look, same(look.wall));
        expect(shown(SceneFinish.land), isEmpty);
        fogs.add(look.fog);
      }
    }
    expect(fogs.length, greaterThan(55));
    expect(source.files, isEmpty);
  });

  test('a world is open only if every kit is there that it takes from', () {
    for (final made in [
      <int>{},
      {2},
      {2, 5, 7, 18, 19},
      {for (var world = 1; world <= 12; world++) world},
      all,
    ]) {
      final library = KitLibrary(BorrowedKits(made));
      var open = 0;
      for (var room = 1; room <= 480; room++) {
        final EndlessWorld(:id, kits: from) = EndlessWorld.of(seed, room);
        final needed = {
          from.kit,
          ?from.landmarkKit,
          for (final (:kit, prop: _) in from.props) kit,
        };
        expect(library.has(id), made.containsAll(needed), reason: '$room');
        if (library.has(id)) open++;
      }
      // Props are from three kits, so one or two are never enough.
      expect(open, switch (made.length) {
        < 3 => 0,
        24 => 480,
        _ => greaterThan(0),
      });
    }
  });

  test('the next world loads at once, and the last one goes', () async {
    await start(all);
    await draw(at(24, 4, 60));
    expect(kits.loaded, {24});
    await draw(at(24, 5, 60));
    expect(kits.loaded, {24, idOf(1)});
    for (var room = 1; room <= 5; room++) {
      await draw(at(0, room, 1));
      expect(kits.loaded, {idOf(room), idOf(room + 1)});
      expect(surroundings.look, same(EndlessWorld.of(seed, room).place));
      expect(shown(SceneFinish.wall), isEmpty);
      expect(shown(SceneFinish.land), isNotEmpty);
    }
  });

  test('things come from the kits that the seed chose', () async {
    await start(all);
    var guests = 0;
    for (var room = 1; room <= 12; room++) {
      source.files.clear();
      kits = KitLibrary(source);
      final id = idOf(room);
      await kits.prepare(renderer, id);
      final EndlessKits(:kit, :landmarkKit, :props) = EndlessWorld.byId(id)
          .kits;
      String of(int world, String name) =>
          'w${'$world'.padLeft(2, '0')}_$name.glb';
      expect(
        [
          for (final file in source.files)
            if (file.endsWith('.glb')) file,
        ],
        [
          of(kit, 'ground_01'),
          of(kit, 'frame_01'),
          of(kit, 'mark_01'),
          of(kit, 'mark_02'),
          of(landmarkKit ?? kit, 'mark_03'),
          for (final (kit: from, :prop) in props) of(from, 'thing_0$prop'),
        ],
      );
      final made = kits[id]!;
      expect(
        [for (final piece in made.marks) piece.isBorrowed],
        [false, false, landmarkKit != null],
      );
      expect(
        [for (final piece in made.things) piece.isBorrowed],
        [false, true, true],
      );
      for (final piece in [...made.marks, ...made.things]) {
        if (piece.isBorrowed) expect(piece.halos, isEmpty);
      }
      // World 2 stands in for all, and its first landmark has three.
      expect(made.marks.first.halos, hasLength(3));
      if (landmarkKit != null) guests++;
    }
    expect(guests, inInclusiveRange(2, 10));
  });

  test('borrowed things are dark shapes, all others glow', () async {
    await start(all);
    var (dark, bright) = (0, 0);
    for (var room = 1; room <= 6; room++) {
      for (final into in [40.0, 180.0, 300.0]) {
        await draw(at(0, room, into));
        final kit = kits[idOf(room)]!;
        final colours = EndlessWorld.of(seed, room).colours;
        final glow = OpenColours.shown(colours.light, small: true);
        for (final piece in [...kit.marks, ...kit.things]) {
          for (final slot in shown(SceneFinish.land)) {
            if (!identical(slot.model, piece.model)) continue;
            final land = slot.look!.land!;
            if (piece.isBorrowed) {
              expect(land.glow, land.second);
              expect(land.received, const Color(0xFF000000));
              dark++;
            } else {
              expect(land.glow, glow);
              bright++;
            }
          }
        }
      }
    }
    expect(dark, greaterThan(20));
    expect(bright, greaterThan(20));
  });

  test('all three landmarks of a world stand in its one room', () async {
    await start(all);
    for (var room = 1; room <= 6; room++) {
      final marks = <int>{};
      for (var into = 10.0; into < 360; into += 40) {
        await draw(at(0, room, into));
        for (final (i, mark) in kits[idOf(room)]!.marks.indexed) {
          if (shown(SceneFinish.land)
              .any((slot) => identical(slot.model, mark.model))) {
            marks.add(i + 1);
          }
        }
      }
      expect(marks, {1, 2, 3}, reason: 'room $room');
    }
  });

  test('the ground comes closer in each room as in a whole world', () async {
    await start(all);
    for (final room in [1, 4, 9]) {
      final away = <double>[];
      for (final into in [30.0, 180.0, 325.0]) {
        final state = at(0, room, into);
        await draw(state);
        final ground = shown(SceneFinish.land).singleWhere(
          (slot) => identical(slot.model, kits[idOf(room)]!.ground),
        );
        away.add(ground.depth - state.cameraDepth);
      }
      for (final (i, wanted) in [315.0, 240.0, 167.5].indexed) {
        expect(away[i], closeTo(wanted, 0.01), reason: 'room $room');
      }
    }
  });

  test('from one open world to the next nothing jumps', () async {
    await start(all);
    const step = 0.2;
    const seconds = 3.0;
    for (final room in [1, 5, 6]) {
      final fogs = <Color>[];
      final hidden = <double>[];
      // 12 m/s for the last metres of a room and the first of the next.
      for (var into = -40.0; into <= 40; into += step) {
        final state = into < 0
            ? at(0, room, depth + into)
            : at(0, room + 1, into);
        if (into == -40) await draw(state);
        surroundings.draw(state, state.cameraDepth, now: 0);
        kits.uploadOne(renderer);
        fogs.add(renderer.fog!);
        final ground = kits[idOf(into < 0 ? room : room + 1)]!.ground;
        final looks = [
          for (final slot in shown(SceneFinish.land))
            if (identical(slot.model, ground)) slot.look!.land!.hazeShare!,
        ];
        // Not drawn at all where the haze would hide it.
        hidden.add(looks.isEmpty ? 1 : looks.single);
      }
      final (from, to) = (
        EndlessWorld.of(seed, room).place.fog,
        EndlessWorld.of(seed, room + 1).place.fog,
      );
      expect((fogs.first, fogs.last), (from, to));
      // The grounds change places while the haze hides them.
      final border = (40 / step).round();
      for (final i in [border - 1, border, border + 1]) {
        expect(hidden[i], greaterThan(0.97));
      }
      expect([hidden.first, hidden.last], everyElement(closeTo(0.3, 1e-6)));
      // No step is larger than an even change over 3 s has.
      const share = step / (12 * seconds) * 1.05;
      for (var i = 1; i < fogs.length; i++) {
        for (final (a, b, whole) in [
          (fogs[i - 1].r, fogs[i].r, to.r - from.r),
          (fogs[i - 1].g, fogs[i].g, to.g - from.g),
          (fogs[i - 1].b, fogs[i].b, to.b - from.b),
        ]) {
          expect((b - a).abs(), lessThanOrEqualTo(share * whole.abs() + 1e-6));
        }
      }
    }
  });

  test('worlds are worked out a room ahead, one in a frame', () async {
    await start({});
    // Another seed, so that no other test has worked them out.
    surroundings.seed = 777;
    bool isThere(int room) => !EndlessWorld.prepare(777, room);
    void frame(int world, int room, double into) {
      final state = at(world, room, into);
      surroundings.draw(state, state.cameraDepth, now: 0);
    }

    frame(24, 1, 20);
    frame(24, 1, 20.2);
    expect([isThere(1), isThere(2)], [true, true]);
    frame(0, 1, 0);
    frame(0, 1, 13);
    frame(0, 1, 13.2);
    expect(isThere(3), isTrue);
  });

  test('the world where the run began is not worked out again', () async {
    await start(KitLibrary.made);
    surroundings.seed = 778;
    for (var room = 1; room <= 12; room++) {
      final state = at(0, room, 60);
      if (room == 1) {
        await surroundings.prepare(state, limit: KitLibrary.againLimit);
      }
      for (var frame = 0; frame < 3; frame++) {
        surroundings.draw(state, state.cameraDepth, now: 0);
      }
    }
    // True, because the last draws have not asked for it.
    expect(EndlessWorld.prepare(778, 1), isTrue);
  });

  test('a room far down has its kit too', () async {
    await start(all);
    await draw(at(0, 5000, 60));
    expect(kits.loaded, {idOf(5000), idOf(5001)});
    expect(shown(SceneFinish.land), isNotEmpty);
    expect(shown(SceneFinish.wall), isEmpty);
  });

  test('rings of openings follow the seed', () async {
    await start({});
    final scene = WellScene(
      renderer,
      await WellModels.load(renderer),
      balance,
      kits: kits,
    )..seed = seed;
    for (var room = 1; room <= 6; room++) {
      final state = at(0, room, 60);
      state.panes.add(
        FakePane(id: 1, depth: state.cameraDepth + 10, type: PaneType.rotating),
      );
      scene.draw(state, 1);
      final ring = ObstacleLooks.openingRing(world: 0, room: room, seed: seed);
      expect(
        renderer.slots.where((slot) => slot.visible && slot.look == ring),
        hasLength(1),
      );
      expect(scene.surroundings.look, same(EndlessWorld.of(seed, room).walls));
    }
    expect(OpenPlace.reach, lessThan(depth));
    expect(WorldLook.of(world: 0, room: 1, seed: seed).gems, hasLength(3));
  });
}

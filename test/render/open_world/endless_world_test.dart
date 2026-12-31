import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Color, Locale;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/l10n/app_localizations.dart';
import 'package:smashwell/render/open_world/colour_maths.dart';
import 'package:smashwell/render/open_world/endless_data.dart';
import 'package:smashwell/render/open_world/endless_world.dart';
import 'package:smashwell/render/open_world/open_colours.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/obstacle_looks.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The worlds that `looks.py` came to. Any other file made by its
/// `endless_values` can be compared too.
const _values = String.fromEnvironment(
  'ENDLESS_VALUES',
  defaultValue: 'tools/assets/lib/endless_values.txt',
);

/// How many seeds in a row are tried, from 0. Fewer with
/// `--dart-define=ENDLESS_SEEDS=500`.
const _seeds = int.fromEnvironment('ENDLESS_SEEDS', defaultValue: 10000);

/// Rooms of each of these seeds.
const _rooms = 4;

String _hex(Color color) {
  final digits = (color.toARGB32() & 0xFFFFFF).toRadixString(16);
  return '#${digits.toUpperCase().padLeft(6, '0')}';
}

String _key(int world) => 'w${'$world'.padLeft(2, '0')}';

/// A world as a line of `endless_values.txt`.
String _line(int seed, int number) {
  final world = EndlessWorld.of(seed, number + 1);
  final EndlessWorld(:kits, wall: walls, colours: place) = world;
  final nearMain = [
    for (final kind in GemKind.values)
      if (colourDistance(walls!.main, ItemLooks.gemColors[kind.index]) < 0.15)
        kind.name,
  ];
  return [
    seed,
    number,
    _key(kits.kit),
    if (kits.landmarkKit case final guest?) _key(guest) else '-',
    for (final (:kit, :prop) in kits.props) '${_key(kit)}/0$prop',
    for (final color in [walls!.main, walls.dark, walls.accent]) _hex(color),
    walls.fog.toStringAsFixed(2),
    if (nearMain.isEmpty) '-' else nearMain.join('+'),
    world.wallTries,
    for (final color in [
      place.light,
      place.second,
      place.ground,
      place.ground2,
      place.haze,
    ])
      _hex(color),
    place.gemNeedingRim?.name ?? '-',
    _hex(place.openingRing),
    world.openTries,
    // As the player reads it.
    lookupAppLocalizations(const Locale('en'))
        .endlessWorldName(world.lightName, 'w${kits.kit}'),
  ].join(' ');
}

/// The smallest value found for each thing, and in which world.
class _Least {
  final Map<String, (double, String)> found = {};

  void add(String what, double value, EndlessWorld world) {
    if (value < (found[what]?.$1 ?? double.infinity)) {
      found[what] = (value, 'seed ${world.seed}, room ${world.room}');
    }
  }

  void expectAtLeast(String what, double limit) => expect(
    found[what]!.$1,
    greaterThanOrEqualTo(limit),
    reason: '$what, ${found[what]!.$2}',
  );
}

double _nearest(Color thing, List<Oklab> behind) {
  final own = Oklab.of(thing);
  return behind.map(own.distanceTo).reduce(math.min);
}

void main() {
  final style = jsonDecode(
    File('tools/assets/style.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  test('worlds are those of looks.py', () {
    final lines = LineSplitter.split(File(_values).readAsStringSync());
    var count = 0;
    for (final line in lines) {
      final [seed, number, ...] = line.split(' ');
      expect(_line(int.parse(seed), int.parse(number)), line);
      count++;
    }
    expect(count, greaterThan(100));
  });

  test('the same seed and room give the same world, in any order', () {
    final places = [
      for (var seed = 5; seed < 8; seed++)
        for (var number = 0; number < 30; number++) (seed, number),
    ];
    // More than are kept, so each is worked out again.
    final there = [for (final (seed, room) in places) _line(seed, room)];
    final back = [
      for (final (seed, room) in places.reversed) _line(seed, room),
    ];
    expect(back.reversed, there);
    expect(there.toSet(), hasLength(places.length));
    // A look stays the same object while it is in use, so nothing is set again.
    final world = EndlessWorld.of(5, 1);
    expect(EndlessWorld.byId(world.id), same(world));
    expect(WorldLook.open(world.id), same(world.place));
    expect(WorldLook.of(world: 0, room: 1, seed: 5), same(world.walls));
    expect(OpenColours.of(world.id), same(world.colours));
  });

  test('an id says which seed and room it is', () {
    for (final (seed, room) in [
      (0, 1),
      (0, 1048575),
      (4294967295, 1),
      (7, 9),
    ]) {
      final id = EndlessWorld.idOf(seed, room);
      expect(id, lessThan(0));
      final world = EndlessWorld.byId(id);
      expect((world.seed, world.room, world.id), (seed, room, id));
    }
    expect(() => EndlessWorld.idOf(1, 0), throwsRangeError);
    expect(() => EndlessWorld.idOf(1, 1048576), throwsRangeError);
  });

  test('all 24 kits come before one returns, and never that of world 24 '
      'first', () {
    for (var seed = 0; seed < 100; seed++) {
      final kits = [
        for (var room = 1; room <= 48; room++)
          EndlessWorld.of(seed, room).kits.kit,
      ];
      expect(kits.take(24).toSet(), hasLength(24));
      expect(kits.skip(24), kits.take(24));
      expect(kits.first, isNot(24));
    }
  });

  test('the kit of the ground is known without the rest of the world', () {
    for (final seed in [0, 1, 7, 4294967295]) {
      for (var room = 1; room <= 50; room++) {
        expect(
          EndlessWorld.kitOf(seed, room),
          EndlessWorld.of(seed, room).kits.kit,
          reason: 'seed $seed, room $room',
        );
      }
    }
  });

  test('$_seeds seeds in a row pass the limits', () {
    final (inPlace, inWell) = (_Least(), _Least());
    final neighbours = _Least();
    final things = {
      'glass': ItemLooks.flatGlass.edgeColor,
      for (final kind in GemKind.values)
        kind.name: ItemLooks.gemColors[kind.index],
      'ball': ItemLooks.ball.color,
      for (final kind in PowerUpKind.values)
        kind.name: ItemLooks.powerUps[kind.index].color,
    };
    var (tries, longest) = (0, Duration.zero);
    final clock = Stopwatch();
    for (var seed = 0; seed < _seeds; seed++) {
      var before = (
        kit: 24,
        light: OpenColours.of(24).light,
        main: WorldLook.of(world: 24, room: 6).wall.color,
      );
      for (var room = 1; room <= _rooms; room++) {
        clock
          ..reset()
          ..start();
        EndlessWorld.prepare(seed, room);
        clock.stop();
        if (clock.elapsed > longest && seed > 20) longest = clock.elapsed;
        final world = EndlessWorld.of(seed, room);
        tries = math.max(tries, math.max(world.openTries, world.wallTries));
        final colours = world.colours;
        final behind = [for (final c in colours.behind) Oklab.of(c)];
        // As dim as each of the six kinds of light shows large areas.
        for (var kind = 1; kind <= roomsPerWorld; kind++) {
          final light = RoomLight.ofEndless(kind);
          for (final (own, share) in [
            (colours.light, light.glow),
            (colours.second, light.second),
          ]) {
            behind.add(
              Oklab.of(
                between(
                  colours.haze,
                  OpenColours.shown(own, small: false),
                  share,
                ),
              ),
            );
          }
        }
        final small = [
          for (final light in [colours.light, colours.second])
            Oklab.of(OpenColours.shown(light, small: true)),
        ];
        final walls = _wallsSeen(world.walls);
        for (final MapEntry(key: name, value: color) in things.entries) {
          inPlace
            ..add(name, _nearest(color, behind), world)
            ..add('$name from small lights', _nearest(color, small), world);
          inWell.add(name, _nearest(color, walls), world);
        }
        for (final kind in GemKind.values) {
          final color = ItemLooks.gemColors[kind.index];
          if (world.walls.gems[kind.index].rimWidth == 0) {
            inWell.add('gem without a rim', _nearest(color, walls), world);
          }
        }
        final now = (
          kit: world.kits.kit,
          light: colours.light,
          main: world.walls.wall.color,
        );
        expect(now.kit, isNot(before.kit));
        neighbours
          ..add('open', colourDistance(before.light, now.light), world)
          ..add('walled', colourDistance(before.main, now.main), world);
        before = now;
      }
    }
    for (final (name, least) in [
      ('open', inPlace),
      ('walled', inWell),
      ('from the world before', neighbours),
    ]) {
      final values = [
        for (final MapEntry(:key, value: (value, where)) in least.found.entries)
          '$key ${value.toStringAsFixed(4)} ($where)',
      ];
      debugPrint('$name: ${values.join(', ')}');
    }
    debugPrint('$tries tries at most, $longest at most for one world');
    // Written out, so that a wrong limit in the data is noticed as well.
    inPlace
      ..expectAtLeast('glass', 0.4)
      ..expectAtLeast('ball', 0.3)
      ..expectAtLeast('glass from small lights', 0.17)
      ..expectAtLeast('ball from small lights', 0.09);
    inWell
      ..expectAtLeast('glass', 0.33)
      ..expectAtLeast('ball', 0.22)
      ..expectAtLeast('gem without a rim', 0.15);
    for (final kind in GemKind.values) {
      inPlace
        ..expectAtLeast(kind.name, 0.15)
        ..expectAtLeast('${kind.name} from small lights', 0.125);
      inWell.expectAtLeast(kind.name, 0.14);
    }
    for (final kind in PowerUpKind.values) {
      inPlace.expectAtLeast(kind.name, 0.15);
    }
    final apart =
        ((style['endless'] as Map<String, dynamic>)['neighbourDistance'] as num)
            .toDouble();
    neighbours
      ..expectAtLeast('open', apart)
      ..expectAtLeast('walled', apart);
    expect(tries, lessThan(EndlessData.tries));
  });

  test('without a colour that passes, a world has those of its first kit', () {
    for (var room = 1; room <= 24; room++) {
      final world = EndlessWorld.withTries(5, room, 0);
      final EndlessKits(:kit) = world.kits;
      expect(kit, EndlessWorld.of(5, room).kits.kit);
      final own = OpenColours.of(kit);
      expect(
        [world.colours.light, world.colours.second, world.colours.haze],
        [own.light, own.second, own.haze],
      );
      expect(world.place.fog, WorldLook.open(kit).fog);
      expect(world.wall, isNull);
      final walls = WorldLook.of(world: kit, room: 1);
      expect(world.walls.wall.color, walls.wall.color);
      expect(world.walls.fog, walls.fog);
      expect(
        [for (final gem in world.walls.gems) gem.rimWidth],
        [for (final gem in walls.gems) gem.rimWidth],
      );
    }
  });

  test('looks take the colours of the world', () {
    expect(wallFogEnd, WellScene.fogEnd);
    for (var room = 1; room <= 24; room++) {
      final world = EndlessWorld.of(3, room);
      final EndlessWorld(:walls, :place, :colours, :wall) = world;
      expect(walls.wall.color, wall!.main);
      expect(walls.wall.shadeColor, wall.dark);
      expect(walls.fog.g, closeTo(wall.dark.g * wall.fog, 1e-3));
      expect(walls.ball.mirrorColor, wall.main);
      expect(place.fog, colours.haze);
      expect(
        ObstacleLooks.openingRing(world: 0, room: room, seed: 3).color,
        colours.openingRing,
      );
      expect(OpenColours.isNearGem(colours.openingRing), isFalse);
      // Only in a well.
      expect(walls.powerUps[PowerUpKind.rain.index].rimWidth, greaterThan(0));
      expect(place.powerUps[PowerUpKind.rain.index].rimWidth, 0);
      // One rim at most, or draw calls grow with each gem.
      for (final look in [walls, place]) {
        expect(
          [
            for (final kind in GemKind.values)
              if (look.gems[kind.index].rimWidth > 0) kind,
          ],
          [?look.gemNeedingRim],
        );
      }
    }
  });
}

/// The walls as the shader shows them, worked out again from its numbers and
/// not with the code under test.
List<Oklab> _wallsSeen(WorldLook look) {
  final SceneLook(color: main, shadeColor: dark) = look.wall;
  final fog = look.fog;
  return [
    for (final away in [6.0, 20.0, 40.0])
      for (final wrap in [1.0, 0.7, 0.4])
        () {
          final near = math.pow(1 - away / 64, 2);
          double lit(double main, double dark) =>
              0.8 * (dark + (main - dark) * 0.85 * wrap * wrap);
          final (r, g, b) = (
            lit(main.r, dark.r),
            lit(main.g, dark.g),
            lit(main.b, dark.b),
          );
          final grey = 0.333 * (r + g + b);
          double seen(double v, double far) =>
              far + (v + (v - grey) * 0.35 * near - far) * near;
          int byte(double v) => (v.clamp(0, 1) * 255).round();
          return Oklab.of(
            Color.fromARGB(
              255,
              byte(seen(r, fog.r)),
              byte(seen(g, fog.g)),
              byte(seen(b, fog.b)),
            ),
          );
        }(),
  ];
}

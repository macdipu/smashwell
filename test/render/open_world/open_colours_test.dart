import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/colour_maths.dart';
import 'package:smashwell/render/open_world/open_colours.dart';
import 'package:smashwell/render/open_world/open_paint.dart';
import 'package:smashwell/render/well/obstacle_looks.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

typedef _Json = Map<String, dynamic>;

Color _hex(Object? text) =>
    Color(0xFF000000 | int.parse((text! as String).substring(1), radix: 16));

void main() {
  final style =
      jsonDecode(File('tools/assets/style.json').readAsStringSync()) as _Json;
  final open = style['openWorlds'] as _Json;
  final worlds = open['worlds'] as _Json;

  test('the colours of all 24 open worlds match the style file', () {
    expect(OpenColours.worldCount, 24);
    for (var world = 1; world <= 24; world++) {
      final key = 'w${'$world'.padLeft(2, '0')}';
      final wanted = worlds[key] as _Json;
      final own = OpenColours.of(world);
      expect(own.light, _hex(wanted['light']), reason: key);
      expect(own.second, _hex(wanted['second']), reason: key);
      expect(own.ground, _hex(wanted['groundColour']), reason: key);
      expect(own.ground2, _hex(wanted['groundColour2']), reason: key);
      expect(own.haze, _hex(wanted['haze']), reason: key);
      expect(WorldLook.open(world).fog, own.haze, reason: key);
    }
  });

  test('the colours of kits match the style file', () {
    expect(
      {
        for (final MapEntry(:key, :value) in worlds.entries)
          if ((value as _Json)['kitColours'] case final _Json own)
            int.parse(key.substring(1)): [
              for (final where in ['ground', 'near'])
                for (final colour in own[where] as List) _hex(colour),
            ],
      },
      {
        for (final MapEntry(:key, :value) in OpenColours.kits.entries)
          key: [...value.ground, ...value.near],
      },
    );
    // They reach the scene, whatever the light of the room.
    final own = OpenColours.kits[2]!;
    for (final glow in [0.5, 1.0]) {
      final paint = OpenPaint(
        OpenColours.of(2),
        glow: glow,
        second: 1,
        own: own,
      );
      for (final (look, wanted) in [
        (paint.near, own.near),
        (paint.ground(0), own.ground),
      ]) {
        expect([look.color, look.land!.second, look.land!.third], wanted);
      }
    }
  });

  test('the rules of glow match the style file', () {
    final glow = open['glow'] as _Json;
    expect(OpenColours.largeLight, glow['largeLight']);
    expect(OpenColours.smallLight, glow['smallLight']);
    expect(OpenColours.mostStrength, glow['strength']);
    expect(OpenColours.nearGem, glow['nearGem']);
    expect(OpenColours.yellowTurn, glow['yellowTurn']);
    expect(OpenColours.haloPeak, (glow['haloPeak'] as List).last);
    expect(OpenColours.haloCovered, glow['haloCovered']);
    expect(OpenColours.gapRingWhite, glow['gapRingWhite']);
    expect(OpenColours.rimBelow, open['rimBelow']);
  });

  test('the six rooms match the style file, and then they begin again', () {
    final rooms = (open['rooms'] as List).cast<_Json>();
    for (final (i, wanted) in rooms.indexed) {
      final room = RoomLight.of(i + 1);
      expect(room.glow, wanted['glow']);
      expect(room.second, wanted['second']);
      expect(room.landmarks, wanted['landmarks']);
      expect(room.halos, wanted['halos']);
      expect(room.points, wanted['points']);
      expect(room.props, wanted['props']);
      expect(RoomLight.of(i + 7), same(room));
    }
  });

  test('large lights stay darker than small ones, near a gem both do', () {
    for (var world = 1; world <= 24; world++) {
      final own = OpenColours.of(world);
      for (final light in [own.light, own.second]) {
        final large = Oklab.of(OpenColours.shown(light, small: false)).light;
        final small = Oklab.of(OpenColours.shown(light, small: true)).light;
        expect(large, lessThanOrEqualTo(0.505));
        expect(small, lessThanOrEqualTo(0.805));
        if (OpenColours.isNearGem(light)) expect(small, large);
      }
    }
    // Named in docs/style.md.
    expect(
      [
        for (var world = 1; world <= 24; world++)
          if (OpenColours.isNearGem(OpenColours.of(world).light)) world,
      ],
      [1, 3, 5, 8, 10, 14, 16, 17, 20, 21, 23, 24],
    );
  });

  test('rings have the colours of gap_ring in looks.py', () {
    // Worked out by it for worlds 1 to 12.
    const wanted = [
      0xFF9BC4E1,
      0xFF50D9B4,
      0xFFE08256,
      0xFF69CEE6,
      0xFFFFCDB9,
      0xFFB89EFF,
      0xFF99C7CD,
      0xFF69D3C6,
      0xFFEDA4CC,
      0xFF92B3CB,
      0xFFDB8EF2,
      0xFFE8ACAD,
    ];
    for (final (i, color) in wanted.indexed) {
      final ring = ObstacleLooks.openingRing(world: i + 1, room: 1);
      expect(ring.color, Color(color), reason: 'world ${i + 1}');
    }
  });

  test('a room of Endless has the ring of the world whose walls it has', () {
    for (var room = 1; room <= 30; room++) {
      final walls = WorldLook.of(world: 0, room: room);
      final world = [
        for (var world = 1; world <= WorldLook.worldCount; world++)
          if (identical(WorldLook.of(world: world, room: 1), walls)) world,
      ].single;
      expect(
        ObstacleLooks.openingRing(world: 0, room: room),
        same(ObstacleLooks.openingRing(world: world, room: 1)),
      );
    }
  });

  test('gems that are too near to what is behind them get a rim', () {
    expect(WorldLook.open(2).gemNeedingRim, GemKind.jade);
    for (var world = 1; world <= 24; world++) {
      final own = OpenColours.of(world);
      final look = WorldLook.open(world);
      for (final kind in GemKind.values) {
        final least = own.behind
            .map((c) => colourDistance(c, ItemLooks.gemColors[kind.index]))
            .reduce((a, b) => a < b ? a : b);
        // The limit of openWorlds.standOut.
        expect(least, greaterThanOrEqualTo(0.15), reason: '$world $kind');
        if (kind != look.gemNeedingRim) {
          expect(look.gems[kind.index].rimWidth, 0);
        } else {
          expect(least, lessThan(OpenColours.rimBelow));
          expect(look.gems[kind.index].rimWidth, greaterThan(0));
        }
      }
    }
  });
}

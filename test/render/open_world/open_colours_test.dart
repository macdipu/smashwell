import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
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
    // They reach the scene, whatever the strength of the light. What is near is
    // darker while the main light leads.
    final own = OpenColours.kits[2]!;
    for (final (glow, lead) in [(0.5, 0.0), (1.0, 0.0), (0.5, 1.0)]) {
      final paint = OpenPaint(
        OpenColours.of(2),
        glow: glow,
        second: 1,
        lead: lead,
        own: own,
      );
      for (final (look, wanted) in [
        (
          paint.near,
          lead == 1 ? own.near : [for (final c in own.near) _dimmed(c)],
        ),
        (paint.frame, own.near),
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

  /// The looks of a world while room [room] begins, from the light of the room
  /// before it to its own.
  Iterable<OpenPaint> changeTo(int room, OpenColours colours) sync* {
    final (from, to) = (
      RoomLight.of(room == 1 ? 6 : room - 1),
      RoomLight.of(room),
    );
    for (var step = 0; step <= 50; step++) {
      yield OpenPaint(
        colours,
        glow: from.glow + (to.glow - from.glow) * step / 50,
        second: from.second + (to.second - from.second) * step / 50,
        lead: from.lead + (to.lead - from.lead) * step / 50,
      );
    }
  }

  /// The most of its light that a halo shows beside the thing that glows.
  final shows = OpenColours.haloPeak * math.pow(1 - OpenColours.haloCovered, 2);

  /// What a halo adds in its middle.
  List<double> added(OpenPaint paint) => [
    for (final v in [
      paint.halo.color.r,
      paint.halo.color.g,
      paint.halo.color.b,
    ])
      v * paint.strength * shows,
  ];

  test('the second light leads in the Test room, and in no other', () {
    for (final (world, own) in [
      for (var world = 1; world <= 24; world++) (world, null),
      for (final MapEntry(:key, :value) in OpenColours.kits.entries)
        (key, value),
    ]) {
      final colours = OpenColours.of(world);
      for (var room = 1; room <= 6; room++) {
        final RoomLight(:glow, :second, :lead) = RoomLight.of(room);
        final paint = OpenPaint(
          colours,
          glow: glow,
          second: second,
          lead: lead,
          own: own,
        );
        final isTest = room == 6;
        expect(lead, isTest ? 1 : 0);
        final leads = isTest ? colours.second : colours.light;
        final reason = 'world $world, room $room, kit ${own != null}';
        // Halos have the whole share of the room.
        expect(paint.strength, isTest ? 1 : glow, reason: reason);
        final small = OpenColours.shown(leads, small: true);
        expect(paint.frameHalo.color.withValues(alpha: 1), small);
        // All that is large is darker in the main light.
        expect(
          paint.halo.color.withValues(alpha: 1),
          isTest
              ? small
              : between(const Color(0xFF000000), small, OpenPaint.mainHalos),
          reason: reason,
        );
        // Surfaces have less of the second light, so that glass stands out.
        final share = !isTest
            ? glow
            : own == null
            ? 0.3
            : 0.5;
        final wide = OpenColours.shown(leads, small: false);
        expect(paint.large, between(colours.haze, wide, share), reason: reason);
        final received = between(
          const Color(0xFF000000),
          wide,
          0.75 * share * (isTest ? 1 : OpenPaint.mainSurfaces),
        );
        // Frames have all of the light.
        expect(
          paint.frame.land!.received,
          between(const Color(0xFF000000), wide, 0.75 * share),
          reason: reason,
        );
        for (final look in [paint.near, paint.ground(0)]) {
          // The far ground takes none of the second light.
          expect(
            look.land!.received,
            isTest && look != paint.near ? const Color(0xFF000000) : received,
            reason: reason,
          );
          // Small lights stay as they are.
          expect(
            look.land!.glow,
            OpenColours.shown(colours.light, small: true),
            reason: reason,
          );
        }
      }
    }
  });

  test('the main light is held back behind glass, but not on frames', () {
    // The numbers are written out, so that a change of either share is noticed.
    // The edges of glass were measured with 75% and 60%.
    double sum(Color colour) => colour.r + colour.g + colour.b;
    for (final MapEntry(key: world, value: own) in OpenColours.kits.entries) {
      final colours = OpenColours.of(world);
      for (var room = 1; room <= 5; room++) {
        final RoomLight(:glow, :second, :lead) = RoomLight.of(room);
        final paint = OpenPaint(
          colours,
          glow: glow,
          second: second,
          lead: lead,
          own: own,
        );
        final light = OpenColours.shown(colours.light, small: true);
        final frame = paint.frame;
        for (final (dark, full, share) in [
          (paint.near.color, frame.color, 0.75),
          (paint.near.land!.second, frame.land!.second, 0.75),
          (paint.near.land!.third, frame.land!.third, 0.75),
          (paint.near.land!.received, frame.land!.received, 0.75),
          (paint.ground(0).land!.received, frame.land!.received, 0.75),
          (paint.halo.color, light, 0.6),
          (paint.frameHalo.color, light, 1.0),
        ]) {
          final reason = 'world $world, room $room';
          expect(sum(dark) / sum(full), closeTo(share, 0.02), reason: reason);
        }
        expect(frame.color, own.near.first);
      }
    }
  });

  test('the light never jumps while a room begins', () {
    for (var world = 1; world <= 24; world++) {
      for (var room = 2; room <= 6; room++) {
        OpenPaint? last;
        for (final paint in changeTo(room, OpenColours.of(world))) {
          if (last != null) {
            final reason = 'world $world, room $room';
            // One of 50 steps in 3 s, so about three frames.
            expect(
              colourDistance(paint.large, last.large),
              lessThan(0.02),
              reason: reason,
            );
            for (final (look, before) in [
              (paint.near, last.near),
              (paint.frame, last.frame),
              (paint.ground(0), last.ground(0)),
            ]) {
              for (final (a, b) in [
                (look.color, before.color),
                (look.land!.second, before.land!.second),
                (look.land!.third, before.land!.third),
                (look.land!.received, before.land!.received),
              ]) {
                for (final (x, y) in [(a.r, b.r), (a.g, b.g), (a.b, b.b)]) {
                  expect(x, closeTo(y, 0.025), reason: reason);
                }
              }
            }
            final (now, before) = (added(paint), added(last));
            for (var i = 0; i < 3; i++) {
              expect(now[i], closeTo(before[i], 0.015), reason: reason);
            }
          }
          last = paint;
        }
      }
    }
  });

  test('all things stand out from the light at every moment of a room', () {
    final limits = open['standOut'] as _Json;
    final items = style['items'] as _Json;
    final things = [
      (
        'glass',
        limits['glass'] as num,
        _hex(((style['glass'] as _Json)['glass'] as _Json)['edgeColour']),
      ),
      for (final MapEntry(:key, :value) in (style['gems'] as _Json).entries)
        (key, limits['gems'] as num, _hex((value as _Json)['colour'])),
      for (final MapEntry(:key, :value) in items.entries)
        (
          key,
          limits[key == 'ball' ? 'ball' : 'powerUps'] as num,
          _hex((value as _Json)['colour']),
        ),
    ];
    expect(things, hasLength(8));
    for (var world = 1; world <= 24; world++) {
      final own = OpenColours.of(world);
      for (var room = 1; room <= 6; room++) {
        for (final paint in changeTo(room, own)) {
          final light = added(paint);
          final behind = [
            paint.large,
            for (final under in [own.ground, own.ground2])
              Color.from(
                alpha: 1,
                red: math.min(1, under.r + light[0]),
                green: math.min(1, under.g + light[1]),
                blue: math.min(1, under.b + light[2]),
              ),
          ];
          for (final (name, limit, colour) in things) {
            for (final under in behind) {
              expect(
                colourDistance(colour, under),
                greaterThanOrEqualTo(limit),
                reason: 'world $world, room $room, $name',
              );
            }
          }
        }
      }
    }
  });
}

/// A landmark or prop in the main light.
Color _dimmed(Color colour) =>
    between(const Color(0xFF000000), colour, OpenPaint.mainSurfaces);

import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

typedef _Json = Map<String, dynamic>;

Color _color(_Json entry, String key, [double opacity = 1]) => Color(
  (opacity * 255).round() << 24 |
      int.parse((entry[key] as String).substring(1), radix: 16),
);

void main() {
  final style =
      jsonDecode(File('tools/assets/style.json').readAsStringSync()) as _Json;
  _Json entry(String group, String name) =>
      (style[group] as _Json)[name] as _Json;

  test('worlds match the style file, with a rim on the right gems', () {
    expect(WorldLook.worldCount, 24);
    for (var world = 1; world <= WorldLook.worldCount; world++) {
      final key = 'w${'$world'.padLeft(2, '0')}';
      final wanted = entry('worlds', key);
      final look = WorldLook.of(world: world, room: 1);
      expect(look.wall.color, _color(wanted, 'main'), reason: key);
      final dark = _color(wanted, 'dark');
      expect(look.wall.shadeColor, dark, reason: key);
      final brightness = (style['fog'] as _Json)['brightness'] as num;
      expect(WorldLook.fogBrightness, brightness);
      expect(look.fog.r, closeTo(dark.r * brightness, 1e-3), reason: key);
      expect(look.fog.g, closeTo(dark.g * brightness, 1e-3), reason: key);
      expect(look.fog.b, closeTo(dark.b * brightness, 1e-3), reason: key);
      // White light with the accent in it.
      final accent = _color(wanted, 'accent');
      expect(
        look.wall.edgeColor.b,
        closeTo(0.15 + 0.85 * accent.b, 1e-3),
        reason: key,
      );
      expect(look.ball.color, ItemLooks.ball.color);
      expect(look.ball.finish, SceneFinish.metal);
      expect(look.ball.mirrorColor, look.wall.color, reason: key);
      for (final kind in GemKind.values) {
        final gem = look.gems[kind.index];
        expect(gem.color, _color(entry('gems', kind.name), 'colour'));
        expect(
          gem.rimWidth > 0,
          (wanted['gemsNeedingRim'] as List).contains(kind.name) ||
              ((style['gemRim'] as _Json)['also'] as _Json)[key] == kind.name,
          reason: '$key ${kind.name}',
        );
        expect(gem.edgeColor, _color(style['gemRim'] as _Json, 'colour'));
      }
    }
  });

  test('glass, ball and power-ups match the style file', () {
    for (final (type, name) in [
      (PaneType.flat, 'glass'),
      (PaneType.thick, 'thick'),
      (PaneType.gap, 'glass'),
    ]) {
      final wanted = entry('glass', name);
      final opacity = (wanted['opacity'] as num).toDouble();
      expect(ItemLooks.glass(type).color, _color(wanted, 'colour', opacity));
      expect(
        ItemLooks.glass(type).edgeColor,
        _color(entry('glass', 'glass'), 'edgeColour'),
      );
    }
    expect(ItemLooks.ball.color, _color(entry('items', 'ball'), 'colour'));
    for (final kind in PowerUpKind.values) {
      expect(
        ItemLooks.powerUps[kind.index].color,
        _color(entry('items', kind.name), 'colour'),
      );
    }
  });

  test('24 rooms of Endless show every world once', () {
    expect({
      for (var room = 1; room <= 24; room++) WorldLook.of(world: 0, room: room),
    }, hasLength(24));
  });

  test('a world after the last looks like the last', () {
    final last = WorldLook.of(world: 24, room: 1);
    expect(WorldLook.of(world: 25, room: 1), same(last));
  });
}

import 'dart:ui' show Color;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Colours that are the same in every world. Copied from
/// `tools/assets/style.json`, like those of [WorldLook]. A test fails if they
/// differ.
abstract final class ItemLooks {
  static const flatGlass = SceneLook(color: Color(0x40E6F7FF), edgeStrength: 1);
  static const thickGlass = SceneLook(
    color: Color(0x66BFE0F2),
    edgeStrength: 1,
  );
  static const ball = SceneLook(color: Color(0xFFD9DDE2));

  /// By the index of the [GemKind].
  static const gemColors = [
    Color(0xFFFFB000),
    Color(0xFF00B37A),
    Color(0xFFFF5FA2),
  ];

  /// By the index of the [PowerUpKind].
  static const powerUps = [
    SceneLook(color: Color(0xFF9AD8FF)),
    SceneLook(color: Color(0xFFFF7043)),
    SceneLook(color: Color(0xFF8C7BFF)),
  ];

  static SceneLook glass(PaneType type) => switch (type) {
    PaneType.flat => flatGlass,
    PaneType.thick => thickGlass,
  };
}

/// The colours of one world.
class WorldLook {
  WorldLook._(int main, int dark, [this.gemNeedingRim])
    : wall = SceneLook(color: Color(main), finish: SceneFinish.wall),
      ball = SceneLook(
        color: ItemLooks.ball.color,
        finish: SceneFinish.metal,
        mirrorColor: Color(main),
      ),
      dark = Color(dark),
      gems = [
        for (final kind in GemKind.values)
          SceneLook(
            color: ItemLooks.gemColors[kind.index],
            finish: SceneFinish.gem,
            rimWidth: kind == gemNeedingRim ? _rimWidth : 0,
          ),
      ];

  /// Chosen by eye. The specs give no width.
  static const _rimWidth = 0.06;

  final SceneLook wall;

  /// [ItemLooks.ball], mirroring this world's walls.
  final SceneLook ball;

  /// Also the colour of the fog.
  final Color dark;

  /// The gem whose colour is too close to the wall's.
  final GemKind? gemNeedingRim;

  /// By the index of the [GemKind].
  final List<SceneLook> gems;

  /// The look of a [world] from 1 to 12, or of a room of Endless, world 0.
  static WorldLook of({required int world, required int room}) {
    // Every 12 rooms of Endless show each world once, in a mixed order.
    final number = world == 0 ? room * 5 % worldCount : world - 1;
    return _all[number];
  }

  static final List<WorldLook> _all = [
    WorldLook._(0xFFA9D3EE, 0xFF35566E),
    WorldLook._(0xFF7FB069, 0xFF23402B, GemKind.jade),
    WorldLook._(0xFF8A5A3C, 0xFF1F1626),
    WorldLook._(0xFF3FA7A3, 0xFF0F3D4C, GemKind.jade),
    WorldLook._(0xFFC8402F, 0xFF1C0F12),
    WorldLook._(0xFF7C5CD6, 0xFF170F35),
    WorldLook._(0xFFDCEFF8, 0xFF46718A),
    WorldLook._(0xFFB98B4B, 0xFF33251A),
    WorldLook._(0xFFC3CAD3, 0xFF2D3340),
    WorldLook._(0xFF5D6B7A, 0xFF14181F),
    WorldLook._(0xFFF07C9B, 0xFF16204A, GemKind.star),
    WorldLook._(0xFFF1D9A0, 0xFF6B4A1E, GemKind.amber),
  ];
}

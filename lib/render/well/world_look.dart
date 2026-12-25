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

  /// It hides the next obstacle, so it does not get clearer with depth.
  static const frostedGlass = SceneLook(
    color: Color(0xD9F2F8FB),
    edgeStrength: 1,
    isFrosted: true,
  );
  static const heartGlass = SceneLook(
    color: Color(0x66FFC2C3),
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
    PaneType.flat ||
    PaneType.gap ||
    PaneType.rotating ||
    PaneType.iris ||
    PaneType.linked => flatGlass,
    PaneType.thick => thickGlass,
    PaneType.frosted => frostedGlass,
    PaneType.heart => heartGlass,
  };
}

/// The colours of one world.
class WorldLook {
  WorldLook._(int main, int dark, int accent, [this.gemNeedingRim])
    : wall = SceneLook(
        color: Color(main),
        finish: SceneFinish.wall,
        shadeColor: Color(dark),
        // White light with a hint of the accent.
        edgeColor: Color.lerp(
          const Color(0xFFFFFFFF),
          Color(accent),
          _accentInLight,
        )!,
      ),
      ball = SceneLook(
        color: ItemLooks.ball.color,
        finish: SceneFinish.metal,
        mirrorColor: Color(main),
      ),
      fog = Color.lerp(const Color(0xFF000000), Color(dark), fogBrightness)!,
      gems = [
        for (final kind in GemKind.values)
          SceneLook(
            color: ItemLooks.gemColors[kind.index],
            finish: SceneFinish.gem,
            rimWidth: kind == gemNeedingRim ? _rimWidth : 0,
          ),
      ];

  /// How bright [fog] is, as a share of the dark colour.
  static const fogBrightness = 0.4;

  /// Chosen by eye.
  static const _accentInLight = 0.85;

  /// Chosen by eye. The specs give no width.
  static const _rimWidth = 0.06;

  final SceneLook wall;

  /// [ItemLooks.ball], mirroring this world's walls.
  final SceneLook ball;

  /// The world's dark colour, but darker still. The middle of the well has this
  /// colour, so that glass and gems stand out in front of it.
  final Color fog;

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
    WorldLook._(0xFFA9D3EE, 0xFF35566E, 0xFFFFD9A0),
    WorldLook._(0xFF7FB069, 0xFF23402B, 0xFFF2E8B6, GemKind.jade),
    WorldLook._(0xFF8A5A3C, 0xFF1F1626, 0xFFFFB347),
    WorldLook._(0xFF3FA7A3, 0xFF0F3D4C, 0xFFF6F1D1, GemKind.jade),
    WorldLook._(0xFFC8402F, 0xFF1C0F12, 0xFFFFC14D),
    WorldLook._(0xFF7C5CD6, 0xFF170F35, 0xFFF7E27C),
    WorldLook._(0xFFDCEFF8, 0xFF46718A, 0xFF7FE3FF),
    WorldLook._(0xFFB98B4B, 0xFF33251A, 0xFFE8E3D5),
    WorldLook._(0xFFC3CAD3, 0xFF2D3340, 0xFFE68AB8),
    WorldLook._(0xFF5D6B7A, 0xFF14181F, 0xFFF4F06B),
    WorldLook._(0xFFF07C9B, 0xFF16204A, 0xFF66F2D5, GemKind.star),
    WorldLook._(0xFFF1D9A0, 0xFF6B4A1E, 0xFFFFFFFF, GemKind.amber),
  ];
}

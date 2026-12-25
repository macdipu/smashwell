import 'dart:ui' show Color;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/world_look.dart';

/// Colours of the things that move, copied from `tools/assets/style.json` like
/// those of [ItemLooks]. A test fails if they differ.
abstract final class ObstacleLooks {
  static const door = SceneLook(color: Color(0xFF717D8B));
  static const rods = SceneLook(color: Color(0xFF95A0AE));
  static const buttonSign = SceneLook(color: Color(0xFFF2F5F8));

  /// The glass ball around the sign. It has no bright edges, because every
  /// slanted face would count as one and the ball would turn white.
  static final buttonGlass = SceneLook(
    color: ItemLooks.flatGlass.color,
    finish: SceneFinish.glass,
  );

  /// The second line on whole thick glass, as white as the edges of glass.
  static final SceneLook thickLine = SceneLook(
    color: ItemLooks.thickGlass.edgeColor,
  );

  /// The dust in wind: pale, but dimmer than glass and balls. The same in every
  /// world, because parts that share a draw call cannot change their look.
  static const dust = SceneLook(color: Color(0xFF8FA3B3));

  /// The lines between linked panes glow like the ring at an opening.
  static SceneLook linkLine(WorldLook world) => openingRing(world);

  /// The ring at the opening of a rotating pane in this world.
  static SceneLook openingRing(WorldLook world) => _rings[world]!;

  /// `gap_ring` in `tools/assets/lib/looks.py` for each world, from world 1 on:
  /// a light of the world that does not look like a gem.
  static const _ringColors = [
    Color(0xFF9BC4E1),
    Color(0xFF50D9B4),
    Color(0xFFE08256),
    Color(0xFF69CEE6),
    Color(0xFFFFCDB9),
    Color(0xFFB89EFF),
    Color(0xFF99C7CD),
    Color(0xFF69D3C6),
    Color(0xFFEDA4CC),
    Color(0xFF92B3CB),
    Color(0xFFDB8EF2),
    Color(0xFFE8ACAD),
  ];

  static final Map<WorldLook, SceneLook> _rings = {
    for (var world = 1; world <= _ringColors.length; world++)
      WorldLook.of(world: world, room: 1): SceneLook(
        color: _ringColors[world - 1],
      ),
  };
}

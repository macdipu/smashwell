import 'dart:ui' show Color;

import 'package:smashwell/render/open_world/endless_world.dart';
import 'package:smashwell/render/open_world/open_colours.dart';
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

  /// The ring at the opening of a gap or rotating pane, and the lines and marks
  /// of linked panes, in each world: a light of it that does not look like a
  /// gem. See [OpenColours.openingRing].
  static SceneLook openingRing({
    required int world,
    required int room,
    int seed = 0,
  }) => world == 0
      ? EndlessWorld.of(seed, room).openingRing
      : _rings[world] ??= SceneLook(color: OpenColours.of(world).openingRing);

  static final Map<int, SceneLook> _rings = {};
}

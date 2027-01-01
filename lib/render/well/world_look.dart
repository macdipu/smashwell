import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:smashwell/render/open_world/endless_world.dart';
import 'package:smashwell/render/open_world/open_colours.dart';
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

  /// The pieces of a broken gem, by the index of its [GemKind]. Without a rim,
  /// because each would cost a draw call: [leavingRim] is drawn around all.
  static const gemPieces = [
    SceneLook(color: Color(0xFFFFB000), finish: SceneFinish.gem),
    SceneLook(color: Color(0xFF00B37A), finish: SceneFinish.gem),
    SceneLook(color: Color(0xFFFF5FA2), finish: SceneFinish.gem),
  ];

  /// What is left of the rim of a gem that broke, for a moment.
  static const leavingRim = SceneLook(
    color: Color(0xFFFFFFFF),
    rimWidth: WorldLook._rimWidth,
    rimOnly: true,
  );

  /// A ball that was thrown during Rain: a dull pearl with a touch of the
  /// violet of Rain, where a paid ball is metal with a dark line. A new colour
  /// alone is not enough, as metal mirrors that of the world. It is the same
  /// in every world.
  static const freeBall = SceneLook(
    color: Color(0xFFF2ECFF),
    nearSideOnly: true,
  );

  /// By the index of the [PowerUpKind].
  static const powerUps = [
    SceneLook(color: Color(0xFF9AD8FF)),
    SceneLook(color: Color(0xFFFF7043)),
    SceneLook(color: Color(0xFF8C7BFF)),
  ];

  static SceneLook glass(PaneType type) => _glassOf(
    type,
    flat: flatGlass,
    thick: thickGlass,
    frosted: frostedGlass,
    heart: heartGlass,
  );

  static SceneLook _glassOf(
    PaneType type, {
    required SceneLook flat,
    required SceneLook thick,
    required SceneLook frosted,
    required SceneLook heart,
  }) => switch (type) {
    PaneType.flat ||
    PaneType.gap ||
    PaneType.rotating ||
    PaneType.iris ||
    PaneType.linked => flat,
    PaneType.thick => thick,
    PaneType.frosted => frosted,
    PaneType.heart => heart,
  };
}

/// The things of play in the turned worlds: `daylight.play` in
/// `tools/assets/style.json`. White edges cannot be seen on snow and dark ones
/// not before firs, so all of them show both.
abstract final class DayLooks {
  static const _rim = RimLines(radius: 3, darkWidth: 0.07, brightWidth: 0.06);
  static const _darkLine = Color(0xFF021824);

  static const _glass = Color(0x388CCBE6);
  static const _thick = Color(0x665FA9CC);
  static const _frosted = Color(0xE6D3E4EC);

  static const flatGlass = SceneLook(
    color: _glass,
    finish: SceneFinish.rimmedGlass,
    shadeColor: _darkLine,
    rim: _rim,
  );
  static const thickGlass = SceneLook(
    color: _thick,
    finish: SceneFinish.rimmedGlass,
    shadeColor: _darkLine,
    rim: _rim,
  );
  static const frostedGlass = SceneLook(
    color: _frosted,
    finish: SceneFinish.rimmedGlass,
    shadeColor: _darkLine,
    rim: _rim,
    isFrosted: true,
  );

  /// The style file has no colour of its own for it by day.
  static final SceneLook heartGlass = SceneLook(
    color: ItemLooks.heartGlass.color,
    finish: SceneFinish.rimmedGlass,
    shadeColor: _darkLine,
    rim: _rim,
  );

  static SceneLook glass(PaneType type) => ItemLooks._glassOf(
    type,
    flat: flatGlass,
    thick: thickGlass,
    frosted: frostedGlass,
    heart: heartGlass,
  );

  /// Loose shards keep their bright edges.
  static const _flatShard = SceneLook(color: _glass, edgeStrength: 1);
  static const _thickShard = SceneLook(color: _thick, edgeStrength: 1);
  static const _frostedShard = SceneLook(
    color: _frosted,
    edgeStrength: 1,
    isFrosted: true,
  );

  static SceneLook shard(PaneType type) => ItemLooks._glassOf(
    type,
    flat: _flatShard,
    thick: _thickShard,
    frosted: _frostedShard,
    heart: ItemLooks.heartGlass,
  );

  static const ball = SceneLook(
    color: Color(0xFFF4F8FC),
    finish: SceneFinish.steel,
    shadeColor: Color(0xFF1B2733),
  );
  static const freeBall = SceneLook(
    color: Color(0xFFF2ECFF),
    finish: SceneFinish.pearl,
    shadeColor: Color(0xFF35208A),
  );

  /// See [ItemLooks.leavingRim].
  static const leavingRim = SceneLook(
    color: Color(0xFFFFFFFF),
    edgeColor: rimColor,
    rimWidth: rimWidth,
    rimOnly: true,
  );

  /// Of all gems and power-ups.
  static const rimColor = Color(0xFF06101A);
  static const rimWidth = 0.04;
}

/// The colours of one world.
class WorldLook {
  WorldLook._({
    required this.wall,
    required this.fog,
    required Color mirror,
    required this.gemNeedingRim,
    required this.powerUps,
  }) : isDay = false,
       ball = SceneLook(
         color: ItemLooks.ball.color,
         finish: SceneFinish.metal,
         mirrorColor: mirror,
       ),
       gems = [
         for (final kind in GemKind.values)
           SceneLook(
             color: ItemLooks.gemColors[kind.index],
             finish: SceneFinish.gem,
             rimWidth: kind == gemNeedingRim ? _rimWidth : 0,
           ),
       ];

  WorldLook._well(int main, int dark, int accent, [GemKind? gemNeedingRim])
    : this.endless((
        main: Color(main),
        dark: Color(dark),
        accent: Color(accent),
        fog: fogBrightness,
      ), gemNeedingRim: gemNeedingRim);

  /// The walled well of an endless world.
  WorldLook.endless(WallColours own, {GemKind? gemNeedingRim})
    : this._(
        wall: SceneLook(
          color: own.main,
          finish: SceneFinish.wall,
          shadeColor: own.dark,
          // White light with a hint of the accent.
          edgeColor: Color.lerp(
            const Color(0xFFFFFFFF),
            own.accent,
            _accentInLight,
          )!,
        ),
        mirror: own.main,
        fog: Color.lerp(const Color(0xFF000000), own.dark, own.fog)!,
        gemNeedingRim: gemNeedingRim,
        powerUps: _powerUpsInWell,
      );

  /// The look of an open world. It has no walls.
  WorldLook.inPlace(OpenColours colours)
    : this._(
        wall: SceneLook(color: colours.ground),
        mirror: Color.lerp(
          colours.haze,
          const Color(0xFFFFFFFF),
          _openMirrorWhite,
        )!,
        fog: colours.haze,
        gemNeedingRim: colours.gemNeedingRim,
        powerUps: ItemLooks.powerUps,
      );

  /// The look of what is in the play zone of a turned world with this haze.
  WorldLook.turned(this.fog)
    : isDay = true,
      wall = SceneLook(color: fog),
      gemNeedingRim = null,
      ball = DayLooks.ball,
      gems = [
        for (final color in ItemLooks.gemColors)
          SceneLook(
            color: color,
            finish: SceneFinish.gem,
            edgeColor: DayLooks.rimColor,
            rimWidth: DayLooks.rimWidth,
          ),
      ],
      powerUps = [
        for (final look in ItemLooks.powerUps)
          SceneLook(
            color: look.color,
            edgeColor: DayLooks.rimColor,
            rimWidth: DayLooks.rimWidth,
          ),
      ];

  /// A [world] from 1 as an open place, for one that has its kit, or an endless
  /// one by its [EndlessWorld.id].
  factory WorldLook.open(int world) => world < 0
      ? EndlessWorld.byId(world).place
      : _open[world] ??= WorldLook.inPlace(OpenColours.of(world));

  /// How bright [fog] is in a designed world, as a share of the dark colour.
  static const fogBrightness = 0.4;

  /// Chosen by eye.
  static const _accentInLight = 0.85;

  /// How far what a ball mirrors in an open world is from its haze to white.
  /// With the haze alone, half of the ball is as dark as what is behind it.
  static const _openMirrorWhite = 0.75;

  /// Chosen by eye. The specs give no width.
  static const _rimWidth = 0.06;

  /// Whether glass, gems and balls look as in [DayLooks].
  final bool isDay;

  /// A pane in its place, whole or not. An iris has no round edge for a line.
  SceneLook glass(PaneType type) => isDay && type != PaneType.iris
      ? DayLooks.glass(type)
      : ItemLooks.glass(type);

  /// A shard that came loose.
  SceneLook shard(PaneType type) =>
      isDay ? DayLooks.shard(type) : ItemLooks.glass(type);

  SceneLook get freeBall => isDay ? DayLooks.freeBall : ItemLooks.freeBall;

  /// What is left for a moment of the rim of a gem that broke, or null if it
  /// had none.
  SceneLook? leavingRim(GemKind kind) => gems[kind.index].rimWidth == 0
      ? null
      : (isDay ? DayLooks.leavingRim : ItemLooks.leavingRim);

  /// Only drawn in a walled well.
  final SceneLook wall;

  /// [ItemLooks.ball], mirroring this world's walls, or the pale haze of an
  /// open world. In a turned world [DayLooks.ball].
  final SceneLook ball;

  /// In a walled well the world's dark colour, but darker still. The middle of
  /// the well has this colour, so that glass and gems stand out in front of it.
  /// In an open world its haze.
  final Color fog;

  /// The gem whose colour is too close to what is behind it. In a turned world
  /// all of them have a rim.
  final GemKind? gemNeedingRim;

  /// By the index of the [GemKind].
  final List<SceneLook> gems;

  /// By the index of the [PowerUpKind].
  final List<SceneLook> powerUps;

  /// Rain is close to the lit walls and to the glass of a well. Without a white
  /// rim it has less than 0.14 there in two worlds and just that in others.
  static final List<SceneLook> _powerUpsInWell = [
    for (final kind in PowerUpKind.values)
      SceneLook(
        color: ItemLooks.powerUps[kind.index].color,
        rimWidth: kind == PowerUpKind.rain ? _rimWidth : 0,
      ),
  ];

  /// How many worlds have a look of their own.
  static int get worldCount => _walled.length;

  /// The walled well of a [world] from 1, or of a [room] of Endless, world 0,
  /// in the run with this [seed]. A world after the last has the look of the
  /// last.
  static WorldLook of({required int world, required int room, int seed = 0}) =>
      world == 0
      ? EndlessWorld.of(seed, room).walls
      : _walled[math.min(world, worldCount) - 1];

  static final Map<int, WorldLook> _open = {};

  static final List<WorldLook> _walled = [
    WorldLook._well(0xFFA9D3EE, 0xFF35566E, 0xFFFFD9A0),
    WorldLook._well(0xFF7FB069, 0xFF23402B, 0xFFF2E8B6, GemKind.jade),
    WorldLook._well(0xFF8A5A3C, 0xFF1F1626, 0xFFFFB347),
    WorldLook._well(0xFF3FA7A3, 0xFF0F3D4C, 0xFFF6F1D1, GemKind.jade),
    WorldLook._well(0xFFC8402F, 0xFF1C0F12, 0xFFFFC14D),
    WorldLook._well(0xFF7C5CD6, 0xFF170F35, 0xFFF7E27C),
    WorldLook._well(0xFFDCEFF8, 0xFF46718A, 0xFF7FE3FF, GemKind.jade),
    WorldLook._well(0xFFB98B4B, 0xFF33251A, 0xFFE8E3D5),
    WorldLook._well(0xFFC3CAD3, 0xFF2D3340, 0xFFE68AB8),
    WorldLook._well(0xFF5D6B7A, 0xFF14181F, 0xFFF4F06B),
    WorldLook._well(0xFFF07C9B, 0xFF16204A, 0xFF66F2D5, GemKind.star),
    WorldLook._well(0xFFF1D9A0, 0xFF6B4A1E, 0xFFFFFFFF, GemKind.amber),
    WorldLook._well(0xFF285CC2, 0xFF12193D, 0xFFFFB797),
    WorldLook._well(0xFFFFC1CE, 0xFF5A3252, 0xFF79E5EB),
    WorldLook._well(0xFF7B8034, 0xFF2E2210, 0xFFFFC0AA, GemKind.jade),
    WorldLook._well(0xFF913474, 0xFF210F2C, 0xFFF3D392),
    WorldLook._well(0xFFE6B700, 0xFF4F2011, 0xFFF6F0CA, GemKind.amber),
    WorldLook._well(0xFF115E77, 0xFF071725, 0xFFF0BC89),
    WorldLook._well(0xFFF87724, 0xFF4B1428, 0xFFA0F0E5, GemKind.amber),
    WorldLook._well(0xFFBF51C7, 0xFF0E2043, 0xFF97FBBB, GemKind.star),
    WorldLook._well(0xFF584A43, 0xFF140E0C, 0xFFFFA571),
    WorldLook._well(0xFFBEA1E8, 0xFF4C2449, 0xFFD1F492),
    WorldLook._well(0xFF007950, 0xFF072018, 0xFFF6C668),
    WorldLook._well(0xFF31CEF7, 0xFF211D50, 0xFFFDDB72),
  ];
}

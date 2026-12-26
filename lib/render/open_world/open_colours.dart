import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:smashwell/render/open_world/colour_maths.dart';
import 'package:smashwell/render/open_world/endless_world.dart';
import 'package:smashwell/render/well/world_look.dart' show ItemLooks;
import 'package:smashwell_core/smashwell_core.dart';

/// The colours of an open world, and the rules by which things that glow show
/// them in play. The numbers are copied from `openWorlds` in
/// `tools/assets/style.json` and the rules from `tools/assets/lib/looks.py`. A
/// test fails if they differ.
class OpenColours {
  const OpenColours(
    this._light,
    this._second,
    this._ground,
    this._ground2,
    this._haze,
  );

  static const _all = [
    OpenColours(0xFFFAC092, 0xFFAED7F5, 0xFF23344A, 0xFF172137, 0xFF1F243F),
    OpenColours(0xFF63E9C4, 0xFFFCC270, 0xFF002826, 0xFF003839, 0xFF001B1C),
    OpenColours(0xFFFFC75A, 0xFFE08256, 0xFF1F1A29, 0xFF3E2815, 0xFF140E1D),
    OpenColours(0xFF7ADFF7, 0xFFC6DFCA, 0xFF132C3A, 0xFF223C45, 0xFF072232),
    OpenColours(0xFFFF824F, 0xFFFED25F, 0xFF150A09, 0xFF291412, 0xFF1F0606),
    OpenColours(0xFFB89EFF, 0xFF8CE9F4, 0xFF0A081B, 0xFF20133C, 0xFF08061B),
    OpenColours(0xFFC2F2F8, 0xFF5AA3EC, 0xFF263B48, 0xFF112B40, 0xFF18313F),
    OpenColours(0xFFE8B36A, 0xFF69D3C6, 0xFF231B13, 0xFF372C1D, 0xFF180F09),
    OpenColours(0xFFFAB0D9, 0xFFD3E8F7, 0xFF1A1220, 0xFF322235, 0xFF1F1725),
    OpenColours(0xFFF5F372, 0xFF92B3CB, 0xFF1F2730, 0xFF2D3A44, 0xFF0E141D),
    OpenColours(0xFFDB8EF2, 0xFF70F1DA, 0xFF0A143A, 0xFF162152, 0xFF091235),
    OpenColours(0xFFFFC2C3, 0xFFF1E4BF, 0xFF240A0D, 0xFF39131B, 0xFF1B050B),
    OpenColours(0xFF68A5FF, 0xFFFFC299, 0xFF222741, 0xFF4C3522, 0xFF1F203E),
    OpenColours(0xFFFFA153, 0xFFFC93AC, 0xFF1F183B, 0xFF302853, 0xFF20133C),
    OpenColours(0xFFCDEE77, 0xFF99C9C5, 0xFF162110, 0xFF2D2D11, 0xFF11241C),
    OpenColours(0xFFFA7090, 0xFFFDD990, 0xFF2B0A1C, 0xFF440F28, 0xFF1E0514),
    OpenColours(0xFFECCD20, 0xFFD09ADD, 0xFF331F0A, 0xFF462D0B, 0xFF35190C),
    OpenColours(0xFF64D1D7, 0xFFF2AB83, 0xFF142A31, 0xFF3C3423, 0xFF021922),
    OpenColours(0xFFFF9B90, 0xFF72D0D0, 0xFF4D1B1E, 0xFF360E24, 0xFF501C2B),
    OpenColours(0xFF7CF5A2, 0xFFE484D0, 0xFF19273A, 0xFF1D373F, 0xFF0A182F),
    OpenColours(0xFFFF645F, 0xFF88D9A5, 0xFF18130E, 0xFF25211A, 0xFF130B08),
    OpenColours(0xFFDBB4FF, 0xFFD6EA83, 0xFF102A1A, 0xFF3D2742, 0xFF301E37),
    OpenColours(0xFF68D7A1, 0xFFDEB870, 0xFF2C160C, 0xFF3C3423, 0xFF051609),
    OpenColours(0xFFF9E596, 0xFF6BCBF7, 0xFF241E4B, 0xFF26365C, 0xFF242454),
  ];

  /// `kitColours` in `style.json`, for the worlds that have a kit.
  static const Map<int, KitColours> kits = {
    2: (
      ground: [Color(0xFF002826), Color(0xFF003839), Color(0xFF004853)],
      near: [Color(0xFF004853), Color(0xFF003839), Color(0xFF564A34)],
    ),
  };

  static int get worldCount => _all.length;

  /// The colours of [world], from 1, or of an endless one by its
  /// [EndlessWorld.id]. Any world after the last designed one has those of the
  /// last.
  static OpenColours of(int world) => world < 0
      ? EndlessWorld.byId(world).colours
      : _all[(world >= 1 && world <= worldCount ? world : worldCount) - 1];

  final int _light;
  final int _second;
  final int _ground;
  final int _ground2;
  final int _haze;

  /// The two lights in full, as on the screens. In play use [shown].
  Color get light => Color(_light);
  Color get second => Color(_second);
  Color get ground => Color(_ground);
  Color get ground2 => Color(_ground2);
  Color get haze => Color(_haze);

  // openWorlds.glow in style.json.
  static const largeLight = 0.5;
  static const smallLight = 0.8;
  static const mostStrength = 0.17;
  static const nearGem = 0.125;
  static const yellowTurn = 22.0;
  static const haloPeak = 0.8;
  static const haloCovered = 0.4;
  static const gapRingWhite = 0.6;

  /// openWorlds.rimBelow in style.json.
  static const rimBelow = 0.2;

  /// A light, no lighter than [most]. Yellow turns towards orange as it gets
  /// darker, because dark yellow looks like dirty olive.
  static Color _lightAt(Color colour, double most) {
    final lab = Oklab.of(colour);
    final darker = math.min(math.max(lab.light - most, 0) / 0.3, 1);
    final gap = Oklab.hueGap(lab.hue, 95);
    final turn = yellowTurn * math.max(0, 1 - gap / 30) * darker;
    return Oklab.polar(
      math.min(lab.light, most),
      math.min(lab.strength, mostStrength),
      lab.hue - turn,
    ).toColor();
  }

  static bool isNearGem(Color light) => ItemLooks.gemColors.any(
    (gem) => colourDistance(_lightAt(light, smallLight), gem) < nearGem,
  );

  /// A light as things that glow show it in play. Large areas are darker than
  /// gems, balls and glass. Small ones are bright, unless their colour is near
  /// that of a gem.
  static Color shown(Color light, {required bool small}) =>
      _lightAt(light, small && !isNearGem(light) ? smallLight : largeLight);

  /// The ring at the opening of a pane, and the lines of linked panes: the
  /// first light that does not look like a gem, or the main light with white.
  Color get openingRing {
    for (final own in [light, second]) {
      if (!isNearGem(own)) return shown(own, small: true);
    }
    return between(
      _lightAt(light, smallLight),
      const Color(0xFFFFFFFF),
      gapRingWhite,
    );
  }

  /// Every colour of a larger area that can be behind a gem, a ball or glass.
  List<Color> get behind {
    // The thing that glows hides the bright middle of its halo.
    const shows = haloPeak * (1 - haloCovered) * (1 - haloCovered);
    int sum(double under, double light) =>
        (math.min(1, under + shows * light) * 255).round();
    // Rounded as in looks.py, so that both come to the same result.
    Color added(Color under, Color light) => Color.fromARGB(
      255,
      sum(under.r, light.r),
      sum(under.g, light.g),
      sum(under.b, light.b),
    );
    return [
      ground,
      ground2,
      haze,
      for (final own in [light, second]) ...[
        shown(own, small: false),
        for (final under in [ground, ground2])
          added(under, shown(own, small: true)),
      ],
    ];
  }

  /// The gem that needs a white rim, because it is nearest to what can be
  /// behind it and too near. Null if none is.
  GemKind? get gemNeedingRim {
    final all = behind;
    double least(GemKind kind) => all
        .map((c) => colourDistance(c, ItemLooks.gemColors[kind.index]))
        .reduce(math.min);
    final kind = GemKind.values.reduce((a, b) => least(b) < least(a) ? b : a);
    return least(kind) < rimBelow ? kind : null;
  }
}

/// The own colours of the models of a kit, for the slots 0, 1 and 2: of the far
/// ground, and of all that is near.
typedef KitColours = ({List<Color> ground, List<Color> near});

/// How a room shows its world. Copied from `openWorlds.rooms` in `style.json`.
class RoomLight {
  const RoomLight._({
    required this.glow,
    required this.second,
    required this.landmarks,
    required this.halos,
    required this.points,
    required this.props,
  });

  static const _all = [
    RoomLight._(
      glow: 0.85,
      second: 0.4,
      landmarks: [1],
      halos: 6,
      points: 32,
      props: 0.75,
    ),
    RoomLight._(
      glow: 0.85,
      second: 0.7,
      landmarks: [1, 2],
      halos: 6,
      points: 32,
      props: 0.75,
    ),
    RoomLight._(
      glow: 1,
      second: 1,
      landmarks: [2],
      halos: 8,
      points: 64,
      props: 1,
    ),
    RoomLight._(
      glow: 0.9,
      second: 0.9,
      landmarks: [1, 3],
      halos: 6,
      points: 32,
      props: 0.75,
    ),
    RoomLight._(
      glow: 0.7,
      second: 0.5,
      landmarks: [1, 2],
      halos: 4,
      points: 24,
      props: 0.5,
    ),
    RoomLight._(
      glow: 0.5,
      second: 1,
      landmarks: [1, 2, 3],
      halos: 4,
      points: 16,
      props: 0.25,
    ),
  ];

  static final List<RoomLight> _endless = [
    for (final room in _all)
      RoomLight._(
        glow: room.glow,
        second: room.second,
        landmarks: const [1, 2, 3],
        halos: room.halos,
        points: room.points,
        props: room.props,
      ),
  ];

  /// Rooms count from 1. A world with more rooms begins again.
  static RoomLight of(int room) => _all[(room - 1) % _all.length];

  /// The same for [room] of Endless, which is a whole world: it takes the light
  /// of the six kinds in turn, and all its landmarks stand in it.
  static RoomLight ofEndless(int room) => _endless[(room - 1) % _all.length];

  /// How strong large areas and halos of the two lights are, from the haze to
  /// their colour in play.
  final double glow;
  final double second;

  /// How far the second light takes the place of the main one, from 0 to 1. It
  /// leads completely when its share is larger by half, as in Test, and
  /// not at all in rooms where the main light has at least the same share.
  double get lead => ((second - glow) / 0.5).clamp(0, 1);

  /// The numbers of the landmarks that stand here.
  final List<int> landmarks;
  final int halos;
  final int points;

  /// The share of the places that have a prop.
  final double props;
}

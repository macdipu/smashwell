import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:smashwell/render/open_world/colour_maths.dart';
import 'package:smashwell/render/open_world/endless_data.dart';
import 'package:smashwell/render/open_world/open_colours.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The colours of the walled well of an endless world.
typedef WallColours = ({Color main, Color dark, Color accent, double fog});

/// Walls end in the fog here, as `WellScene.fogEnd` says.
const wallFogEnd = 64.0;

/// A world after the last designed one, made by a seed. Each room of Endless
/// shows another one.
///
/// It depends on nothing but the seed of the run and the number of the room.
/// The steps are those of `endless_world` and `endless_open` in
/// `tools/assets/lib/looks.py`, with the same random numbers in the same order,
/// and the numbers in [EndlessData] come from `tools/assets/style.json`. If the
/// two ever differ, the Python side is right. A test compares them.
class EndlessWorld {
  EndlessWorld._(
    this.seed,
    this.room,
    this.kits,
    this.wall,
    this.wallTries,
    this.colours,
    this.openTries,
  );

  /// The world in [room], from 1, of a run with this [seed]. The last ones are
  /// kept, so asking again costs nothing.
  factory EndlessWorld.of(int seed, int room) {
    final id = idOf(seed, room);
    if (_kept[id] case final known?) return known;
    if (_kept.length == _mostKept) _kept.remove(_kept.keys.first);
    return _kept[id] = EndlessWorld._make(seed, room);
  }

  /// The world as it is if none of [tries] colours stands out, with 0 for
  /// none at all. No known seed uses up the usual number.
  @visibleForTesting
  factory EndlessWorld.withTries(int seed, int room, int tries) =>
      EndlessWorld._make(seed, room, tries: tries);

  factory EndlessWorld._make(
    int seed,
    int room, {
    int tries = EndlessData.tries,
  }) {
    final number = room - 1;
    final (:turn, band: firstBand, kit: _, step: _) = _runOf(seed);
    final firstHue =
        Oklab.of(WorldLook.of(world: _worlds, room: 1).wall.color).hue + turn;

    final luck = SeededRandom(seed, stream: EndlessData.worldStream + number);
    final band =
        EndlessData.bands[(firstBand + number) % EndlessData.bands.length];
    final kits = _chooseKits(luck, kitOf(seed, room));
    final (wall, wallTries) = _wallColours(
      luck,
      firstHue + EndlessData.hueStep * number,
      band,
      tries,
    );
    final (colours, openTries) = _openColours(seed, number, kits.kit, tries);
    return EndlessWorld._(
      seed,
      room,
      kits,
      wall,
      wallTries,
      colours,
      openTries,
    );
  }

  /// The world with this [id].
  factory EndlessWorld.byId(int id) =>
      _kept[id] ?? EndlessWorld.of(-id ~/ _rooms, -id % _rooms);

  /// What all worlds of a run share: how far the first hue is from that of the
  /// last designed world, the first band, the first kit and the steps from kit
  /// to kit.
  static ({double turn, int band, int step, int kit}) _runOf(int seed) {
    final run = SeededRandom(seed, stream: EndlessData.runStream);
    const last = EndlessData.hueFromLastWorld;
    // In this order, because each takes the next random number.
    return (
      turn: run.between((last, 360 - last)),
      band: run.nextInt(EndlessData.bands.length),
      step: run.pick(EndlessData.kitSteps),
      // Never the kit of the last designed world first.
      kit: run.nextInt(_worlds - 1),
    );
  }

  /// The [EndlessKits.kit] of a world, without working out the rest of it. So
  /// this may be asked in every frame.
  static int kitOf(int seed, int room) {
    final (turn: _, band: _, :step, :kit) = _runOf(seed);
    return 1 + (kit + step * (room - 1)) % _worlds;
  }

  /// More than a run and the screens need at once.
  static const _mostKept = 8;
  static final Map<int, EndlessWorld> _kept = {};

  /// Rooms that an id can tell apart. They last for a year.
  static const int _rooms = 1 << 20;

  /// The number of this world among all that are drawn. Designed worlds count
  /// from 1, so those of all seeds are below 0.
  static int idOf(int seed, int room) {
    RangeError.checkValueInInterval(room, 1, _rooms - 1, 'room');
    return -(seed * _rooms + room);
  }

  /// Works out a world that will be needed, so that no frame has to at the
  /// border. Gives false if it was there already.
  static bool prepare(int seed, int room) {
    if (_kept.containsKey(idOf(seed, room))) return false;
    EndlessWorld.of(seed, room)
      ..walls
      ..place
      ..openingRing;
    return true;
  }

  final int seed;
  final int room;
  int get id => idOf(seed, room);

  /// The word for its light, one of [EndlessData.lightNames]. The translation
  /// file has a name for it together with that of the kit. It is the light of
  /// the open place and of the screens, also while this is a walled well.
  String get lightName {
    const names = EndlessData.lightNames;
    final from = (Oklab.of(colours.light).hue - EndlessData.nameHueStart) % 360;
    return names[from * names.length ~/ 360];
  }

  /// Where its things come from.
  final EndlessKits kits;

  /// Null if no try passed. Then it has those of the well of its kit. No test
  /// has met one.
  final WallColours? wall;
  final OpenColours colours;

  /// How many colours were tried, for tests.
  final int wallTries;
  final int openTries;

  /// The look while it is a walled well.
  late final WorldLook walls = switch (wall) {
    final wall? => WorldLook.endless(wall, gemNeedingRim: _gemNearWalls(wall)),
    null => WorldLook.of(world: kits.kit, room: 1),
  };

  /// The look as an open place.
  late final WorldLook place = WorldLook.inPlace(colours);

  late final SceneLook openingRing = SceneLook(color: colours.openingRing);

  static const int _worlds = EndlessData.worldCount;

  static EndlessKits _chooseKits(SeededRandom luck, int kit) {
    final family = EndlessData.families[kit - 1];
    final guest = luck.pick([
      for (var other = 1; other <= _worlds; other++)
        if (other != kit && EndlessData.families[other - 1] == family) other,
    ]);
    final hasGuest = luck.nextInt(100) < EndlessData.guestPercent;
    // The wall that the plan for walled wells took from the guest.
    luck.nextInt(4);
    final third = luck.pick([
      for (var other = 1; other <= _worlds; other++)
        if (other != kit && other != guest) other,
    ]);
    return EndlessKits(
      kit: kit,
      landmarkKit: hasGuest ? guest : null,
      props: [
        for (final from in [kit, guest, third])
          (kit: from, prop: 1 + luck.nextInt(3)),
      ],
    );
  }

  static (WallColours?, int) _wallColours(
    SeededRandom luck,
    double middle,
    EndlessBand band,
    int most,
  ) {
    for (var tries = 1; tries <= most; tries++) {
      final hue = (middle + _jitter(luck)) % 360;
      var light = luck.between(band.light);
      for (final zone in EndlessData.zones) {
        if (Oklab.hueGap(hue, zone.hue) < zone.within) {
          light = math.min(math.max(light, zone.least), zone.most);
        }
      }
      final main = _colour(light, luck.between(band.strength), hue);
      final towards = (EndlessData.darkHue - hue + 180) % 360 - 180;
      final dark = _colour(
        luck.between(band.darkLight),
        luck.between(EndlessData.darkStrength),
        hue + towards * luck.pick(EndlessData.darkTurns),
      );
      final accent = _colour(
        luck.between(EndlessData.accentLight),
        luck.between(EndlessData.accentStrength),
        hue + luck.pick(EndlessData.accentTurns),
      );
      final fog =
          (luck.between(EndlessData.fogBrightness) * 100).roundToDouble() / 100;
      final wall = (main: main, dark: dark, accent: accent, fog: fog);
      if (_nearMain(main).length <= 1 &&
          colourDistance(main, accent) >= EndlessData.accentFromMain &&
          _standsOutFromWalls(wall)) {
        return (wall, tries);
      }
    }
    return (null, most);
  }

  static (OpenColours, int) _openColours(
    int seed,
    int number,
    int kit,
    int most,
  ) {
    const last = EndlessData.hueFromLastWorld;
    final first =
        Oklab.of(OpenColours.of(_worlds).light).hue +
        SeededRandom(
          seed,
          stream: EndlessData.runStream + 2,
        ).between((last, 360 - last));
    final luck = SeededRandom(
      seed,
      stream: EndlessData.worldStream + 100000 + number,
    );
    for (var tries = 1; tries <= most; tries++) {
      final hue = (first + EndlessData.hueStep * number + _jitter(luck)) % 360;
      final light = _colour(
        luck.between(EndlessData.light),
        luck.between(EndlessData.strength),
        hue,
      );
      final second = _colour(
        luck.between(EndlessData.secondLight),
        luck.between(EndlessData.secondStrength),
        hue + luck.pick(EndlessData.secondTurns),
      );
      final level = luck.between(EndlessData.groundLight);
      final turned = hue + luck.pick(EndlessData.groundTurns);
      final tint = luck.between(EndlessData.groundStrength);
      final colours = OpenColours(
        light.toARGB32(),
        second.toARGB32(),
        _colour(level, tint, turned).toARGB32(),
        _colour(level + EndlessData.groundStep, tint, turned + 25).toARGB32(),
        _colour(
          luck.between(EndlessData.hazeLight),
          luck.between(EndlessData.hazeStrength),
          turned,
        ).toARGB32(),
      );
      if (_standsOut(colours)) return (colours, tries);
    }
    return (OpenColours.of(kit), most);
  }

  static double _jitter(SeededRandom luck) =>
      luck.between((-EndlessData.hueJitter, EndlessData.hueJitter));

  static Color _colour(double light, double strength, double hue) =>
      Oklab.polar(light, strength, hue).toColor();

  static final Oklab _glass = Oklab.of(ItemLooks.flatGlass.edgeColor);
  static final Oklab _ball = Oklab.of(ItemLooks.ball.color);
  static final List<Oklab> _gems = [
    for (final color in ItemLooks.gemColors) Oklab.of(color),
  ];
  static final List<Oklab> _powerUps = [
    for (final look in ItemLooks.powerUps) Oklab.of(look.color),
  ];

  static double _least(Oklab thing, List<Oklab> behind) {
    var least = double.infinity;
    for (final other in behind) {
      least = math.min(least, thing.distanceTo(other));
    }
    return least;
  }

  static bool _standsOut(OpenColours colours) {
    bool clear(EndlessLimits limits, List<Color> behind) {
      final all = behind.map(Oklab.of).toList();
      return _least(_glass, all) >= limits.glass &&
          _gems.every((gem) => _least(gem, all) >= limits.gems) &&
          _least(_ball, all) >= limits.ball &&
          _powerUps.every((item) => _least(item, all) >= limits.powerUps);
    }

    return clear(EndlessData.standOut, colours.behind) &&
        clear(EndlessData.standOutSmall, [
          for (final light in [colours.light, colours.second])
            OpenColours.shown(light, small: true),
        ]);
  }

  static List<GemKind> _nearMain(Color main) {
    final lab = Oklab.of(main);
    return [
      for (final kind in GemKind.values)
        if (_gems[kind.index].distanceTo(lab) < EndlessData.rimBelow) kind,
    ];
  }

  /// The walls as the game shows them, near and far, in the light and away from
  /// it.
  static List<Oklab> _wallsSeen(WallColours wall) => [
    for (final away in const [6.0, 20.0, 40.0])
      for (final wrap in const [1.0, 0.7, 0.4])
        Oklab.of(_wallSeen(wall, away, wrap)),
  ];

  static bool _standsOutFromWalls(WallColours wall) {
    final seen = _wallsSeen(wall);
    const limits = EndlessData.standOutInWell;
    return _least(_glass, seen) >= limits.glass &&
        _gems.every((gem) => _least(gem, seen) >= limits.gems) &&
        _least(_ball, seen) >= limits.ball;
  }

  /// The one gem with a white rim, by `gemRim` in the style file: one near the
  /// walls as the game shows them (`also`), or else near the main colour. If
  /// both are there, the first needs it more: walls are darker than the main
  /// colour.
  static GemKind? _gemNearWalls(WallColours wall) {
    final seen = _wallsSeen(wall);
    double least(GemKind kind) => _least(_gems[kind.index], seen);
    final kind = GemKind.values.reduce((a, b) => least(b) < least(a) ? b : a);
    return least(kind) < EndlessData.rimBelow
        ? kind
        : _nearMain(wall.main).firstOrNull;
  }

  /// `wall_seen` in `tools/assets/lib/colours.py`: a wall as the shader shows
  /// it, without the shine on edges. [wrap] is 1 where it faces the light.
  static Color _wallSeen(WallColours wall, double away, double wrap) {
    final share = 1 - math.min(away / wallFogEnd, 1);
    final near = share * share;
    double shown(double main, double dark) =>
        (dark + (main - dark) * 0.85 * wrap * wrap) * 0.8;
    final (:main, :dark, accent: _, :fog) = wall;
    final (r, g, b) = (
      shown(main.r, dark.r),
      shown(main.g, dark.g),
      shown(main.b, dark.b),
    );
    final grey = (r + g + b) * 0.333;
    int seen(double v, double dark) {
      final far = fog * dark;
      final value = far + (v + (v - grey) * 0.35 * near - far) * near;
      return (value.clamp(0, 1) * 255).round();
    }

    return Color.fromARGB(
      255,
      seen(r, dark.r),
      seen(g, dark.g),
      seen(b, dark.b),
    );
  }
}

/// Which kits an endless world takes its things from, by their world.
class EndlessKits {
  EndlessKits({
    required this.kit,
    required this.landmarkKit,
    required this.props,
  });

  /// Gives the ground, what glows, the frame, the first two landmarks and the
  /// buttons.
  final int kit;

  /// Gives the third landmark. Null if that is of [kit] too.
  final int? landmarkKit;

  final List<({int kit, int prop})> props;

  /// All of them.
  late final Set<int> all = {
    kit,
    ?landmarkKit,
    for (final prop in props) prop.kit,
  };
}

extension on SeededRandom {
  double between((double, double) range) =>
      range.$1 + (range.$2 - range.$1) * nextDouble();

  T pick<T>(List<T> values) => values[nextInt(values.length)];
}

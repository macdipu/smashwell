import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:smashwell/render/open_world/kit.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/turned_world/turned_place.dart';
import 'package:smashwell/render/turned_world/turned_style.dart';

/// The colours that the corners of a model choose from: see [LandColours].
typedef LandPaint = ({Color first, Color second, Color third, Color glow});

/// A row of mountains, by the name of its model.
typedef BackdropPlan = ({String model, double leastHaze, double sway});

/// What `wNN_place.json` says. "Land of the turned world" in `docs/assets.md`
/// has the format.
class TurnedPlan {
  TurnedPlan._({
    required this.grounds,
    required this.holders,
    required this.sunlight,
    required this.shade,
    required this.paints,
    required this.backdrops,
    required this.pieces,
  });

  factory TurnedPlan.parse(String json) {
    final file = jsonDecode(json) as Map<String, dynamic>;
    int count(String key, int most) => switch (file[key]) {
      final int value when value >= 1 && value <= most => value,
      final other => throw FormatException('$key must be 1 to $most: $other'),
    };
    List<Map<String, dynamic>> list(String key) =>
        (file[key] as List<dynamic>).cast<Map<String, dynamic>>();
    double number(Map<String, dynamic> of, String key) {
      final value = (of[key] as num).toDouble();
      if (!value.isFinite) throw FormatException('$key is $value');
      return value;
    }

    final light = file['light'] as Map<String, dynamic>;
    final plan = TurnedPlan._(
      grounds: count('grounds', 9),
      holders: count('holders', 9),
      sunlight: _colour(light['sunlight']),
      shade: _colour(light['shade']),
      paints: {
        for (final MapEntry(:key, :value)
            in (file['paints'] as Map<String, dynamic>).entries)
          key: switch ((value as List<dynamic>).map(_colour).toList()) {
            [final first, final second, final third, final glow] => (
              first: first,
              second: second,
              third: third,
              glow: glow,
            ),
            _ => throw FormatException('$key needs four colours'),
          },
      },
      backdrops: [
        for (final own in list('backdrops'))
          (
            model: own['model'] as String,
            leastHaze: number(own, 'leastHaze'),
            sway: number(own, 'sway'),
          ),
      ],
      pieces: [
        for (final own in list('pieces'))
          TurnedPiece(
            own['model'] as String,
            copies: own['copies'] as int,
            metresApart: number(own, 'metresApart'),
            from: number(own, 'from'),
            to: number(own, 'to'),
            smallest: number(own, 'smallest'),
            largest: number(own, 'largest'),
            sink: number(own, 'sink'),
            room: number(own, 'room'),
            turns: own['turns'] as bool,
          ),
      ],
    );
    for (final name in plan.models) {
      if (!plan.paints.containsKey(paintOf(name))) {
        throw FormatException('No paint for $name');
      }
    }
    for (final piece in plan.pieces) {
      if (piece.copies < 3 || piece.copies > 32) {
        throw FormatException('${piece.model} has ${piece.copies} copies');
      }
    }
    return plan;
  }

  static Color _colour(Object? text) =>
      Color(0xFF000000 | int.parse((text! as String).substring(1), radix: 16));

  static String _two(int number) => '$number'.padLeft(2, '0');

  /// All grounds share their colours, and so do all holders.
  static String paintOf(String model) => switch (model.split('_').first) {
    final kind && ('ground' || 'hold') => kind,
    _ => model,
  };

  /// How many files `ground_NN` and `hold_NN` there are, counted from 1.
  final int grounds;
  final int holders;

  /// See [Daylight].
  final Color sunlight;
  final Color shade;

  /// By [paintOf].
  final Map<String, LandPaint> paints;
  final List<BackdropPlan> backdrops;
  final List<TurnedPiece> pieces;

  /// The models of the kit, in the order of [TurnedKit.all].
  List<String> get models => [
    for (var i = 1; i <= grounds; i++) 'ground_${_two(i)}',
    for (final (:model, leastHaze: _, sway: _) in backdrops) model,
    for (final piece in pieces) piece.model,
    for (var i = 1; i <= holders; i++) 'hold_${_two(i)}',
  ];
}

/// The models of one place of the turned world, ready to be drawn. Lengths are
/// metres. In all of them y is up and -z is ahead.
class TurnedKit implements WorldKit {
  TurnedKit(this.world, this.style, this.plan, this.all)
    : assert(all.length == plan.models.length, 'one for each name') {
    var next = 0;
    List<SceneModel> take(int count) => all.sublist(next, next += count);
    grounds = take(plan.grounds);
    backdrops = take(plan.backdrops.length);
    pieces = take(plan.pieces.length);
    gates = take(plan.holders);
    for (final piece in plan.pieces) {
      if (piece.reach < style.hazeEnd) {
        throw FormatException(
          'New copies of ${piece.model} would appear in front of the haze',
        );
      }
    }
  }

  /// From the near to the far end of a piece of ground.
  static const groundMetres = 80.0;

  @override
  final int world;
  final TurnedStyle style;
  final TurnedPlan plan;

  /// Every model once, in the order of [TurnedPlan.models].
  @override
  final List<SceneModel> all;

  /// Pieces of ground of [groundMetres], all as wide. The origin is in the
  /// middle, straight below the flight, and y 0 is the usual height of the
  /// ground. They lie along the flight, at any slope. Their near and far ends
  /// are all the same line, which also looks the same from both sides, so each
  /// fits each, and half a turn is fine too.
  late final List<SceneModel> grounds;

  /// Mountains so far away that they never come closer. Their origin is the eye
  /// and y 0 the horizon.
  late final List<SceneModel> backdrops;

  /// What stands on the ground, one for each of [TurnedPlan.pieces].
  late final List<SceneModel> pieces;

  /// What holds a pane. The origin is the middle of the pane, which lies in the
  /// plane of x and y. One pane after the other has the next of these. Doors
  /// and rods always have the first.
  late final List<SceneModel> gates;

  /// So many of each gate share a draw call. Only those in use are drawn.
  static const gatesTogether = 8;

  @override
  int copiesOf(SceneModel model) {
    final piece = pieces.indexOf(model);
    if (piece >= 0) return plan.pieces[piece].copies;
    return gates.contains(model) ? gatesTogether : 1;
  }

  Daylight get daylight => Daylight(
    slope: style.slope,
    sunHeight: style.sunHeightDegrees * math.pi / 180,
    sunTurn: style.sunTurnDegrees * math.pi / 180,
    sunlight: plan.sunlight,
    shade: plan.shade,
    hazeEnd: style.hazeEnd,
    calm: style.calm,
  );

  SceneLook get skyLook => SceneLook(
    color: style.skyTop,
    finish: SceneFinish.sky,
    land: LandColours(
      second: style.skyMiddle,
      third: style.skyHorizon,
      glow: style.haze,
      received: const Color(0xFF000000),
    ),
  );

  /// The look of a model. A backdrop has [leastHaze] over its highest parts,
  /// and everything else gets more haze with its distance.
  SceneLook lookOf(String model, {double? leastHaze}) {
    final paint = plan.paints[TurnedPlan.paintOf(model)]!;
    return SceneLook(
      color: paint.first,
      finish: SceneFinish.scenery,
      land: LandColours(
        second: paint.second,
        third: paint.third,
        glow: paint.glow,
        received: const Color(0xFF000000),
        hazeShare: leastHaze,
      ),
    );
  }
}

/// One kind of thing on the ground, and where it stands. Its origin is its
/// foot. Those that need the most room come first in a kit: a later kind leaves
/// their places free.
class TurnedPiece {
  const TurnedPiece(
    this.model, {
    required this.copies,
    required this.metresApart,
    required this.from,
    required this.to,
    required this.smallest,
    required this.largest,
    required this.sink,
    required this.room,
    required this.turns,
  });

  /// The name of its model.
  final String model;

  /// How many share the one draw call of this kind, up to 32.
  final int copies;

  /// From one to the next along the way. All [copies] together must reach
  /// further than the haze, or new ones appear at once: see [reach].
  final double metresApart;

  /// How near a new one can appear.
  double get reach => (copies - 2) * metresApart - TurnedPlace.behind;

  /// How far to the side its middle is, at least and at most. It goes further
  /// out where it would come too close to the flight.
  final double from;
  final double to;

  /// Its size, where 1 is that of the model.
  final double smallest;
  final double largest;

  /// How deep its foot is in the ground.
  final double sink;

  /// Later kinds keep this far away from its middle.
  final double room;

  /// Whether it is turned any way, or only a little to one side.
  final bool turns;
}

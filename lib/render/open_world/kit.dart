import 'dart:convert';
import 'dart:math' as math;

import 'package:smashwell/render/scene_renderer.dart';

/// Light that a model of a kit throws around itself: the middle of the disc in
/// metres from the model's origin, with y up, and its radius.
typedef KitHalo = ({double x, double y, double z, double radius});

/// What `wNN_kit.json` says. "Kits of open worlds" in `docs/architecture.md`
/// has the format.
class KitPlan {
  KitPlan._({
    required this.landmarks,
    required this.props,
    required this.goesOn,
    required this.halos,
  });

  factory KitPlan.parse(String json) {
    final file = jsonDecode(json);
    if (file is! Map<String, dynamic>) throw const FormatException('No object');
    int count(String key) {
      final value = file[key];
      if (value is! int || value < 1 || value > 9) {
        throw FormatException('$key must be 1 to 9, not $value');
      }
      return value;
    }

    final landmarks = count('landmarks');
    final props = count('props');
    final goesOn = (file['goesOn'] as List<dynamic>).cast<int>();
    for (final number in goesOn) {
      if (number < 1 || number > landmarks) {
        throw FormatException('goesOn names landmark $number of $landmarks');
      }
    }
    final names = {
      for (var i = 1; i <= landmarks; i++) markName(i),
      for (var i = 1; i <= props; i++) thingName(i),
    };
    double number(Map<String, dynamic> halo, String key) =>
        (halo[key] as num).toDouble();
    final halos = <String, List<KitHalo>>{};
    for (final MapEntry(:key, :value)
        in (file['halos'] as Map<String, dynamic>).entries) {
      if (!names.contains(key)) throw FormatException('No model $key');
      halos[key] = [
        for (final halo
            in (value as List<dynamic>).cast<Map<String, dynamic>>())
          (
            x: number(halo, 'x'),
            y: number(halo, 'y'),
            z: number(halo, 'z'),
            radius: number(halo, 'radius'),
          ),
      ];
      if (halos[key]!.any((halo) => halo.radius <= 0)) {
        throw FormatException('A halo of $key has no radius');
      }
    }
    return KitPlan._(
      landmarks: landmarks,
      props: props,
      goesOn: List.unmodifiable(goesOn),
      halos: halos,
    );
  }

  static String _two(int number) => '$number'.padLeft(2, '0');
  static String markName(int number) => 'mark_${_two(number)}';
  static String thingName(int number) => 'thing_${_two(number)}';

  /// The name of a file of [world], as in `w02_mark_01.glb`.
  static String fileName(int world, String rest) => 'w${_two(world)}_$rest';

  /// How many files `mark_NN` and `thing_NN` there are, counted from 1.
  final int landmarks;
  final int props;

  /// The landmarks whose pieces of 24 m stand on each other, such as stems.
  final List<int> goesOn;

  /// By `mark_NN` or `thing_NN`.
  final Map<String, List<KitHalo>> halos;

  /// The models of the kit, in the order of [OpenKit.all].
  List<String> get models => [
    'ground_01',
    'frame_01',
    for (var i = 1; i <= landmarks; i++) markName(i),
    for (var i = 1; i <= props; i++) thingName(i),
  ];
}

/// A model of a kit that stands somewhere, with the light around it.
class KitPiece {
  KitPiece(this.model, this.halos);

  final SceneModel model;
  final List<KitHalo> halos;

  final Map<double, double> _standOffs = {};

  /// How far from the axis its origin must be if it is turned by [turn]: see
  /// `SceneModel.standOff`. Give it one of a few turns, because it is kept.
  double standOff(double turn) =>
      _standOffs[turn] ??= model.standOff(turn: turn, free: freeMetres);

  /// Works out [standOff] for the eight turns that single pieces have, so that
  /// no frame of the run has to do it for many at once.
  void measure() {
    for (var turn = 0; turn < turns; turn++) {
      standOff(turnOf(turn));
    }
  }

  static const turns = 8;
  static double turnOf(int number) => number * math.pi / 4;

  /// Nothing that stands around the play zone is nearer to its middle. The rim
  /// of a rotating pane swings out to 3.45 m and the blades of an iris to 3.49.
  static const freeMetres = 4.0;
}

/// The kit of one open world, ready to be drawn.
class OpenKit {
  OpenKit(this.world, this.plan, this.all)
    : assert(all.length == plan.models.length, 'one for each name'),
      ground = all[0],
      frame = all[1],
      marks = [
        for (var i = 1; i <= plan.landmarks; i++)
          KitPiece(all[1 + i], plan.halos[KitPlan.markName(i)] ?? const []),
      ],
      things = [
        for (var i = 1; i <= plan.props; i++)
          KitPiece(
            all[1 + plan.landmarks + i],
            plan.halos[KitPlan.thingName(i)] ?? const [],
          ),
      ];

  final int world;
  final KitPlan plan;

  /// Every model once, in the order of [KitPlan.models].
  final List<SceneModel> all;
  final SceneModel ground;
  final SceneModel frame;

  /// The piece that shows this model of [all], if it is a landmark or prop.
  KitPiece? pieceAt(int index) => index < 2
      ? null
      : index < 2 + marks.length
      ? marks[index - 2]
      : things[index - 2 - marks.length];

  /// Landmark n is at n - 1.
  final List<KitPiece> marks;
  final List<KitPiece> things;
}

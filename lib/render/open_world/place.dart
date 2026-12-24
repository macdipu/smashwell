import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:smashwell/render/open_world/mesh_maker.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart' show GemKind;

/// One model of a kit in its colours.
typedef Piece = ({SceneModel model, SceneLook look});

/// Something tall that goes on through the whole world, such as a trunk.
class Column {
  const Column(this.x, this.z);

  final double x;
  final double z;
}

/// Pieces that stand alone, one about every few metres of depth: see
/// [Place.spacings].
class Scatter {
  const Scatter({
    required this.pieces,
    required this.least,
    required this.most,
    this.halos = const [],
  });

  final List<Piece> pieces;

  /// The light around each of [pieces], or empty.
  final List<Piece> halos;

  /// How far the middle of a piece is from the middle of the shaft. The view
  /// is narrow, so sideways the pieces are closer than this.
  final double least;
  final double most;
}

/// The colours and stand-in models of one open world.
class Place {
  Place({
    required this.haze,
    required this.look,
    required this.ground,
    required this.ring,
    required this.scatters,
    this.columns = const [],
    this.sections = const [],
    this.motes = const [],
    this.ringHalo,
    this.contour = const Color(0xFF000000),
    this.contourStrength = 0,
  });

  /// What everything turns into with distance, and the middle of the view.
  final Color haze;

  /// For the ball and the gems. The ball mirrors its main colour, which must be
  /// dark in a bright place, or half of the ball looks like what is behind it.
  final WorldLook look;
  final Piece ground;
  final Piece ring;

  /// The light around [ring].
  final Piece? ringHalo;
  final List<Column> columns;

  /// Pieces of a column, [sectionMetres] high.
  final List<Piece> sections;
  final List<Scatter> scatters;

  /// Small lights around the shaft, [motesMetres] high.
  final List<Piece> motes;
  final Color contour;
  final double contourStrength;

  static const sectionMetres = 24.0;
  static const motesMetres = 8.0;

  /// Metres of depth for each piece of the layers of [scatters]: land, things
  /// in the air, and small things close to the shaft.
  static const List<double> spacings = [6, 13, 8];

  static const names = ['forest', 'paper', 'ember', 'night', 'glow', 'dim'];

  static final List<Place Function(MeshRenderer)> all = [
    _forest,
    _paper,
    _ember,
    _night,
    _glow,
    (renderer) => _glow(renderer, dim: true),
  ];
}

SceneLook _land(int main, int second, int third) => SceneLook(
  color: Color(main),
  finish: SceneFinish.land,
  shadeColor: Color(second),
  edgeColor: Color(third),
);

/// [clear] is how much of its own colour shows at the edge of the view.
SceneLook _ground(int main, int second, int third, double clear) => SceneLook(
  color: Color(main),
  finish: SceneFinish.land,
  shadeColor: Color(second),
  edgeColor: Color(third),
  edgeStrength: clear,
);

// --- Models ----------------------------------------------------------------

/// A disc 660 m wide. Its cells grow with the distance from the middle, so
/// that it has the same detail on the screen however near it is.
MeshMaker _groundMesh(
  int seed,
  ({Paint paint, double high}) Function(double x, double z) at, {
  int bumps = 0,
  Paint bumpPaint = Paint.second,
  double bumpHigh = 1,
  int bumpSides = 5,
  Paint onlyOn = Paint.second,
}) {
  final mesh = MeshMaker(seed);
  const rings = 20;
  const sides = 38;
  const inner = 9.0;
  const outer = 335.0;
  final grow = math.pow(outer / inner, 1 / (rings - 1)).toDouble();
  final rows = <List<Spot>>[];
  for (var r = 0; r < rings; r++) {
    rows.add([
      for (var i = 0; i < sides; i++)
        () {
          final far = inner * math.pow(grow, r + mesh.between(-0.3, 0.3));
          final angle =
              (i + r % 2 * 0.5 + mesh.between(-0.25, 0.25)) *
              2 *
              math.pi /
              sides;
          final (x, z) = (far * math.cos(angle), far * math.sin(angle));
          return spot(x, at(x, z).high, z);
        }(),
    ]);
  }
  void cell(Spot a, Spot b, Spot c) {
    final (x, z) = ((a.x + b.x + c.x) / 3, (a.z + b.z + c.z) / 3);
    mesh.face(a, b, c, paint: at(x, z).paint, open: mesh.between(0.82, 1));
  }

  for (var i = 0; i < sides; i++) {
    cell(spot(0, at(0, 0).high, 0), rows[0][(i + 1) % sides], rows[0][i]);
  }
  for (var r = 0; r + 1 < rings; r++) {
    for (var i = 0; i < sides; i++) {
      final j = (i + 1) % sides;
      final (p, q) = (rows[r][i], rows[r][j]);
      final (s, t) = (rows[r + 1][i], rows[r + 1][j]);
      if (r.isEven) {
        cell(p, q, s);
        cell(q, t, s);
      } else {
        cell(p, t, s);
        cell(p, q, t);
      }
    }
  }
  for (var i = 0; i < bumps; i++) {
    final far = 14 * math.pow(20, mesh.next()).toDouble();
    final angle = mesh.next() * 2 * math.pi;
    final (x, z) = (far * math.cos(angle), far * math.sin(angle));
    final here = at(x, z);
    if (here.paint != onlyOn) continue;
    final wide = far * mesh.between(0.035, 0.07);
    mesh.lump(
      spot(x, here.high, z),
      wide,
      high: wide * bumpHigh,
      sides: bumpSides,
      rows: 2,
      from: 0,
      smooth: false,
      paint: bumpPaint,
      low: 0.6,
    );
  }
  return mesh;
}

double _waves(double x, double z, double size, double shift) =>
    math.sin(x / size + shift) * math.cos(z / size * 1.3 - shift) +
    0.5 * math.sin((x + z) / size * 1.9 + 2 * shift);

/// Holds a pane: a band around its rim, and arms that go away from it.
MeshMaker _ring({
  required int sides,
  required double wide,
  required double high,
  required void Function(MeshMaker mesh) arms,
  Paint Function(int side)? paint,
  double wave = 0,
  // Just outside the glass and below its edge, so that its bright line shows.
  double inner = 3.005,
  double x = 0,
}) {
  final mesh = MeshMaker(5);
  Spot at(double radius, double y, int i) {
    final angle = i * 2 * math.pi / sides;
    return spot(
      x + radius * math.cos(angle),
      y - 0.12,
      radius * math.sin(angle),
    );
  }

  for (var i = 0; i < sides; i++) {
    final own = paint?.call(i) ?? Paint.main;
    double reach(int k) => inner + wide * (k.isEven ? 1 : 1 - wave);
    final (a, b) = (reach(i), reach(i + 1));
    final (p, q) = (at(inner, high * 0.45, i), at(inner, high * 0.45, i + 1));
    final (s, t) = (
      at((inner + a) / 2, high, i),
      at((inner + b) / 2, high, i + 1),
    );
    final (u, v) = (at(a, 0, i), at(b, 0, i + 1));
    // The far side is never seen from above.
    mesh
      ..face(p, q, s, paint: own, open: 0.8)
      ..face(q, t, s, paint: own, open: 0.8)
      ..face(s, t, u, paint: own)
      ..face(t, v, u, paint: own)
      ..face(at(inner, -high, i), at(inner, -high, i + 1), p, open: 0.35)
      ..face(at(inner, -high, i + 1), q, p, open: 0.35);
  }
  arms(mesh);
  return mesh;
}

void _mushroom(MeshMaker mesh, Spot at, double wide, Paint cap, Paint stem) {
  mesh
    ..bar(at, spot(at.x, at.y + wide * 0.8, at.z), wide * 0.3, paint: stem)
    ..lump(
      spot(at.x, at.y + wide * 0.7, at.z),
      wide,
      high: wide * 0.7,
      sides: 12,
      rows: 3,
      from: 0,
      paint: cap,
      low: 0.6,
    );
}

/// A trunk with a side of moss and mushrooms, which looks towards -x.
MeshMaker _trunk(int seed) {
  final mesh = MeshMaker(seed);
  const half = Place.sectionMetres / 2;
  mesh.loft(
    [
      for (var i = 0; i <= 7; i++)
        Hoop(
          -half + i * 2 * half / 7,
          i % 7 == 0 ? 1.5 : mesh.between(1.35, 1.75),
          rough: i % 7 == 0 ? 0 : 0.09,
          open: 0.85,
        ),
    ],
    sides: 14,
    top: false,
  );
  for (var i = 0; i < 3; i++) {
    final y = -half + 3 + i * 7.5 + mesh.between(-1, 1);
    final angle = math.pi + mesh.between(-0.9, 0.9);
    final (c, s) = (math.cos(angle), math.sin(angle));
    mesh.lump(
      spot(c * 1.5, y, s * 1.5),
      1.25,
      high: 0.7,
      paint: Paint.second,
      rough: 0.1,
    );
    _mushroom(
      mesh,
      spot(c * 1.9 - s * 0.45, y + 0.35, s * 1.9 + c * 0.45),
      mesh.between(0.5, 0.75),
      Paint.third,
      Paint.main,
    );
    _mushroom(
      mesh,
      spot(c * 2.0 + s * 0.5, y + 0.3, s * 2.0 - c * 0.5),
      mesh.between(0.28, 0.45),
      Paint.third,
      Paint.main,
    );
  }
  return mesh;
}

/// A piece of land in the air. main is its top, second its rock.
MeshMaker _island(int seed, {required bool smooth, required int bumps}) {
  final mesh = MeshMaker(seed);
  final wide = mesh.between(2.3, 3.1);
  mesh.loft(
    [
      Hoop(-wide * 1.3, wide * 0.12, paint: Paint.second, open: 0.3),
      Hoop(-wide * 0.6, wide * 0.6, paint: Paint.second, open: 0.45, rough: .2),
      Hoop(0, wide, open: 0.9, rough: 0.14),
      Hoop(0.35, wide * 0.82, rough: 0.1),
      const Hoop(0.5, 0),
    ],
    sides: smooth ? 16 : 9,
    smooth: smooth,
    top: false,
  );
  for (var i = 0; i < bumps; i++) {
    final angle = i * 2.4 + mesh.next();
    final far = wide * mesh.between(0.2, 0.62);
    if (smooth && i.isEven) {
      _mushroom(
        mesh,
        spot(math.cos(angle) * far, 0.3, math.sin(angle) * far),
        wide * mesh.between(0.2, 0.32),
        Paint.third,
        Paint.second,
      );
      continue;
    }
    mesh.lump(
      spot(math.cos(angle) * far, 0.35, math.sin(angle) * far),
      wide * mesh.between(0.17, 0.3),
      high: wide * mesh.between(0.25, 0.55),
      sides: smooth ? 8 : 5,
      rows: smooth ? 3 : 2,
      from: 0,
      smooth: smooth,
      paint: smooth ? Paint.main : Paint.third,
    );
  }
  return mesh;
}

MeshMaker _cloud(int seed) {
  final mesh = MeshMaker(seed);
  for (final (x, z, wide) in [
    (0.0, 0.0, 1.9),
    (1.9, 0.5, 1.35),
    (-1.8, 0.4, 1.45),
    (0.6, -1.3, 1.2),
    (3.0, -0.1, 0.85),
  ]) {
    mesh.lump(
      spot(x + mesh.between(-0.2, 0.2), 0, z + mesh.between(-0.3, 0.3)),
      wide,
      high: wide * 0.75,
      sides: 12,
      low: 0.55,
      from: -0.6,
    );
  }
  return mesh;
}

/// Six-sided pillars of stone, some with a glowing top.
MeshMaker _basalt(int seed, {required bool endless}) {
  final mesh = MeshMaker(seed);
  const half = Place.sectionMetres / 2;
  void pillar(
    double x,
    double z,
    double wide,
    double low,
    double high,
    bool hot,
  ) {
    mesh.loft(
      [
        Hoop(low, wide, x: x, z: z, open: endless ? 0.55 : 0.3),
        Hoop(
          high,
          wide,
          x: x,
          z: z,
          open: 0.95,
          paint: hot ? Paint.third : Paint.second,
        ),
      ],
      sides: 6,
      smooth: false,
    );
  }

  if (endless) {
    // Goes on into the next section.
    pillar(0, 0, 1.5, -half, half, false);
  }
  for (var i = 0; i < (endless ? 11 : 7); i++) {
    final angle = i * 2 * math.pi / 6 + mesh.between(-0.15, 0.15);
    final far = endless ? 1.9 : (i == 6 ? 0.0 : 1.35);
    final wide = mesh.between(0.75, 1.05);
    final high = endless
        ? -half + 2.5 + i * 1.95
        : mesh.between(-0.6, 1.2) + (i == 6 ? 1 : 0);
    pillar(
      far * math.cos(angle),
      far * math.sin(angle),
      wide,
      endless ? high - mesh.between(5, 8) : -mesh.between(2, 4),
      high,
      i % 4 == 1,
    );
  }
  return mesh;
}

/// A folded paper bird. main and second are its two sides.
MeshMaker _bird(int seed) {
  final mesh = MeshMaker(seed);
  final (head, tail) = (spot(1.5, 0.35, 0), spot(-1.3, 0.2, 0));
  final keel = spot(-0.1, -0.35, 0);
  for (final side in [1.0, -1.0]) {
    final wing = spot(-0.7, 0.75, 2.0 * side);
    final root = spot(0.5, 0.15, 0.12 * side);
    final back = spot(-0.7, 0.1, 0.12 * side);
    final paint = side > 0 ? Paint.main : Paint.second;
    void both(Spot a, Spot b, Spot c, Paint paint) => mesh
      ..face(a, b, c, paint: paint)
      ..face(a, c, b, paint: paint, open: 0.5);
    both(root, back, wing, paint);
    both(head, root, keel, paint);
    both(tail, back, keel, Paint.third);
    both(root, back, keel, paint);
  }
  return mesh;
}

MeshMaker _balloon(int seed) {
  final mesh = MeshMaker(seed);
  const rows = 5;
  const sides = 10;
  // Stripes from top to bottom, so every side is a loft of its own colour.
  Spot at(int row, int side) {
    final up = -math.pi / 2 + math.pi * (row + 0.35) / (rows + 0.35);
    final angle = side * 2 * math.pi / sides;
    final wide = 1.7 * math.cos(up);
    return spot(
      wide * math.cos(angle),
      1.9 * math.sin(up) + 0.6,
      wide * math.sin(angle),
    );
  }

  for (var i = 0; i < sides; i++) {
    final paint = i.isEven ? Paint.main : Paint.third;
    for (var r = 0; r < rows; r++) {
      final open = 0.5 + 0.5 * r / (rows - 1);
      final (p, q) = (at(r, i), at(r, i + 1));
      final (s, t) = (at(r + 1, i), at(r + 1, i + 1));
      mesh.face(p, s, q, paint: paint, open: open);
      if (r + 1 < rows) mesh.face(q, s, t, paint: paint, open: open);
    }
  }
  mesh.bar(
    spot(0, -2.3, 0),
    spot(0, -1.7, 0),
    0.4,
    sides: 6,
    paint: Paint.second,
  );
  return mesh;
}

// --- Places ----------------------------------------------------------------

WorldLook _things(int main, int dark, int accent, [GemKind? rim]) =>
    WorldLook.custom(
      main: main,
      dark: dark,
      accent: accent,
      gemNeedingRim: rim,
    );

Place _forest(MeshRenderer renderer) => _grove(
  renderer,
  haze: const Color(0xFF3F8A62),
  look: _things(0xFF17402F, 0xFF1E4A35, 0xFFF2E8B6, GemKind.jade),
  ground: _ground(0xFF5DB562, 0xFF2F7F55, 0xFF6FD0E6, 0.8),
  trunk: _land(0xFF8A5638, 0xFF6DB13F, 0xFFE2503A),
  island: _land(0xFF7CC04A, 0xFF7A5238, 0xFFE2503A),
  cloud: _land(0xFFF3F6EE, 0xFFFFFFFF, 0xFFFFFFFF),
  contour: const Color(0xFF14503A),
  contourStrength: 0.8,
);

Place _night(MeshRenderer renderer) => _grove(
  renderer,
  haze: const Color(0xFF26346E),
  look: _things(0xFF5A62C8, 0xFF141C4A, 0xFF66F2D5),
  ground: _ground(0xFF34479A, 0xFF22307A, 0xFF35B9C9, 0.8),
  trunk: _land(0xFF6B4A9E, 0xFF2F8FA8, 0xFFFF8FB4),
  island: _land(0xFF3F9FB5, 0xFF553C8C, 0xFFFF8FB4),
  cloud: _land(0xFF8D97E0, 0xFFFFFFFF, 0xFFFFFFFF),
);

Place _grove(
  MeshRenderer renderer, {
  required Color haze,
  required WorldLook look,
  required SceneLook ground,
  required SceneLook trunk,
  required SceneLook island,
  required SceneLook cloud,
  Color contour = const Color(0xFF000000),
  double contourStrength = 0,
}) {
  const columns = [Column(2.6, -7.4), Column(-5.6, -1.8), Column(3.4, 7.2)];
  return Place(
    haze: haze,
    look: look,
    contour: contour,
    contourStrength: contourStrength,
    ground: (
      model: renderer.mesh(
        _groundMesh(
          1,
          (x, z) {
            // A river that winds past the middle, over hills and woods.
            final bed = 60 + 42 * math.sin(x / 55) + 16 * math.sin(x / 21);
            final wide = 9 + 0.06 * (x.abs() + z.abs());
            final river = (z - bed).abs() < wide;
            final wood = _waves(x, z, 38, 1.2) > 0.35;
            return (
              paint: river
                  ? Paint.third
                  : wood
                  ? Paint.second
                  : Paint.main,
              high: river ? -3 : 5 * _waves(x, z, 46, 0.4),
            );
          },
          bumps: 420,
          bumpHigh: 1.5,
        ),
      ),
      look: ground,
    ),
    ring: (
      model: renderer.mesh(
        _ring(
          sides: 48,
          wide: 0.36,
          high: 0.2,
          arms: (mesh) {
            for (final Column(:x, :z) in columns) {
              final far = math.sqrt(x * x + z * z);
              final (c, s) = (x / far, z / far);
              final knee = (3.2 + far) / 2;
              mesh
                ..bar(
                  spot(c * 3.2, 0, s * 3.2),
                  spot(c * knee, 0.35, s * knee),
                  0.17,
                  thickEnd: 0.24,
                )
                ..bar(
                  spot(c * knee, 0.35, s * knee),
                  spot(x, -0.6, z),
                  0.24,
                  thickEnd: 0.4,
                )
                ..lump(
                  spot(c * 3.7 - s * 0.3, 0.2, s * 3.7 + c * 0.3),
                  0.38,
                  high: 0.22,
                  sides: 7,
                  rows: 2,
                  from: 0,
                  paint: Paint.second,
                );
            }
          },
        ),
      ),
      look: trunk,
    ),
    columns: columns,
    sections: [
      for (final seed in [11, 12, 13])
        (model: renderer.mesh(_trunk(seed)), look: trunk),
    ],
    scatters: [
      Scatter(
        pieces: [
          for (final seed in [21, 22, 23])
            (
              model: renderer.mesh(_island(seed, smooth: true, bumps: 4)),
              look: island,
            ),
        ],
        least: 9,
        most: 24,
      ),
      Scatter(
        pieces: [(model: renderer.mesh(_cloud(31)), look: cloud)],
        least: 9,
        most: 20,
      ),
    ],
  );
}

Place _paper(MeshRenderer renderer) {
  final pink = _land(0xFFF77F9C, 0xFFC9A7D8, 0xFF1F9FB0);
  final sand = _land(0xFFF7B45C, 0xFFE58E74, 0xFF1F9FB0);
  final white = _land(0xFFF7F1EA, 0xFF9CC4E8, 0xFFF7B45C);
  return Place(
    haze: const Color(0xFF3F9BCB),
    look: _things(0xFF123F66, 0xFF1F5F8E, 0xFFFFC1CE),
    contour: const Color(0xFF0F5288),
    contourStrength: 0.9,
    ground: (
      model: renderer.mesh(
        _groundMesh(2, (x, z) {
          final land = _waves(x, z, 44, 2.1);
          return (
            paint: land > 0.8
                ? Paint.third
                : land > 0.55
                ? Paint.second
                : Paint.main,
            high: land > 0.55 ? 6 : 1.6 * _waves(x, z, 9, 0.3),
          );
        }),
      ),
      look: _ground(0xFF3BA3D8, 0xFFF9D9B0, 0xFFF39AB0, 0.85),
    ),
    ring: (
      model: renderer.mesh(
        _ring(
          sides: 48,
          wide: 0.42,
          high: 0.2,
          wave: 0.3,
          paint: (side) => side % 8 < 4 ? Paint.main : Paint.third,
          arms: (mesh) {
            // Paper wings hold it up.
            for (var i = 0; i < 4; i++) {
              final angle = (i + 0.5) * math.pi / 2;
              final (c, s) = (math.cos(angle), math.sin(angle));
              Spot at(double far, double aside, double y) =>
                  spot(c * far - s * aside, y, s * far + c * aside);
              for (final side in [1.0, -1.0]) {
                final (a, b, d) = (
                  at(3.2, 0, 0.1),
                  at(3.45, 0.75 * side, 0.3),
                  at(4.4, 0.4 * side, 0.5),
                );
                final end = at(4.1, 0, 0.2);
                final paint = side > 0 ? Paint.main : Paint.second;
                void up(Spot a, Spot b, Spot c) => side > 0
                    ? mesh.face(a, b, c, paint: paint)
                    : mesh.face(a, c, b, paint: paint, open: 0.8);
                up(a, b, d);
                up(a, d, end);
              }
            }
          },
        ),
      ),
      look: white,
    ),
    scatters: [
      Scatter(
        pieces: [
          for (final (i, seed) in [41, 42, 43, 44].indexed)
            (
              model: renderer.mesh(_island(seed, smooth: false, bumps: 4)),
              look: i.isEven ? pink : sand,
            ),
        ],
        least: 6.8,
        most: 24,
      ),
      Scatter(
        pieces: [
          (model: renderer.mesh(_cloud(32)), look: white),
          (model: renderer.mesh(_balloon(1)), look: pink),
          (model: renderer.mesh(_cloud(33)), look: white),
        ],
        least: 7.2,
        most: 20,
      ),
      Scatter(
        pieces: [
          (model: renderer.mesh(_bird(1)), look: white),
          (model: renderer.mesh(_bird(2)), look: sand),
        ],
        least: 5.6,
        most: 9,
      ),
    ],
  );
}

Place _ember(MeshRenderer renderer) {
  const columns = [Column(-4.2, -8.2), Column(6.2, -1.5), Column(-3, 8.4)];
  final rock = _land(0xFFA8452F, 0xFFC65F3C, 0xFFFFB52E);
  return Place(
    haze: const Color(0xFF85392F),
    look: _things(0xFFD0563A, 0xFF4A1714, 0xFFFFC14D),
    ground: (
      model: renderer.mesh(
        _groundMesh(
          3,
          (x, z) {
            // Streams of lava between dark slabs.
            final flow = _waves(x, z, 40, 0.7).abs();
            const wide = 0.16;
            return (
              paint: flow < wide
                  ? Paint.third
                  : _waves(x, z, 23, 3) > 0.2
                  ? Paint.second
                  : Paint.main,
              high: flow < wide ? -4 : 5 + 2 * _waves(x, z, 23, 3),
            );
          },
          bumps: 150,
          bumpHigh: 1.8,
          bumpSides: 6,
        ),
      ),
      look: _ground(0xFFA04330, 0xFF7E2F2A, 0xFFFFA62B, 0.8),
    ),
    ring: (
      model: renderer.mesh(
        _ring(
          sides: 36,
          wide: 0.36,
          high: 0.22,
          arms: (mesh) {
            for (final Column(:x, :z) in columns) {
              final far = math.sqrt(x * x + z * z);
              final (c, s) = (x / far, z / far);
              // Links lie flat and stand on edge by turns.
              for (var i = 0; 3.35 + i * 0.62 < far - 1; i++) {
                final a = 3.35 + i * 0.62;
                final sag = 0.1 + 0.05 * i;
                for (final side in [1.0, -1.0]) {
                  final w = i.isEven ? 0.17 * side : 0.0;
                  final h = i.isEven ? 0.0 : 0.17 * side;
                  mesh.bar(
                    spot(c * a - s * w, sag + h, s * a + c * w),
                    spot(
                      c * (a + 0.75) - s * w,
                      sag + 0.05 + h,
                      s * (a + 0.75) + c * w,
                    ),
                    0.075,
                    sides: 4,
                  );
                }
              }
            }
          },
        ),
      ),
      look: _land(0xFF3A2428, 0xFFFFB52E, 0xFFFFB52E),
    ),
    columns: columns,
    sections: [
      for (final seed in [51, 52, 53])
        (model: renderer.mesh(_basalt(seed, endless: true)), look: rock),
    ],
    scatters: [
      Scatter(
        pieces: [
          for (final seed in [61, 62, 63])
            (model: renderer.mesh(_basalt(seed, endless: false)), look: rock),
        ],
        least: 9,
        most: 24,
      ),
      Scatter(
        pieces: [
          (
            model: renderer.mesh(_cloud(34)),
            look: _land(0xFFD98A66, 0xFFFFFFFF, 0xFFFFFFFF),
          ),
        ],
        least: 10,
        most: 20,
      ),
    ],
  );
}

// --- Light in the dark -------------------------------------------------------

/// Its third colour glows.
SceneLook _glowing(int main, int second, int third) => SceneLook(
  color: Color(main),
  finish: SceneFinish.land,
  shadeColor: Color(second),
  edgeColor: Color(third),
  edgeStrength: -1,
);

/// [strength] is what it adds in the middle, as a share of [color].
SceneLook _light(int color, double strength) => SceneLook(
  color: Color(color).withValues(alpha: strength),
  finish: SceneFinish.halo,
);

/// A flat disc that is brightest in the middle.
MeshMaker _halo(double wide) => MeshMaker()
  ..loft([Hoop(0, wide, open: 0), const Hoop(0.01, 0)], sides: 20, top: false);

/// A flat band of light on both sides of a ring.
MeshMaker _bandHalo({
  double inner = 2.55,
  double middle = 3.08,
  double outer = 4,
  double x = 0,
}) {
  final mesh = MeshMaker();
  for (final (near, far, from, to) in [
    (inner, middle, 0.0, 1.0),
    (middle, outer, 1.0, 0.0),
  ]) {
    mesh.loft(
      [Hoop(-0.3, far, x: x, open: to), Hoop(-0.29, near, x: x, open: from)],
      sides: 32,
      top: false,
    );
  }
  return mesh;
}

/// A giant mushroom. Its cap glows at the rim and in its spots, and its stem
/// close to the cap.
MeshMaker _glowingMushroom(int seed) {
  final mesh = MeshMaker(seed);
  final wide = mesh.between(1.9, 2.9);
  final high = wide * 0.62;
  mesh.loft(
    const [
      Hoop(-13, 0.42, open: 0, paint: Paint.second),
      Hoop(-5, 0.36, open: 0, paint: Paint.third),
      Hoop(-0.1, 0.5, open: 0.8, paint: Paint.third),
    ],
    sides: 8,
    top: false,
  );
  Hoop level(double part, double open) => Hoop(
    high * math.sin(part * math.pi / 2),
    part == 1 ? 0 : wide * math.cos(part * math.pi / 2),
    open: open,
    paint: Paint.third,
  );
  mesh.loft(
    [
      Hoop(-0.25, wide * 0.93, open: 1, paint: Paint.third),
      level(0, 0.75),
      level(0.18, 0.3),
      level(0.42, 0.08),
      level(0.7, 0.03),
      level(1, 0),
    ],
    sides: 22,
    top: false,
  );
  for (var i = 0; i < 9; i++) {
    final part = i == 0 ? 0.93 : 0.28 + 0.3 * (i % 2) + mesh.between(0, 0.1);
    final angle = i * math.pi / 4 + mesh.between(-0.2, 0.2);
    final far = wide * math.cos(part * math.pi / 2);
    final spotWide = wide * mesh.between(0.09, 0.17);
    // Flat on the cap: lower on its outer side.
    final middle = spot(
      far * math.cos(angle),
      high * math.sin(part * math.pi / 2) + 0.05,
      far * math.sin(angle),
    );
    Spot at(int k) {
      final around = k * math.pi / 4;
      final x = middle.x + spotWide * math.cos(around);
      final z = middle.z + spotWide * math.sin(around);
      final away = math.min(math.sqrt(x * x + z * z) / wide, 1);
      return spot(x, high * math.sqrt(1 - away * away) + 0.06, z);
    }

    for (var k = 0; k < 8; k++) {
      mesh.face(middle, at(k + 1), at(k), paint: Paint.third, open: 0.85);
    }
  }
  return mesh;
}

/// Small lights in a wide ring around the shaft.
MeshMaker _motesMesh(int seed) {
  final mesh = MeshMaker(seed);
  for (var i = 0; i < 26; i++) {
    final angle = i * 2.4 + mesh.next();
    final far = 3.6 + 7 * mesh.next();
    mesh.lump(
      spot(
        far * math.cos(angle),
        mesh.between(-0.5, 0.5) * Place.motesMetres,
        far * math.sin(angle),
      ),
      mesh.between(0.035, 0.085),
      sides: 5,
      rows: 2,
      paint: Paint.third,
      low: 1,
    );
  }
  return mesh;
}

/// The middle of the opening of a gap pane is this far along +x in its file.
/// See "Opening of a gap pane" in docs/assets.md of task T024c.
const _openingX = 1.65;
const _openingRadius = 0.9;

/// A thin glowing ring just inside the opening of a gap pane, and its light.
/// Give both the turn of the pane. Not drawn by OpenWorld yet, because the
/// rules have no gap panes.
List<Piece> gapRing(MeshRenderer renderer) => [
  (
    model: renderer.mesh(
      _ring(
        sides: 36,
        wide: 0.05,
        high: 0.05,
        inner: _openingRadius - 0.055,
        x: _openingX,
        paint: (_) => Paint.third,
        arms: (_) {},
      ),
    ),
    look: _glowing(0xFF0E4A4A, 0xFF1F6F62, 0xFF5CF2D0),
  ),
  (
    model: renderer.mesh(
      _bandHalo(
        inner: _openingRadius - 0.3,
        middle: _openingRadius - 0.03,
        outer: _openingRadius + 0.4,
        x: _openingX,
      ),
    ),
    look: _light(0xFF5CF2D0, 0.4),
  ),
];

/// With [dim], the lights keep the limits of docs/style.md: 0.50 light in
/// OKLCH, halos that add 0.3 of it, and none around the rings.
Place _glow(MeshRenderer renderer, {bool dim = false}) {
  final teal = dim ? 0xFF007460 : 0xFF5CF2D0;
  final amber = dim ? 0xFF8D5400 : 0xFFFFB25E;
  final caps = [
    _glowing(0xFF0E4A63, 0xFF1C4F55, teal),
    _glowing(0xFF0E4A63, 0xFF1C4F55, teal),
    _glowing(0xFF7A2A2C, 0xFF5A4632, amber),
  ];
  final small = renderer.mesh(_halo(5.2));
  final bank = renderer.mesh(_halo(7));
  final motes = [
    for (final seed in [81, 82]) renderer.mesh(_motesMesh(seed)),
  ];
  return Place(
    haze: const Color(0xFF0C2F39),
    contourStrength: -0.65,
    ringHalo: dim
        ? null
        : (model: renderer.mesh(_bandHalo()), look: _light(teal, 0.45)),
    look: _things(0xFF3E9C95, 0xFF0C2A33, teal),
    ground: (
      model: renderer.mesh(
        _groundMesh(
          4,
          (x, z) {
            final bed = 50 + 40 * math.sin(x / 60) + 14 * math.sin(x / 23);
            final river = (z - bed).abs() < 8 + 0.06 * (x.abs() + z.abs());
            return (
              paint: river
                  ? Paint.third
                  : _waves(x, z, 38, 1.2) > 0.3
                  ? Paint.second
                  : Paint.main,
              high: river ? -3 : 5 * _waves(x, z, 46, 0.4),
            );
          },
          bumps: 260,
          bumpHigh: 1.2,
        ),
      ),
      look: _ground(
        0xFF12444C,
        0xFF0B2F3A,
        dim ? 0xFF00717C : 0xFF2C93A0,
        0.85,
      ),
    ),
    ring: (
      model: renderer.mesh(
        _ring(
          sides: 48,
          wide: 0.13,
          high: 0.12,
          paint: (_) => Paint.third,
          arms: (mesh) {
            // Thin shoots with a light at their end.
            for (var i = 0; i < 9; i++) {
              final angle = i * 2 * math.pi / 9 + mesh.between(-0.2, 0.2);
              final far = mesh.between(3.7, 4.3);
              final (c, s) = (math.cos(angle), math.sin(angle));
              final end = spot(c * far, 0.25, s * far);
              mesh
                ..bar(
                  spot(c * 3.15, -0.1, s * 3.15),
                  end,
                  0.03,
                  sides: 3,
                  paint: Paint.second,
                )
                ..lump(
                  end,
                  0.09,
                  sides: 6,
                  rows: 2,
                  paint: Paint.third,
                  low: 1,
                );
            }
          },
        ),
      ),
      look: _glowing(0xFF0E4A4A, 0xFF1F6F62, teal),
    ),
    scatters: [
      Scatter(
        pieces: [
          for (final (i, look) in caps.indexed)
            (model: renderer.mesh(_glowingMushroom(71 + i)), look: look),
        ],
        halos: [
          (model: small, look: _light(teal, dim ? 0.3 : 0.85)),
          (model: small, look: _light(teal, dim ? 0.3 : 0.85)),
          (model: small, look: _light(amber, dim ? 0.3 : 0.8)),
        ],
        least: 7,
        most: 20,
      ),
      // Banks of lit fog, further out.
      Scatter(
        pieces: [
          (
            model: renderer.mesh(_island(24, smooth: true, bumps: 3)),
            look: _glowing(0xFF15524F, 0xFF10303C, teal),
          ),
        ],
        halos: [
          (
            model: bank,
            look: _light(dim ? 0xFF00736A : 0xFF2FA79B, dim ? 0.3 : 0.5),
          ),
        ],
        least: 11,
        most: 20,
      ),
    ],
    motes: [
      for (final (i, model) in motes.indexed)
        (
          model: model,
          look: _glowing(0xFF0E4A4A, 0xFF1F6F62, i == 0 ? teal : amber),
        ),
    ],
  );
}

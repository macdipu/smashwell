import 'dart:math' as math;

import 'package:smashwell/render/land_mesh.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/turned_world/turned_kit.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Plain shapes of a snowy valley, made in code. They stand in until the kit of
/// world 1 is made, and are not art.
abstract final class StandInKit {
  static TurnedKit make(SceneRenderer renderer) => TurnedKit(
    grounds: [for (var i = 0; i < 4; i++) renderer.landShape(ground(i))],
    backdrops: [
      TurnedBackdrop(
        'peaks',
        renderer.landShape(peaks()),
        leastHaze: 0.3,
        sway: 0.05,
      ),
      TurnedBackdrop(
        'hills',
        renderer.landShape(hills()),
        leastHaze: 0.45,
        sway: 0.1,
      ),
    ],
    pieces: [
      TurnedPiece(
        'house',
        renderer.landShape(house()),
        copies: 12,
        metresApart: 20,
        from: 9,
        to: 24,
        smallest: 0.9,
        largest: 1.25,
        sink: 0.6,
        room: 9,
        turns: false,
      ),
      TurnedPiece(
        'rock',
        renderer.landShape(rock()),
        copies: 16,
        metresApart: 15,
        from: 10,
        to: 60,
        smallest: 0.7,
        largest: 2.2,
        sink: 0.5,
        room: 4,
      ),
      // By the way, then up the slopes.
      TurnedPiece(
        'fir',
        renderer.landShape(fir()),
        copies: 32,
        metresApart: 7.5,
        from: 7,
        to: 26,
        smallest: 0.7,
        largest: 1.25,
        sink: 0.3,
      ),
      TurnedPiece(
        'fir',
        renderer.landShape(firs()),
        copies: 32,
        metresApart: 7.5,
        from: 24,
        to: 95,
        smallest: 0.8,
        largest: 1.4,
        sink: 0.6,
      ),
    ],
    gates: [
      renderer.landShape(portal()),
      for (final side in [-1, 1]) renderer.landShape(mast(side)),
    ],
  );

  static const _seed = 61;

  // Of the ground.
  static const _halfWidths = [
    2.5, 4.5, 8.0, 13.0, 19.0, 26.0, 35.0, 46.0, 60.0, 78.0, 110.0, //
  ];
  static const _rows = 16;

  /// The ground for a place [x] to the side: flat in the middle, then it rises.
  static double _profile(double x) {
    final beyond = math.max(0, (x.abs() - 14) / 96);
    return 30 * math.pow(beyond, 1.5).toDouble();
  }

  /// Hills that differ in each piece, and end flat at both ends.
  static double _bumps(int variant, double x, double z) {
    final along = z / TurnedKit.groundMetres + 0.5;
    final window = math.sin(math.pi * along);
    final phase = variant * 1.7;
    final wide = (x.abs() / 40).clamp(0.12, 1.6);
    return window *
        window *
        wide *
        (2.6 * math.sin(x * 0.07 + phase * 2) * math.sin(z * 0.09 + phase) +
            1.7 * math.sin(x * 0.16 - z * 0.13 + phase * 3) +
            1.1 * math.sin(x * 0.05 + z * 0.21 - phase));
  }

  /// How far the stream is to the side.
  static double _stream(int variant, double z) {
    final along = z / TurnedKit.groundMetres + 0.5;
    final window = math.sin(math.pi * along);
    final side = variant.isEven ? 1 : -1;
    return side * (3 + variant) * window * window * math.sin(z * 0.1 + variant);
  }

  static double _height(int variant, double x, double z) =>
      _profile(x) + _bumps(variant, x, z);

  static LandMesh ground(int variant) {
    final mesh = LandMesh();
    final sides = [for (final x in _halfWidths.reversed) -x, ..._halfWidths];
    const step = TurnedKit.groundMetres / _rows;
    LandPoint at(int column, int row) {
      final z = TurnedKit.groundMetres / 2 - row * step;
      final own = sides[column];
      // The ground beside the stream bends with it.
      final bend = math.max<double>(0, 1 - own.abs() / 26);
      final x = own + _stream(variant, z) * bend;
      return (x: x, y: _height(variant, x, z), z: z);
    }

    LandPoint normal(LandPoint p) {
      const e = 0.5;
      return LandMesh.unit((
        x: _height(variant, p.x - e, p.z) - _height(variant, p.x + e, p.z),
        y: 2 * e,
        z: _height(variant, p.x, p.z - e) - _height(variant, p.x, p.z + e),
      ));
    }

    final random = SeededRandom(_seed, stream: 10 + variant);
    for (var row = 0; row < _rows; row++) {
      for (var column = 0; column < sides.length - 1; column++) {
        final (a, b) = (at(column, row), at(column + 1, row));
        final (c, d) = (at(column + 1, row + 1), at(column, row + 1));
        final isStream = column == _halfWidths.length - 1;
        for (final corners in [
          [a, b, c],
          [a, c, d],
        ]) {
          final isBlue = random.nextDouble() < 0.16;
          mesh.face(
            corners[0],
            corners[1],
            corners[2],
            slot: isStream ? 2 : (isBlue ? 1 : 0),
            normals: [for (final corner in corners) normal(corner)],
          );
        }
      }
    }
    return mesh;
  }

  /// Rows of mountains in a part of a ring around the eye.
  static LandMesh _ridge({
    required double away,
    required double step,
    required double Function(double turn) height,
    required int stream,
    required double depth,
    required int Function(double share, double random) slot,
  }) {
    final mesh = LandMesh();
    const reach = 56 * math.pi / 180;
    const rows = [0.0, 0.3, 0.62, 1.0];
    final random = SeededRandom(_seed, stream: stream);
    final count = (2 * reach / step).round();
    final points = [
      for (var i = 0; i <= count; i++)
        [
          for (final (r, share) in rows.indexed)
            () {
              final free = r == 0 ? 0.0 : random.nextDouble() - 0.5;
              final turn = -reach + (i + free * 0.9) * step;
              // The foot is nearer than the top, and far below the horizon.
              final way = away - depth * (1 - share);
              final top = height(turn);
              final up = -away * 0.32 + (away * 0.32 + top) * share;
              return (
                x: way * math.sin(turn),
                y: up + (r == 0 || r == 3 ? 0 : free * top * 0.25),
                z: -way * math.cos(turn),
              );
            }(),
        ],
    ];
    for (var i = 0; i < count; i++) {
      for (var r = 0; r < rows.length - 1; r++) {
        final (a, b) = (points[i][r], points[i + 1][r]);
        final (c, d) = (points[i + 1][r + 1], points[i][r + 1]);
        mesh
          ..face(a, b, c, slot: slot(rows[r + 1], random.nextDouble()))
          ..face(a, c, d, slot: slot(rows[r + 1], random.nextDouble()));
      }
    }
    return mesh;
  }

  static LandMesh peaks() => _ridge(
    away: 900,
    step: 3.2 * math.pi / 180,
    depth: 160,
    stream: 20,
    height: (turn) =>
        // Lower in the middle, where far panes are.
        85 +
        95 * math.min(1, turn.abs() / 0.24) +
        52 * math.sin(turn * 21) * math.cos(turn * 8.3) +
        26 * math.sin(turn * 47 + 1),
    slot: (share, random) => share > 0.9
        ? (random < 0.72 ? 0 : 1)
        : (random < 0.45 ? 0 : (random < 0.75 ? 1 : 2)),
  );

  static LandMesh hills() => _ridge(
    away: 640,
    step: 4 * math.pi / 180,
    depth: 120,
    stream: 21,
    height: (turn) =>
        14 +
        60 * math.min(1, turn.abs() / 0.3) +
        14 * math.sin(turn * 17 + 2) +
        7 * math.sin(turn * 39),
    slot: (share, random) => random < 0.5 ? 0 : (random < 0.8 ? 1 : 2),
  );

  static void _fir(
    LandMesh mesh,
    double x,
    double z,
    double size,
    double turn,
  ) {
    LandPoint up(double y) => (x: x, y: y * size, z: z);
    mesh
      ..bar(up(-1), up(2.2), 0.6 * size, slot: 2)
      ..cone(
        up(1.6),
        radius: 2.5 * size,
        height: 4.6 * size,
        sides: 6,
        slot: 0,
        footShade: 0.55,
        turn: turn,
      )
      ..cone(
        up(4.4),
        radius: 1.9 * size,
        height: 3.9 * size,
        sides: 6,
        slot: 0,
        footShade: 0.6,
        turn: turn + 0.5,
      )
      ..cone(
        up(7.1),
        radius: 1.25 * size,
        height: 3.4 * size,
        sides: 5,
        slot: 1,
        footShade: 0.8,
        turn: turn,
      );
  }

  static LandMesh fir() {
    final mesh = LandMesh();
    _fir(mesh, 0, 0, 1, 0);
    return mesh;
  }

  static LandMesh firs() {
    final mesh = LandMesh();
    _fir(mesh, 0, 0, 1.1, 0.3);
    _fir(mesh, 4.2, 1.6, 0.8, 0.9);
    _fir(mesh, -2.4, 3.8, 0.95, 0);
    return mesh;
  }

  static LandMesh house() {
    final mesh = LandMesh();
    const w = 3.2;
    const d = 4.2;
    const h = 3.6;
    const top = 6.6;
    LandPoint p(double x, double y, double z) => (x: x, y: y, z: z);
    const walls = [0.6, 0.6, 1.0, 1.0];
    mesh
      // The four walls, from below the ground up.
      ..quad(
        p(-w, -2, d),
        p(w, -2, d),
        p(w, h, d),
        p(-w, h, d),
        slot: 0,
        shades: walls,
      )
      ..quad(
        p(w, -2, -d),
        p(-w, -2, -d),
        p(-w, h, -d),
        p(w, h, -d),
        slot: 0,
        shades: walls,
      )
      ..quad(
        p(w, -2, d),
        p(w, -2, -d),
        p(w, h, -d),
        p(w, h, d),
        slot: 0,
        shades: walls,
      )
      ..quad(
        p(-w, -2, -d),
        p(-w, -2, d),
        p(-w, h, d),
        p(-w, h, -d),
        slot: 0,
        shades: walls,
      )
      ..face(p(-w, h, d), p(w, h, d), p(0, top, d), slot: 2)
      ..face(p(w, h, -d), p(-w, h, -d), p(0, top, -d), slot: 2);
    for (final side in [1.0, -1.0]) {
      // The roof reaches over the walls. Its slab is 0.35 m thick.
      const out = w + 0.8;
      const over = d + 0.8;
      const low = h - 0.55;
      final (near, far) = side > 0 ? (over, -over) : (-over, over);
      mesh
        ..quad(
          p(side * out, low + 0.35, near),
          p(side * out, low + 0.35, far),
          p(0, top + 0.45, far),
          p(0, top + 0.45, near),
          slot: 1,
        )
        ..quad(
          p(side * out, low, near),
          p(side * out, low, far),
          p(side * out, low + 0.35, far),
          p(side * out, low + 0.35, near),
          slot: 1,
          shades: const [0.7, 0.7, 0.9, 0.9],
        );
      for (final end in [over, -over]) {
        final (a, b) = side * end > 0 ? (side * out, 0.0) : (0.0, side * out);
        double under(double x) => x == 0 ? top + 0.1 : low;
        double above(double x) => x == 0 ? top + 0.45 : low + 0.35;
        mesh.quad(
          p(
            end > 0 ? math.min(a, b) : math.max(a, b),
            under(end > 0 ? math.min(a, b) : math.max(a, b)),
            end,
          ),
          p(
            end > 0 ? math.max(a, b) : math.min(a, b),
            under(end > 0 ? math.max(a, b) : math.min(a, b)),
            end,
          ),
          p(
            end > 0 ? math.max(a, b) : math.min(a, b),
            above(end > 0 ? math.max(a, b) : math.min(a, b)),
            end,
          ),
          p(
            end > 0 ? math.min(a, b) : math.max(a, b),
            above(end > 0 ? math.min(a, b) : math.max(a, b)),
            end,
          ),
          slot: 1,
          shades: const [0.8, 0.8, 0.9, 0.9],
        );
      }
      // Two windows that are lit, on the end that the camera sees.
      final x = side * 1.5;
      mesh.quad(
        p(x - 0.5, 1.4, d + 0.05),
        p(x + 0.5, 1.4, d + 0.05),
        p(x + 0.5, 2.6, d + 0.05),
        p(x - 0.5, 2.6, d + 0.05),
        slot: 3,
      );
    }
    return mesh;
  }

  static LandMesh rock() {
    final mesh = LandMesh();
    final random = SeededRandom(_seed, stream: 30);
    const sides = 6;
    double near(double size) => size * (0.8 + 0.4 * random.nextDouble());
    List<LandPoint> ring(double radius, double y) => [
      for (var i = 0; i < sides; i++)
        if (near(radius) case final r)
          (
            x: r * math.cos(i * 2 * math.pi / sides),
            y: y + 0.4 * random.nextDouble(),
            z: -r * math.sin(i * 2 * math.pi / sides),
          ),
    ];
    final (low, high) = (ring(2.6, -1), ring(1.7, 1.3));
    const top = (x: 0.2, y: 2.3, z: -0.1);
    for (var i = 0; i < sides; i++) {
      final next = (i + 1) % sides;
      mesh
        ..quad(
          low[i],
          low[next],
          high[next],
          high[i],
          slot: i.isEven ? 0 : 2,
          shades: const [0.6, 0.6, 1, 1],
        )
        ..face(high[i], high[next], top, slot: 1);
    }
    return mesh;
  }

  /// How far below the middle of a pane a gate goes, into the ground.
  static const _foot = -17.0;

  /// Two posts with a beam over the pane, from which it hangs.
  static LandMesh portal() {
    final mesh = LandMesh();
    LandPoint p(double x, double y, [double z = 0]) => (x: x, y: y, z: z);
    for (final side in [-1.0, 1.0]) {
      mesh
        ..bar(p(side * 4.6, _foot), p(side * 4.2, 4.9), 0.34, slot: 0)
        ..bar(p(side * 1.1, 4.3), p(side * 0.9, 2.9), 0.09, slot: 2)
        ..bar(p(side * 4.3, 0.9), p(side * 3, 0.5), 0.09, slot: 2);
    }
    return mesh
      ..bar(p(-5.3, 4.35), p(5.3, 4.35), 0.36, slot: 0)
      ..bar(p(-5.4, 4.58), p(5.4, 4.58), 0.2, slot: 1);
  }

  /// One tall mast on a [side], with an arm from which the pane hangs.
  static LandMesh mast(int side) {
    final mesh = LandMesh();
    LandPoint p(double x, double y) => (x: side * x, y: y, z: 0);
    return mesh
      ..bar(p(5.2, _foot), p(4.5, 6.6), 0.42, slot: 0)
      ..bar(p(5, 4.6), p(-1.6, 5.6), 0.28, slot: 0)
      ..bar(p(4.5, 6.5), p(-1.4, 5.6), 0.08, slot: 2)
      ..bar(p(1.2, 5.1), p(0.9, 2.9), 0.09, slot: 2)
      ..bar(p(-1.2, 5.5), p(-0.9, 2.9), 0.09, slot: 2)
      ..bar(p(4.8, -0.6), p(3, -0.4), 0.09, slot: 2);
  }
}

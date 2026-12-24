import 'dart:math' as math;
import 'dart:ui';

/// What covers the ground of a world, seen from the side.
enum Ground { river, waves, cracks, rings, rays, boards, dots }

/// The first landmark of a world as a flat drawing, for a world without a
/// picture of Home. After the tables in `docs/style.md`.
///
/// It stands on 0,0 and is 100 high, so y goes from 0 up to -100.
class Landmark {
  Landmark._(
    this.ground, {
    required String body,
    String glow = '',
    String lines = '',
    String second = '',
    this.isSoft = false,
  }) : body = _parse(body),
       glow = _parse(glow),
       lines = _parse(lines),
       dots = _parse(lines, dots: true),
       second = _parse(second),
       secondDots = _parse(second, dots: true);

  /// The landmark of [world], from 1.
  factory Landmark.of(int world) => _landmarks[world - 1];

  final Ground ground;

  /// The dark shape.
  final Path body;

  /// Large glowing areas on it.
  final Path glow;

  /// Whether [glow] has no edge, as light inside a cloud.
  final bool isSoft;

  /// Thin glowing lines, and small glowing things.
  final Path lines;
  final Path dots;

  /// The same in the second light.
  final Path second;
  final Path secondDots;

  /// The height of an oval that is still a dot and not a line.
  static const _dot = 3.0;

  /// Reads a path, or only its [dots]. M, L, C, Q and Z are those of SVG. E is
  /// an oval: its middle and its two radii. G is a wheel with teeth: middle,
  /// radius and number of teeth. S is a coil: middle, radius and number of
  /// turns.
  static Path _parse(String text, {bool dots = false}) {
    final path = Path();
    final small = Path();
    if (text.isEmpty) return path;
    final parts = text.split(' ');
    var at = 0;
    double next() => double.parse(parts[at++]);
    while (at < parts.length) {
      switch (parts[at++]) {
        case 'M':
          path.moveTo(next(), next());
        case 'L':
          path.lineTo(next(), next());
        case 'Q':
          path.quadraticBezierTo(next(), next(), next(), next());
        case 'C':
          path.cubicTo(next(), next(), next(), next(), next(), next());
        case 'Z':
          path.close();
        case 'E':
          final oval = Rect.fromCenter(
            center: Offset(next(), next()),
            width: 2 * next(),
            height: 2 * next(),
          );
          if (dots) {
            if (oval.height <= 2 * _dot) small.addOval(oval);
          } else {
            path.addOval(oval);
          }
        case 'G':
          final middle = Offset(next(), next());
          final radius = next();
          final teeth = next().toInt();
          path.addPolygon([
            for (var i = 0; i < teeth * 4; i++)
              middle +
                  Offset.fromDirection(
                    i * math.pi / 2 / teeth,
                    i % 4 < 2 ? radius : radius * 0.86,
                  ),
          ], true);
        case 'S':
          final middle = Offset(next(), next());
          final radius = next();
          final turns = next();
          path.addPolygon([
            for (var i = 0; i <= 90; i++)
              middle +
                  Offset.fromDirection(
                    0.6 + i / 90 * turns * 2 * math.pi,
                    radius * math.pow(1 - i / 90, 0.8).toDouble(),
                  ),
          ], false);
        case final other:
          throw FormatException('Unknown command', other);
      }
    }
    return dots ? small : path;
  }

  static final List<Landmark> _landmarks = [
    // Cloud tower.
    Landmark._(
      Ground.waves,
      body:
          'E 0 -16 48 16 E -22 -36 26 18 E 20 -40 28 20 E -6 -60 28 19 '
          'E 14 -76 18 15 E 2 -88 13 11',
      glow:
          'E 0 -5 38 4 E -24 -23 18 4 E 24 -25 18 4 E -14 -47 17 4 '
          'E 18 -65 12 3',
      isSoft: true,
      lines:
          'M -46 -12 Q -30 1 0 0 Q 30 1 46 -12 M -46 -30 Q -34 -19 -14 -20 '
          'M 0 -24 Q 26 -17 46 -32 M -32 -52 Q -20 -42 2 -43 '
          'M 6 -64 Q 20 -58 31 -70',
      second: 'E -38 -92 1 1 E 44 -84 1.2 1.2 E 34 -98 0.8 0.8',
    ),
    // Giant mushroom.
    Landmark._(
      Ground.river,
      body:
          'M -7 0 C -10 -30 -4 -46 -6 -70 L 6 -70 C 6 -46 9 -30 9 0 Z '
          'M -46 -64 C -42 -92 -16 -100 0 -100 C 16 -100 42 -92 46 -64 '
          'Q 0 -54 -46 -64 Z',
      glow: 'M -46 -64 Q 0 -54 46 -64 Q 0 -73 -46 -64 Z',
      lines:
          'M -46 -64 Q 0 -54 46 -64 E -20 -84 5 3 E 6 -91 6 3 E 26 -79 4 3 '
          'E -34 -74 3 2 E 12 -79 3 2',
      second: 'E -28 -40 1 1 E 26 -34 1.2 1.2 E 18 -48 0.8 0.8 E -20 -20 1 1',
    ),
    // Stilt house.
    Landmark._(
      Ground.boards,
      body:
          'M -29 0 L -26 0 L -21 -46 L -25 -46 Z M 29 0 L 26 0 L 21 -46 '
          'L 25 -46 Z M -9 0 L -6 0 L -6 -46 L -9 -46 Z M 9 0 L 6 0 L 6 -46 '
          'L 9 -46 Z M -36 -42 L 36 -42 L 36 -46 L -36 -46 Z '
          'M -26 -46 L 26 -46 L 24 -70 L -24 -70 Z '
          'M -38 -66 Q -14 -76 0 -100 Q 14 -76 38 -66 Z',
      lines:
          'M -18 -64 L -7 -64 L -7 -52 L -18 -52 Z M 7 -64 L 18 -64 '
          'L 18 -52 L 7 -52 Z',
      glow:
          'M -18 -64 L -7 -64 L -7 -52 L -18 -52 Z M 7 -64 L 18 -64 '
          'L 18 -52 L 7 -52 Z',
      second: 'M -16 3 L -8 3 M 8 3 L 16 3 M -14 7 L -10 7 M 10 7 L 14 7',
    ),
    // Leaning sea stack.
    Landmark._(
      Ground.waves,
      body:
          'M -34 0 L -24 -36 L -19 -40 L -12 -76 L -16 -94 L 20 -100 '
          'L 34 -92 L 28 -62 L 33 -56 L 32 -24 L 38 0 Z',
      lines:
          'M -46 -2 Q -34 -9 -22 -3 Q -8 4 6 -3 Q 22 -9 34 -2 Q 42 3 50 -2 '
          'M -24 -36 Q -8 -30 4 -35 Q 18 -40 32 -34 M -12 -76 Q 8 -70 29 -76',
    ),
    // Black spire.
    Landmark._(
      Ground.cracks,
      body:
          'M -32 0 L -24 -34 L -18 -28 L -10 -66 L -6 -60 L 2 -100 '
          'L 9 -58 L 13 -64 L 20 -30 L 25 -40 L 34 0 Z',
      lines:
          'M 2 -86 L -2 -64 L 5 -48 L -3 -26 L 2 -2 M -2 -64 L -9 -44 '
          'L -7 -32 M 5 -48 L 14 -30 L 11 -10 M -3 -26 L -16 -12 '
          'L -15 -2 M 14 -30 L 22 -18',
      second: 'E -22 -58 1 1 E 24 -72 1.2 1.2 E 14 -88 0.8 0.8 E -12 -84 1 1',
    ),
    // Planet with a ring.
    Landmark._(
      Ground.rings,
      body: 'E 0 -56 31 31',
      glow: 'M -22 -78 C -42 -60 -36 -32 -8 -26 C -26 -38 -34 -58 -22 -78 Z',
      lines:
          'M -26 -46 C -58 -28 -48 -24 -14 -38 C 14 -49 40 -66 46 -76 '
          'C 50 -84 40 -82 26 -73',
      second: 'M -20 -80 C -4 -92 24 -84 30 -62 E 42 -30 2.5 2.5',
    ),
    // Ice needle.
    Landmark._(
      Ground.cracks,
      body:
          'M -17 0 L -12 -62 L 0 -100 L 10 -66 L 17 0 Z M -40 0 L -34 -40 '
          'L -25 -60 L -17 -34 L -14 0 Z M 14 0 L 20 -34 L 29 -48 L 36 -28 '
          'L 42 0 Z',
      glow: 'M -5 -4 L -4 -60 L 0 -86 L 4 -60 L 6 -4 Z',
      lines:
          'M 0 -100 L -4 -60 L -5 0 M -25 -60 L -26 0 M 29 -48 L 27 0 '
          'M -12 -62 L -4 -60 L 10 -66',
    ),
    // Wheel tower.
    Landmark._(
      Ground.rings,
      body:
          'M -18 0 L -9 -60 L 9 -60 L 18 0 Z G 0 -66 34 14 G 30 -26 18 10 '
          'G -30 -18 15 9',
      lines:
          'E 0 -66 23 23 E 0 -66 5 5 M 0 -61 L 0 -43 M 0 -71 L 0 -89 '
          'M 5 -66 L 23 -66 M -5 -66 L -23 -66 E 30 -26 11 11',
      second: 'E -30 -18 4 4 E 30 -26 3 3',
    ),
    // Tall mirror slab.
    Landmark._(
      Ground.rings,
      body:
          'M -26 0 L -26 -95 L 2 -100 L 2 0 Z M 9 0 L 9 -64 L 31 -68 '
          'L 31 0 Z M -44 0 L -44 -42 L -32 -44 L -32 0 Z',
      glow: 'M -22 -90 L -8 -92 L -22 -34 Z M 13 -60 L 22 -62 L 13 -26 Z',
      lines:
          'M -26 0 L -26 -95 L 2 -100 L 2 0 M 9 0 L 9 -64 L 31 -68 L 31 0 '
          'M -44 0 L -44 -42 L -32 -44 L -32 0',
    ),
    // Flat-topped cloud.
    Landmark._(
      Ground.waves,
      body:
          'M -50 -80 C -42 -94 -18 -92 0 -96 C 22 -100 46 -92 50 -82 '
          'C 42 -72 24 -74 18 -64 C 14 -54 14 -46 4 -44 C -10 -42 -14 -52 '
          '-16 -62 C -20 -74 -42 -70 -50 -80 Z',
      glow: 'E -14 -78 13 8 E 4 -72 13 14 E 22 -82 14 6 E 2 -56 7 7',
      isSoft: true,
      lines: 'M 3 -46 L -7 -26 L 3 -28 L -5 0 M 0 -27 L 10 -14',
      second: 'M -48 -82 C -40 -93 -18 -91 0 -95 C 20 -99 42 -92 48 -84',
    ),
    // Giant jellyfish.
    Landmark._(
      Ground.dots,
      body:
          'M -38 -60 C -38 -88 -18 -100 0 -100 C 18 -100 38 -88 38 -60 '
          'Q 32 -54 26 -60 Q 19 -54 13 -60 Q 6 -54 0 -60 Q -6 -54 -13 -60 '
          'Q -19 -54 -26 -60 Q -32 -54 -38 -60 Z',
      glow: 'M -21 -64 C -21 -82 -11 -89 0 -89 C 11 -89 21 -82 21 -64 Z',
      lines:
          'M -38 -60 C -38 -88 -18 -100 0 -100 C 18 -100 38 -88 38 -60 '
          'Q 32 -54 26 -60 Q 19 -54 13 -60 Q 6 -54 0 -60 Q -6 -54 -13 -60 '
          'Q -19 -54 -26 -60 Q -32 -54 -38 -60 '
          'M -30 -56 C -38 -38 -24 -28 -34 -4 M -18 -56 C -24 -38 -10 -26 -18 '
          '-2 M -6 -56 C -2 -38 -12 -26 -4 -6 M 7 -56 C 2 -36 14 -28 6 0 '
          'M 19 -56 C 26 -40 12 -28 22 -8 M 30 -56 C 36 -40 26 -28 34 -12',
      second: 'E -44 -22 1.4 1.4 E 44 -34 1.4 1.4 E 26 -2 1.2 1.2',
    ),
    // Curved glass ribs around the heart.
    Landmark._(
      Ground.rays,
      body:
          'M -4 0 C -56 -26 -52 -86 -8 -100 C -38 -76 -40 -32 2 -4 Z '
          'M 4 0 C 56 -26 52 -86 8 -100 C 38 -76 40 -32 -2 -4 Z',
      glow:
          'M 0 -30 C -22 -46 -22 -68 -9 -68 C -3 -68 0 -64 0 -60 '
          'C 0 -64 3 -68 9 -68 C 22 -68 22 -46 0 -30 Z',
      lines: 'M -8 -100 C -38 -76 -40 -32 2 -4 M 8 -100 C 38 -76 40 -32 -2 -4',
      second:
          'M -42 -56 L -32 -56 M 42 -56 L 32 -56 M -38 -34 L -28 -36 '
          'M 38 -34 L 28 -36 M -37 -78 L -26 -76 M 37 -78 L 26 -76',
    ),
    // Dome on columns.
    Landmark._(
      Ground.boards,
      body:
          'M -40 0 L 40 0 L 40 -5 L -40 -5 Z M -36 -48 L 36 -48 L 36 -55 '
          'L -36 -55 Z M -30 -55 C -34 -84 -10 -88 0 -100 '
          'C 10 -88 34 -84 30 -55 Z M -33 0 L -27 0 L -27 -50 L -33 -50 Z '
          'M -13 0 L -8 0 L -8 -50 L -13 -50 Z M 13 0 L 8 0 L 8 -50 '
          'L 13 -50 Z M 33 0 L 27 0 L 27 -50 L 33 -50 Z',
      glow: 'E 0 4 40 4',
      lines: 'M -40 -5 L 40 -5 M -36 -55 L 36 -55',
      second: 'E -20 -40 2.4 3 E 0 -40 2.4 3 E 20 -40 2.4 3',
    ),
    // Great lantern.
    Landmark._(
      Ground.boards,
      body:
          'M -14 -100 L 14 -100 L 14 -92 L -14 -92 Z M -13 -8 L 13 -8 '
          'L 13 0 L -13 0 Z M -14 -92 L 14 -92 L 28 -74 L 24 -62 L 44 -49 '
          'L 24 -36 L 27 -25 L 13 -8 L -13 -8 L -27 -25 L -24 -36 L -44 -49 '
          'L -24 -62 L -28 -74 Z',
      glow:
          'M -14 -92 L 14 -92 L 28 -74 L 24 -62 L 44 -49 L 24 -36 L 27 -25 '
          'L 13 -8 L -13 -8 L -27 -25 L -24 -36 L -44 -49 L -24 -62 '
          'L -28 -74 Z',
      lines:
          'M -28 -74 L 28 -74 M -24 -62 L 24 -62 M -44 -49 L 44 -49 '
          'M -24 -36 L 24 -36 M -27 -25 L 27 -25 M 0 -92 L 9 -74 L 0 -62 '
          'L 12 -49 L 0 -36 L 9 -25 L 0 -8',
    ),
    // Willow.
    Landmark._(
      Ground.river,
      body:
          'M -9 0 C -5 -26 -10 -46 -4 -72 L 6 -72 C 4 -46 7 -26 12 0 Z '
          'E 0 -80 36 17 E -14 -86 20 13 E 16 -87 18 12',
      lines:
          'M -34 -78 C -46 -58 -38 -40 -44 -16 M -25 -70 C -34 -50 -26 -34 '
          '-32 -10 M -15 -66 C -21 -48 -15 -36 -20 -18 M 16 -66 C 22 -48 15 '
          '-36 21 -14 M 26 -70 C 35 -50 27 -34 33 -8 M 35 -78 C 47 -58 39 -40 '
          '45 -20',
      second: 'M -50 -6 L -18 -6 M 14 -3 L 50 -3',
    ),
    // Tent of cloth.
    Landmark._(
      Ground.rays,
      body: 'M 0 -100 C -6 -66 -30 -40 -46 0 L 46 0 C 30 -40 6 -66 0 -100 Z',
      glow: 'M 0 -66 C -4 -42 -12 -22 -20 0 L 20 0 C 12 -22 4 -42 0 -66 Z',
      lines:
          'M 0 -100 C -6 -66 -30 -40 -46 0 Q -38 -8 -33 0 Q -27 -8 -20 0 '
          'C -12 -22 -4 -42 0 -66 C 4 -42 12 -22 20 0 Q 27 -8 33 0 '
          'Q 38 -8 46 0 C 30 -40 6 -66 0 -100',
      second: 'E -36 -40 1.6 3 E 36 -40 1.6 3',
    ),
    // Hive tower.
    Landmark._(
      Ground.dots,
      body:
          'E 0 -11 42 12 E 0 -29 38 12 E 0 -46 32 11 E 0 -61 25 10 '
          'E 0 -75 18 9 E 0 -88 11 10',
      glow:
          'M -8 -16 L -4 -23 L 4 -23 L 8 -16 L 4 -9 L -4 -9 Z '
          'M 14 -34 L 17 -39 L 23 -39 L 26 -34 L 23 -29 L 17 -29 Z '
          'M -22 -38 L -19 -43 L -13 -43 L -10 -38 L -13 -33 L -19 -33 Z '
          'M -4 -56 L -2 -60 L 4 -60 L 7 -56 L 4 -51 L -2 -51 Z',
      lines:
          'M -38 -20 Q 0 -11 38 -20 M -34 -38 Q 0 -29 34 -38 M -27 -54 Q 0 -46 '
          '27 -54 M -20 -68 Q 0 -61 20 -68 M -13 -81 Q 0 -75 13 -81',
      second: 'E -44 -4 2.4 3 E 46 -6 2.4 3',
    ),
    // Giant coil.
    Landmark._(
      Ground.rings,
      body: 'E 0 -48 48 48',
      lines: 'S 0 -48 44 3',
      second:
          'M 46 -38 L 34 -40 M 40 -22 L 29 -29 M 26 -8 L 20 -18 M -46 -40 '
          'L -35 -42 M -38 -78 L -29 -70 M 28 -88 L 21 -78',
    ),
    // Rock arch.
    Landmark._(
      Ground.waves,
      body:
          'M -50 0 C -52 -50 -32 -98 4 -100 C 38 -98 54 -52 50 0 L 27 0 '
          'C 28 -40 18 -64 2 -66 C -14 -64 -24 -40 -21 0 Z',
      lines:
          'M -50 0 C -52 -50 -32 -98 4 -100 C 24 -99 38 -82 45 -58 '
          'M -21 0 C -24 -40 -14 -64 2 -66',
      second: 'E -34 -96 1 1 E 46 -90 1.2 1.2 E 2 -38 0.9 0.9',
    ),
    // Snow-covered fir.
    Landmark._(
      Ground.river,
      body:
          'M -4 0 L 4 0 L 4 -10 L 36 -10 Q 22 -22 16 -38 L 27 -38 '
          'Q 15 -50 11 -65 L 18 -65 Q 6 -78 0 -100 Q -6 -78 -18 -65 '
          'L -11 -65 Q -15 -50 -27 -38 L -16 -38 Q -22 -22 -36 -10 L -4 -10 Z',
      lines:
          'M 18 -65 Q 6 -78 0 -100 Q -6 -78 -18 -65 L -8 -67 L 0 -62 L 8 -67 '
          'L 18 -65 '
          'M -27 -38 L -12 -41 L 0 -35 L 12 -41 L 27 -38 M -36 -10 L -18 -14 '
          'L 0 -8 L 18 -14 L 36 -10',
    ),
    // Lattice mast.
    Landmark._(
      Ground.boards,
      body:
          'M -20 0 L -16 0 L -3 -92 L 3 -92 L 16 0 L 20 0 L 5 -96 L -5 -96 Z '
          'M -30 -60 L 30 -60 L 30 -63 L -30 -63 Z M -20 -80 L 20 -80 '
          'L 20 -83 L -20 -83 Z',
      lines:
          'E 0 -98 2.4 2.4 E -30 -65 2 2 E 30 -65 2 2 E -20 -85 1.7 1.7 '
          'E 20 -85 1.7 1.7',
      second:
          'M -17 -4 L 12 -28 L -10 -48 L 8 -68 L -5 -84 M 17 -4 L -12 -28 '
          'L 10 -48 L -8 -68 L 5 -84 M -30 -61 Q -44 -48 -60 -46 '
          'M 30 -61 Q 44 -48 60 -46',
    ),
    // Bellflowers on bent stems.
    Landmark._(
      Ground.dots,
      body:
          'M -2 0 C -8 -36 -22 -66 4 -88 C 14 -96 24 -96 28 -88 L 26 -86 '
          'C 22 -92 14 -92 6 -85 C -16 -64 -3 -36 3 0 Z '
          'M -3 0 C -6 -20 -20 -40 -26 -58 L -24 -59 C -16 -40 -2 -20 1 0 Z '
          'M 16 -86 C 18 -94 38 -94 40 -86 C 40 -72 44 -64 51 -57 Q 28 -49 5 '
          '-57 C 12 -64 16 -72 16 -86 Z M -36 -56 C -34 -62 -18 -62 -16 -56 '
          'C -16 -46 -13 -40 -8 -35 Q -26 -29 -44 -35 C -39 -40 -36 -46 -36 '
          '-56 Z',
      glow:
          'M 18 -80 C 18 -90 38 -90 38 -80 C 39 -70 42 -63 48 -58 Q 28 -52 8 '
          '-58 C 14 -63 18 -70 18 -80 Z M -34 -52 C -33 -58 -19 -58 -18 -52 '
          'C -18 -45 -15 -40 -11 -36 Q -26 -31 -41 -36 C -36 -40 -34 -45 -34 '
          '-52 Z',
      lines: 'M 5 -57 Q 28 -49 51 -57 M -44 -35 Q -26 -29 -8 -35',
      second: 'E 28 -4 1.6 1.6 E -28 -8 1.6 1.6 E 40 -14 1.2 1.2',
    ),
    // Tower of books.
    Landmark._(
      Ground.boards,
      body:
          'M -34 0 L 32 0 L 32 -14 L -34 -14 Z M -28 -14 L 36 -15 L 36 -27 '
          'L -28 -26 Z M -32 -26 L 24 -27 L 25 -42 L -31 -41 Z '
          'M -22 -41 L 30 -43 L 30 -54 L -22 -52 Z M -26 -52 L 18 -53 '
          'L 18 -67 L -26 -66 Z M -18 -66 L 22 -67 L 22 -76 L -18 -75 Z '
          'M -2 -75 L 1 -75 L 1 -90 L -2 -90 Z M -16 -86 L 15 -86 L 8 -100 '
          'L -9 -100 Z',
      glow: 'M -16 -86 L 15 -86 L 8 -100 L -9 -100 Z',
      lines: 'M -16 -86 L 15 -86',
      second:
          'M -26 0 L -26 -14 M -22 0 L -22 -14 M 28 -15 L 28 -27 M -24 -26 '
          'L -24 -41 M 22 -43 L 22 -54 M 18 -43 L 18 -54 M -19 -52 L -19 -66 '
          'M 14 -67 L 14 -76',
    ),
    // Sun gate.
    Landmark._(
      Ground.rays,
      body:
          'M -32 0 L -20 0 L -18 -40 L -28 -40 Z M 32 0 L 20 0 L 18 -40 '
          'L 28 -40 Z E 0 -60 27 27',
      lines:
          'E 0 -60 27 27 M 0 -90 L 0 -100 M 15 -86 L 20 -95 M 26 -75 L 35 -80 '
          'M 30 -60 L 40 -60 M 26 -45 L 35 -40 M -15 -86 L -20 -95 M -26 -75 '
          'L -35 -80 M -30 -60 L -40 -60 M -26 -45 L -35 -40',
      second: 'M -36 0 L 36 0 E 0 -60 21 21',
    ),
  ];
}

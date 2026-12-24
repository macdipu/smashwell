import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

/// The well from above, drawn once.
class StillShaft extends StatelessWidget {
  const StillShaft({super.key});

  @override
  Widget build(BuildContext context) => const RepaintBoundary(
    child: CustomPaint(size: Size.infinite, painter: ShaftPainter()),
  );
}

/// The well from above, slowly sinking and turning. Slower with reduced
/// motion.
class MovingShaft extends StatefulWidget {
  const MovingShaft({this.down = 0, super.key});

  /// How far the middle of the well is below that of the screen.
  final double down;

  /// Courses of blocks per second.
  static const speed = 0.22;
  static const reducedSpeed = 0.05;

  @override
  State<MovingShaft> createState() => _MovingShaftState();
}

class _MovingShaftState extends State<MovingShaft>
    with SingleTickerProviderStateMixin {
  /// A longer frame, such as while the first run is prepared behind this
  /// screen, holds the picture instead of making it jump.
  static const _longestFrame = 0.05;

  final ValueNotifier<double> _travel = ValueNotifier(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _speed = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onFrame)..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _speed = MediaQuery.disableAnimationsOf(context)
        ? MovingShaft.reducedSpeed
        : MovingShaft.speed;
  }

  void _onFrame(Duration time) {
    final seconds =
        (time - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = time;
    _travel.value += math.min(seconds, _longestFrame) * _speed;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _travel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: ShaftPainter(travel: _travel, down: widget.down),
    ),
  );
}

/// A shaft of smooth blocks and ledges that fades into the deep.
///
/// The stone is painted once into a picture. Each frame only stretches that
/// picture around the well, which is cheap while the 3D scene is prepared.
class ShaftPainter extends CustomPainter {
  const ShaftPainter({this.travel, this.down = 0}) : super(repaint: travel);

  /// How many courses the viewer has sunk. 0 if this is null.
  final ValueListenable<double>? travel;

  /// How far the middle of the well is below that of the screen.
  final double down;

  static const _courses = 16;

  /// How much each course is further away than the one before.
  static const _step = 0.42;

  /// How far the well turns while one course goes past, in radians.
  static const _turnPerCourse = 0.09;

  /// Slices around the well, and how often the stone picture repeats.
  static const _slices = 60;
  static const _repeats = 2;

  /// The inner side of a ledge, compared with the wall.
  static const _ledge = 0.915;

  /// Morning light on one side of the well and its reflection on the other.
  /// Dark enough for white text.
  static const _warm = Color(0xFF89A0AB);
  static const _cool = Color(0xFF478AB6);
  static const double _warmSide = math.pi * 1.28;

  /// Rows of points down one course: how far down it, how far from the middle,
  /// and where in the picture of the course. The last fades out, so that the
  /// edge of a ledge is smooth.
  static const List<(double, double, double)> _plainRows = [
    (0.0, 1.0, 0.0),
    (0.25, 1.0, 0.25),
    (0.5, 1.0, 0.5),
    (0.75, 1.0, 0.75),
    (1.0, 1.0, 1.0),
  ];
  static const List<(double, double, double)> _ledgeRows = [
    (0.0, 1.0, 0.0),
    (0.25, 1.0, 0.24),
    (0.5, 1.0, 0.48),
    (0.7, 1.0, _Stone.ledgeTop),
    (0.7, _ledge, _Stone.ledgeFace),
    (0.85, _ledge, 0.9),
    (1.0, _ledge, 1.0),
  ];

  /// The same for courses so far away that nobody sees the difference.
  static const _far = 6;
  static const List<(double, double, double)> _farPlainRows = [
    (0.0, 1.0, 0.0),
    (1.0, 1.0, 1.0),
  ];
  static const List<(double, double, double)> _farLedgeRows = [
    (0.0, 1.0, 0.0),
    (0.7, 1.0, _Stone.ledgeTop),
    (0.7, _ledge, _Stone.ledgeFace),
    (1.0, _ledge, 1.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawColor(_floor, BlendMode.src)
      ..translate(size.width / 2, size.height / 2 + down);
    final travelled = travel?.value ?? 0.3;
    final vertices = _mesh(
      travelled,
      size.bottomRight(Offset.zero).distance / 2 * 1.12 + down,
    );
    final stone = _Stone.picture;
    canvas.drawVertices(
      vertices,
      BlendMode.modulate,
      Paint()
        ..shader = ui.ImageShader(
          stone,
          TileMode.clamp,
          TileMode.clamp,
          Matrix4.identity().storage,
          filterQuality: FilterQuality.low,
        ),
    );
    vertices.dispose();
  }

  /// How much daylight reaches a course.
  static double _light(double course) =>
      math.exp(-math.max<double>(0, course) * 0.3);

  static ui.Vertices _mesh(double travelled, double nearest) {
    final first = travelled.floor();
    final rows = <(double, double, double, double)>[];
    // From the far end up, because near ledges hide what is behind them.
    for (var course = first + _courses - 1; course >= first; course--) {
      final away = course - travelled;
      final odd = course.isOdd;
      final near = course - first < _far;
      final shape = odd
          ? (near ? _ledgeRows : _farLedgeRows)
          : (near ? _plainRows : _farPlainRows);
      double radius(double down) => nearest / (1 + (away + down) * _step);
      final (lastDown, lastSide, lastPlace) = shape.last;
      final edge = radius(lastDown) * lastSide;
      double place(double part) => (part + (odd ? 1 : 0)) * _Stone.height / 2;
      rows.add((edge - 1.5, place(lastPlace), _light(away + 1), 0));
      for (final (down, side, part) in shape.reversed) {
        rows.add((radius(down) * side, place(part), _light(away + down), 1));
      }
    }

    const across = _slices + _repeats;
    final positions = Float32List(rows.length * across * 2);
    final places = Float32List(rows.length * across * 2);
    final colors = Int32List(rows.length * across);
    final indices = Uint16List((rows.length - 1) * _slices * 6);
    final turned = travelled * _turnPerCourse;
    final cos = Float64List(across);
    final sin = Float64List(across);
    final warm = Float64List(across);
    final part = Float64List(across);
    for (var i = 0; i < across; i++) {
      // The last slice of one repeat and the first of the next share a place.
      final slice = i - i ~/ (_slices ~/ _repeats + 1);
      final angle = slice * 2 * math.pi / _slices + turned;
      cos[i] = math.cos(angle);
      sin[i] = math.sin(angle);
      warm[i] = 0.5 + 0.5 * math.cos(angle - _warmSide);
      part[i] =
          (i % (_slices ~/ _repeats + 1)) /
          (_slices ~/ _repeats) *
          _Stone.width;
    }
    var point = 0;
    for (final (radius, place, light, opacity) in rows) {
      for (var i = 0; i < across; i++, point++) {
        positions[point * 2] = cos[i] * radius;
        positions[point * 2 + 1] = sin[i] * radius;
        places[point * 2] = part[i];
        places[point * 2 + 1] = place;
        final side = warm[i] * warm[i];
        // The side away from the light is darker, but keeps its shape.
        final lit = light * (0.62 + 0.38 * warm[i]);
        int channel(double deep, double cool, double warm) =>
            ((deep + (cool + (warm - cool) * side - deep) * lit) * 255).round();
        colors[point] =
            (opacity * 255).round() << 24 |
            channel(_floor.r, _cool.r, _warm.r) << 16 |
            channel(_floor.g, _cool.g, _warm.g) << 8 |
            channel(_floor.b, _cool.b, _warm.b);
      }
    }
    var next = 0;
    for (var row = 0; row < rows.length - 1; row++) {
      // Nothing between one course and the one above it.
      if (rows[row + 1].$4 == 0) continue;
      for (var i = 0; i < across - 1; i++) {
        if ((i + 1) % (_slices ~/ _repeats + 1) == 0) continue;
        final a = row * across + i;
        final b = a + across;
        indices
          ..[next++] = a
          ..[next++] = a + 1
          ..[next++] = b
          ..[next++] = a + 1
          ..[next++] = b + 1
          ..[next++] = b;
      }
    }
    return ui.Vertices.raw(
      VertexMode.triangles,
      positions,
      textureCoordinates: places,
      colors: colors,
      indices: Uint16List.sublistView(indices, 0, next),
    );
  }

  /// What the wall fades to.
  static const _floor = Color(0xFF07131C);

  @override
  bool shouldRepaint(ShaftPainter oldDelegate) =>
      oldDelegate.travel != travel || oldDelegate.down != down;
}

/// The picture of two courses of stone: a plain one, and one that ends in a
/// ledge. It has no colour of its own, and its left and right side fit
/// together.
abstract final class _Stone {
  static const width = 1600.0;
  static const height = 800.0;

  /// Where the ledge begins in its course, and where its inner side does.
  static const ledgeTop = 0.7;
  static const ledgeFace = 0.8;

  static const _blocks = 5;

  static final ui.Image picture = _paint();

  static ui.Image _paint() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..clipRect(const Rect.fromLTWH(0, 0, width, height))
      ..drawColor(_grey(0.13), BlendMode.src);
    const course = height / 2;
    const block = width / _blocks;
    for (var i = 0; i < _blocks; i++) {
      _paintBlock(
        canvas,
        Rect.fromLTWH(i * block, 0, block, course),
        kind: i,
        tone: const [0.86, 0.72, 0.95, 0.78, 0.9][i],
      );
    }
    // Half a block further, and one more for the seam.
    for (var i = -1; i < _blocks; i++) {
      final wrapped = i % _blocks;
      _paintBlock(
        canvas,
        Rect.fromLTWH((i + 0.5) * block, course, block, course * ledgeTop),
        kind: wrapped + 2,
        tone: const [0.75, 0.92, 0.8, 0.88, 0.7][wrapped],
      );
      _paintLedge(
        canvas,
        Rect.fromLTRB(
          (i + 0.5) * block,
          course * (1 + ledgeTop),
          (i + 1.5) * block,
          height,
        ),
        tone: const [0.95, 0.85, 1.0, 0.88, 0.93][wrapped],
      );
    }
    // What hangs above keeps the light off the top of each course.
    _shadow(canvas, 0, 74, 0.72);
    _shadow(canvas, course, 34, 0.5);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(width.toInt(), height.toInt());
    picture.dispose();
    return image;
  }

  static Color _grey(double light) {
    final value = light.clamp(0.0, 1.0);
    return Color.from(alpha: 1, red: value, green: value, blue: value);
  }

  static void _shadow(Canvas canvas, double top, double length, double dark) =>
      canvas.drawRect(
        Rect.fromLTWH(0, top, width, length),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, top),
            Offset(0, top + length),
            [Color.fromRGBO(0, 0, 0, dark), const Color(0x00000000)],
          ),
      );

  static Paint _down(Rect rect, List<double> lights, [List<double>? stops]) =>
      Paint()
        ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [
          for (final light in lights) _grey(light),
        ], stops ?? const [0, 0.5, 1]);

  static void _paintBlock(
    Canvas canvas,
    Rect space, {
    required int kind,
    required double tone,
  }) {
    final rect = space.deflate(7);
    const corner = Radius.circular(34);
    // The rounded edge: lit above, in shade below.
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, corner),
      _down(rect, [tone * 1.1, tone * 0.62, tone * 0.34]),
    );
    final face = rect.deflate(13);
    const inner = Radius.circular(24);
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(face, inner),
        _down(face, [tone * 0.92, tone * 0.76, tone * 0.62]),
      )
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(face, inner));
    // Polished: a broad soft reflection and a narrow one beside it.
    final light = Paint()..color = Color.fromRGBO(255, 255, 255, 0.07 * tone);
    for (final (from, wide) in const [(0.12, 0.3), (0.5, 0.08)]) {
      final x = face.left + face.width * from + kind * 11;
      final slant = face.height * 0.5;
      canvas.drawPath(
        Path()..addPolygon([
          Offset(x + slant, face.top),
          Offset(x + slant + face.width * wide, face.top),
          Offset(x + face.width * wide, face.bottom),
          Offset(x, face.bottom),
        ], true),
        light,
      );
    }
    canvas
      ..restore()
      // The light line along the upper edge.
      ..drawLine(
        face.topLeft + const Offset(24, -5),
        face.topRight + const Offset(-24, -5),
        Paint()
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = _grey(tone * 1.25),
      );
    if (kind % 5 == 1) {
      // A niche: dark above, with light on its sill.
      final niche = Rect.fromCenter(
        center: face.center,
        width: face.width * 0.5,
        height: face.height * 0.5,
      );
      const round = Radius.circular(20);
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(niche.inflate(7), round),
          _down(niche, [tone * 0.5, tone * 0.7, tone * 1.1]),
        )
        ..drawRRect(
          RRect.fromRectAndRadius(niche, round),
          _down(niche, const [0.1, 0.24, 0.46]),
        );
    } else if (kind % 5 == 3) {
      // A groove all along it.
      final groove = Rect.fromLTWH(
        face.left,
        face.top + face.height * 0.62,
        face.width,
        15,
      );
      canvas.drawRect(
        groove,
        _down(groove, [tone * 0.22, tone * 0.4, tone], const [0, 0.6, 1]),
      );
    }
  }

  static void _paintLedge(Canvas canvas, Rect space, {required double tone}) {
    final top = Rect.fromLTRB(
      space.left + 4,
      space.top,
      space.right - 4,
      space.top + height / 2 * (ledgeFace - ledgeTop),
    );
    final side = Rect.fromLTRB(
      space.left + 4,
      top.bottom,
      space.right - 4,
      space.bottom,
    );
    canvas
      // Darker towards the wall.
      ..drawRect(top, _down(top, [tone * 0.3, tone * 0.85, tone * 1.05]))
      ..drawRect(
        side,
        _down(
          side,
          [tone * 1.15, tone * 0.72, tone * 0.62, tone * 0.24],
          const [0, 0.16, 0.7, 1],
        ),
      );
  }
}

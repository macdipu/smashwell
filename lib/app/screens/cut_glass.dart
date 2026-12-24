import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// How a kind of glass looks where its cut edges face the light, stand beside
/// it and turn away from it.
class GlassTone {
  const GlassTone({
    required this.light,
    required this.middle,
    required this.shade,
  });

  final Color light;
  final Color middle;
  final Color shade;

  /// Clear glass that is full of light.
  static const ice = GlassTone(
    light: Color(0xFFFFFFFF),
    middle: Color(0xFF8CCBEE),
    shade: Color(0xFF1F5A82),
  );

  /// The glass of the main button.
  static const amber = GlassTone(
    light: Color(0xFFFFF9EC),
    middle: Color(0xFFF6C177),
    shade: Color(0xFFB06A24),
  );

  /// The dark glass of everything quiet.
  static const smoke = GlassTone(
    light: Color(0xF2D6EEFC),
    middle: Color(0x996FA5C6),
    shade: Color(0x99315A74),
  );

  /// For a warning.
  static const red = GlassTone(
    light: Color(0xFFFFD6D1),
    middle: Color(0xCCFF8A80),
    shade: Color(0x99A2433C),
  );

  /// The colour of a cut whose outer side faces [outward], a unit vector.
  Color facing(Offset outward) {
    // The light comes from above, a little from the left.
    final lit = outward.dx * -0.42 + outward.dy * -0.91;
    return lit > 0
        ? Color.lerp(middle, light, lit)!
        : Color.lerp(middle, shade, -lit)!;
  }
}

/// The direction into the glass from the side that goes from [a] to [b]. An
/// outline runs clockwise, and a hole in it runs the other way.
Offset _inward(Offset a, Offset b) {
  final along = b - a;
  return Offset(-along.dy, along.dx) / along.distance;
}

/// [outline] moved into the glass by [by], with sharp corners.
List<Offset> insetOutline(List<Offset> outline, double by) {
  final count = outline.length;
  return [
    for (var i = 0; i < count; i++)
      () {
        final before = _inward(outline[(i - 1 + count) % count], outline[i]);
        final after = _inward(outline[i], outline[(i + 1) % count]);
        final both = before + after;
        final reach = 1 + before.dx * after.dx + before.dy * after.dy;
        // A very sharp corner would reach far too deep.
        return outline[i] + both * (by / math.max(reach, 0.35));
      }(),
  ];
}

Path outlinePath(Iterable<List<Offset>> outlines) {
  final path = Path()..fillType = PathFillType.evenOdd;
  for (final outline in outlines) {
    path.addPolygon(outline, true);
  }
  return path;
}

/// Draws the slanted cut along the inside of [outline], [width] wide. Each
/// side of it catches the light in its own way.
void paintCut(
  Canvas canvas,
  List<Offset> outline,
  double width,
  GlassTone tone,
) {
  final inner = insetOutline(outline, width);
  final paint = Paint();
  for (var i = 0; i < outline.length; i++) {
    final next = (i + 1) % outline.length;
    canvas.drawPath(
      Path()
        ..addPolygon([outline[i], outline[next], inner[next], inner[i]], true),
      paint..color = tone.facing(-_inward(outline[i], outline[next])),
    );
  }
}

/// The sides of a slab of glass that is seen a little from below: [outline]
/// drawn out along [toBack], which may differ from corner to corner.
void paintThickness(
  Canvas canvas,
  List<Offset> outline,
  Offset Function(Offset corner) toBack, {
  required Color front,
  required Color back,
}) {
  for (var i = 0; i < outline.length; i++) {
    final a = outline[i];
    final b = outline[(i + 1) % outline.length];
    final outward = -_inward(a, b);
    final depth = toBack(a);
    // Only sides that turn towards the viewer.
    if (outward.dx * depth.dx + outward.dy * depth.dy <= 0) continue;
    final farA = a + depth;
    final farB = b + toBack(b);
    final path = Path()..addPolygon([a, b, farB, farA], true);
    final middle = (a + b) / 2;
    canvas
      ..drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            middle,
            middle + outward * (outward.dx * depth.dx + outward.dy * depth.dy),
            [front, back],
          ),
      )
      ..drawLine(
        farA,
        farB,
        Paint()
          ..strokeWidth = 1
          ..color = back,
      );
  }
}

/// The corners of a rectangle whose corners are cut off by [cut].
List<Offset> cutCorners(Rect rect, double cut) => [
  rect.topLeft + Offset(cut, 0),
  rect.topRight - Offset(cut, 0),
  rect.topRight + Offset(0, cut),
  rect.bottomRight - Offset(0, cut),
  rect.bottomRight - Offset(cut, 0),
  rect.bottomLeft + Offset(cut, 0),
  rect.bottomLeft - Offset(0, cut),
  rect.topLeft + Offset(0, cut),
];

/// Draws what [painter] paints once into a picture, and then only shows that
/// picture. For drawings with many parts above a well that moves.
class PreparedPicture extends StatefulWidget {
  const PreparedPicture({
    required this.painter,
    this.bleed = 0,
    this.detail = 1,
    super.key,
  });

  final CustomPainter painter;

  /// How far [painter] may paint outside its size.
  final double bleed;

  /// Pixels of the picture for each pixel of the screen, along each side. More
  /// than 1 keeps small shapes sharp while the picture moves or grows.
  final double detail;

  @override
  State<PreparedPicture> createState() => _PreparedPictureState();
}

class _PreparedPictureState extends State<PreparedPicture> {
  final _Prepared _prepared = _Prepared();

  @override
  void didUpdateWidget(PreparedPicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.bleed != oldWidget.bleed ||
        widget.painter.runtimeType != oldWidget.painter.runtimeType ||
        widget.painter.shouldRepaint(oldWidget.painter)) {
      _prepared.drop();
    }
  }

  @override
  void dispose() {
    _prepared.drop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _PreparedPainter(
      _prepared,
      widget.painter,
      widget.bleed,
      MediaQuery.devicePixelRatioOf(context) * widget.detail,
    ),
  );
}

class _Prepared {
  ui.Image? _image;
  (Size, double)? _madeFor;

  void drop() {
    _image?.dispose();
    _image = null;
  }

  ui.Image show(CustomPainter painter, Size size, double bleed, double ratio) {
    final kept = _image;
    if (kept != null && _madeFor == (size, ratio)) return kept;
    drop();
    final area = Offset.zero & size;
    final outer = area.inflate(bleed);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(ratio)
      ..translate(-outer.left, -outer.top);
    painter.paint(canvas, size);
    final picture = recorder.endRecording();
    _madeFor = (size, ratio);
    final made = _image = picture.toImageSync(
      math.max(1, (outer.width * ratio).ceil()),
      math.max(1, (outer.height * ratio).ceil()),
    );
    picture.dispose();
    return made;
  }
}

class _PreparedPainter extends CustomPainter {
  const _PreparedPainter(this.prepared, this.painter, this.bleed, this.ratio);

  final _Prepared prepared;
  final CustomPainter painter;
  final double bleed;
  final double ratio;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final image = prepared.show(painter, size, bleed, ratio);
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Offset(-bleed, -bleed) & Size(image.width / ratio, image.height / ratio),
      Paint()..filterQuality = FilterQuality.low,
    );
  }

  @override
  bool shouldRepaint(_PreparedPainter oldDelegate) =>
      oldDelegate.ratio != ratio ||
      oldDelegate.bleed != bleed ||
      oldDelegate.painter.runtimeType != painter.runtimeType ||
      painter.shouldRepaint(oldDelegate.painter);
}

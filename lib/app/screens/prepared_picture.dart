import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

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

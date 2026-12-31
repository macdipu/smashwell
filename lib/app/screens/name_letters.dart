import 'dart:math' as math;
import 'dart:ui';

import 'package:material_ui/material_ui.dart' show EdgeInsets;

/// How the lines of the name bend at a corner.
enum _Corner { sharp, round, cut }

/// What stands at the loose ends of the lines.
enum _End { none, foot, slant, dot, curl }

/// The letter style of one world, after "Buttons and letters" in
/// `docs/style-old.md`.
class _Style {
  const _Style({
    this.corner = _Corner.round,
    this.bend = 24,
    this.wide = 1,
    this.weight = 8,
    this.slant = 0,
    this.end = _End.none,
    this.broken = false,
    this.uneven = false,
    this.carved = false,
    this.rays = false,
  });

  final _Corner corner;

  /// How far from a corner the bend begins.
  final double bend;

  /// How wide the letters are.
  final double wide;
  final double weight;

  /// How far the top leans to the right, as a share of the height.
  final double slant;
  final _End end;
  final bool broken;
  final bool uneven;

  /// Whether a second line runs inside the letters.
  final bool carved;
  final bool rays;
}

/// World 1 first.
const List<_Style> _styles = [
  _Style(bend: 30, weight: 13),
  _Style(),
  _Style(corner: _Corner.sharp),
  _Style(bend: 31, wide: 1.06),
  _Style(corner: _Corner.sharp, weight: 9, broken: true),
  _Style(bend: 30, wide: 1.25),
  _Style(corner: _Corner.sharp, weight: 5.5),
  _Style(corner: _Corner.sharp, wide: 1.25, weight: 9),
  _Style(corner: _Corner.sharp, wide: 0.72, weight: 5.5),
  _Style(corner: _Corner.sharp, slant: 0.24),
  _Style(bend: 27, wide: 0.94),
  _Style(corner: _Corner.cut, bend: 30, wide: 0.95, weight: 7),
  _Style(bend: 22, wide: 1.2, weight: 9),
  _Style(corner: _Corner.cut, bend: 13),
  _Style(uneven: true),
  _Style(bend: 20, weight: 5.5, end: _End.foot),
  _Style(corner: _Corner.cut, bend: 21, weight: 9),
  _Style(bend: 14, weight: 14, carved: true),
  _Style(corner: _Corner.sharp, wide: 1.2, end: _End.slant),
  _Style(bend: 26, slant: 0.2),
  _Style(corner: _Corner.sharp, weight: 6.5, end: _End.dot),
  _Style(bend: 28, weight: 7, end: _End.curl),
  _Style(corner: _Corner.sharp, weight: 5.5, end: _End.foot),
  _Style(bend: 10, wide: 0.78, weight: 6.5, rays: true),
];

/// The lines of the letters, as x and y of their points. A letter is 100 high.
const Map<String, (double, List<String>)> _letters = {
  'S': (62, ['60,0 0,0 0,50 62,50 62,100 2,100']),
  'M': (84, ['0,100 0,0 42,58 84,0 84,100']),
  'A': (80, ['0,100 40,0 80,100', '15,68 65,68']),
  'H': (64, ['0,0 0,100', '64,0 64,100', '0,50 64,50']),
  'W': (104, ['0,0 24,100 52,38 80,100 104,0']),
  'E': (58, ['58,0 0,0 0,100 58,100', '0,50 50,50']),
  'L': (54, ['0,0 0,100 54,100']),
};

/// SMASHWELL as lines, in the letters of one world.
class NameLetters {
  NameLetters._(this._style) {
    var left = 0.0;
    for (final (i, name) in _name.split('').indexed) {
      final (width, strokes) = _letters[name]!;
      final wide = width * _style.wide;
      final wave = _style.uneven ? const [-4.0, 5.0, -1.0, 4.0][i % 4] : 0.0;
      Offset place(Offset point) => Offset(
        left + point.dx * _style.wide + (100 - point.dy) * _style.slant,
        point.dy + wave,
      );
      for (final stroke in strokes) {
        _addStroke([
          for (final point in stroke.split(' '))
            if (point.split(',') case [final x, final y])
              place(Offset(double.parse(x), double.parse(y))),
        ]);
      }
      if (_style.rays) {
        for (final (dx, high) in const [(0.2, 9.0), (0.5, 15.0), (0.8, 9.0)]) {
          rays
            ..moveTo(left + wide * (dx * 1.1 - 0.05), -13)
            ..lineTo(left + wide * (dx * 1.3 - 0.15), -13 - high);
        }
      }
      places.add(Rect.fromLTWH(left, wave, wide, 100));
      left += wide + _space;
    }
    size = _around.inflateSize(Size(left - _space + 100 * _style.slant, 100));
  }

  /// The letters of [world], from 1.
  factory NameLetters.of(int world) =>
      _made[world] ??= NameLetters._(_styles[world - 1]);

  static final Map<int, NameLetters> _made = {};
  static const _name = 'SMASHWELL';
  static const _space = 27.0;

  /// Room for thick lines, feet and rays.
  static const _around = EdgeInsets.fromLTRB(8, 34, 8, 12);

  final _Style _style;

  /// In units of the letters, with room around them.
  late final Size size;
  final Path _lines = Path();
  final Path rays = Path();

  /// The room of each letter, before [origin] is added.
  final List<Rect> places = [];

  /// Where the first letter begins in [size].
  Offset get origin => Offset(_around.left, _around.top);

  Path get lines => _lines;
  double get weight => _style.weight;
  bool get isCarved => _style.carved;

  void _addStroke(List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length - 1; i++) {
      final corner = points[i];
      final before = points[i - 1] - corner;
      final after = points[i + 1] - corner;
      // The peaks of M, A and W bend less, or they would lose their shape.
      final open = 1 + _cos(before, after);
      final most = _style.bend * (open > 1.4 ? 0.45 : 1);
      Offset bend(Offset to) =>
          corner + to * (math.min(most, to.distance * 0.5) / to.distance);
      final (from, to) = (bend(before), bend(after));
      switch (_style.corner) {
        case _Corner.sharp:
          path.lineTo(corner.dx, corner.dy);
        case _Corner.round:
          path
            ..lineTo(from.dx, from.dy)
            ..quadraticBezierTo(corner.dx, corner.dy, to.dx, to.dy);
        case _Corner.cut:
          path
            ..lineTo(from.dx, from.dy)
            ..lineTo(to.dx, to.dy);
      }
    }
    path.lineTo(points.last.dx, points.last.dy);
    _lines.addPath(_style.broken ? _break(path) : path, Offset.zero);
    _addEnd(points.first, points[1]);
    _addEnd(points.last, points[points.length - 2]);
  }

  static double _cos(Offset a, Offset b) =>
      (a.dx * b.dx + a.dy * b.dy) / (a.distance * b.distance);

  /// Takes a small piece out of a long line.
  static Path _break(Path whole) {
    final broken = Path();
    for (final part in whole.computeMetrics()) {
      final at = part.length * 0.63;
      if (part.length < 90) {
        broken.addPath(part.extractPath(0, part.length), Offset.zero);
        continue;
      }
      broken
        ..addPath(part.extractPath(0, at - 7), Offset.zero)
        ..addPath(part.extractPath(at + 7, part.length), Offset.zero);
    }
    return broken;
  }

  void _addEnd(Offset end, Offset from) {
    final along = (end - from) / (end - from).distance;
    final isUpright = along.dy.abs() > 0.5;
    switch (_style.end) {
      case _End.none:
        break;
      case _End.foot:
        final side = isUpright ? const Offset(9, 0) : const Offset(0, 9);
        if (isUpright || end.dy < 1 || end.dy > 99) {
          _lines
            ..moveTo(end.dx - side.dx, end.dy - side.dy)
            ..lineTo(end.dx + side.dx, end.dy + side.dy);
        }
      case _End.slant:
        if (isUpright) break;
        final up = end.dy > 50 ? -13.0 : 13.0;
        _lines
          ..moveTo(end.dx, end.dy)
          ..lineTo(end.dx + 9 * along.dx, end.dy + up);
      case _End.dot:
        _lines.addOval(Rect.fromCircle(center: end, radius: 5));
      case _End.curl:
        if (isUpright) break;
        final turn = end.dy > 50 ? -1.0 : 1.0;
        final side = along.dx.sign;
        _lines
          ..moveTo(end.dx, end.dy)
          ..cubicTo(
            end.dx + 14 * side,
            end.dy,
            end.dx + 14 * side,
            end.dy + 17 * turn,
            end.dx + 2 * side,
            end.dy + 15 * turn,
          );
    }
  }
}

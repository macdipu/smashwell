import 'dart:math' as math;
import 'dart:typed_data';

import 'package:smashwell/render/scene_mesh.dart';

/// Simple flat shapes of light, seen from above. They are made here because
/// they are too simple for a file.
abstract final class LightShapes {
  /// A soft round light, brightest in the middle.
  static SceneMesh disc(double radius) {
    final shape = _Shape()..corner(0, 0, 0, shade: 1);
    const sides = 20;
    for (var i = 0; i < sides; i++) {
      shape
        ..ring(radius, i / sides, shade: 0)
        ..indices.addAll([0, 1 + (i + 1) % sides, 1 + i]);
    }
    return shape.mesh();
  }

  /// A soft light on both sides of the rim of a pane.
  static SceneMesh band({
    required double inner,
    required double middle,
    required double outer,
  }) {
    final shape = _Shape();
    const sides = 32;
    for (final (radius, shade) in [(inner, 0.0), (middle, 1.0), (outer, 0.0)]) {
      for (var i = 0; i < sides; i++) {
        shape.ring(radius, i / sides, shade: shade);
      }
    }
    return (shape..strips(sides, 2)).mesh();
  }

  /// A thin flat ring that glows, [width] wide and inside of [outer].
  static SceneMesh hoop({
    required double outer,
    required double width,
    required double x,
  }) {
    final shape = _Shape();
    const sides = 48;
    for (final radius in [outer - width, outer]) {
      for (var i = 0; i < sides; i++) {
        shape.ring(radius, i / sides, x: x);
      }
    }
    return (shape..strips(sides, 1)).mesh();
  }

  /// A small pyramid that glows, for fireflies and stars.
  static SceneMesh point(double radius) {
    final shape = _Shape()..corner(0, radius, 0);
    for (var i = 0; i < 4; i++) {
      shape
        ..ring(radius, i / 4)
        ..indices.addAll([0, 1 + (i + 1) % 4, 1 + i]);
    }
    return shape.mesh();
  }
}

class _Shape {
  final List<double> positions = [];
  final List<double> normals = [];
  final List<double> colors = [];
  final List<int> indices = [];

  void corner(double x, double y, double z, {double shade = 1}) {
    positions.addAll([x, y, z]);
    normals.addAll([0, 1, 0]);
    // In the slot that glows.
    colors.addAll([shade, 0, 1]);
  }

  void ring(double radius, double turn, {double x = 0, double shade = 1}) {
    final angle = turn * 2 * math.pi;
    corner(
      x + radius * math.cos(angle),
      0,
      radius * math.sin(angle),
      shade: shade,
    );
  }

  /// Joins [count] + 1 rings of [sides] corners, from the inside out.
  void strips(int sides, int count) {
    for (var row = 0; row < count; row++) {
      for (var i = 0; i < sides; i++) {
        final (a, b) = (row * sides + i, row * sides + (i + 1) % sides);
        indices.addAll([a, b, a + sides, b, b + sides, a + sides]);
      }
    }
  }

  SceneMesh mesh() => SceneMesh(
    positions: Float32List.fromList(positions),
    normals: Float32List.fromList(normals),
    colors: Float32List.fromList(colors),
    indices: Uint16List.fromList(indices),
  );
}

import 'dart:math' as math;
import 'dart:typed_data';

/// A shape as plain numbers, so that it can be read in the background. No
/// engine type is in here.
class SceneMesh {
  /// Throws an [ArgumentError] if the lists do not fit together.
  SceneMesh({
    required this.positions,
    required this.normals,
    required this.colors,
    required this.indices,
  }) {
    final count = positions.length ~/ 3;
    if (count == 0 || indices.isEmpty || indices.length % 3 != 0) {
      throw ArgumentError('a mesh needs corners and whole triangles');
    }
    if (normals.length != 3 * count || colors.length != 3 * count) {
      throw ArgumentError('every corner needs a normal and a colour');
    }
    for (final index in indices) {
      if (index >= count) throw ArgumentError('there is no corner $index');
    }
    var lowest = double.infinity;
    var highest = double.negativeInfinity;
    var left = double.infinity;
    var reach = 0.0;
    for (var i = 0; i < positions.length; i += 3) {
      final (x, y, z) = (positions[i], positions[i + 1], positions[i + 2]);
      lowest = math.min(lowest, y);
      highest = math.max(highest, y);
      left = math.min(left, x);
      reach = math.max(reach, x * x + z * z);
    }
    low = lowest;
    high = highest;
    inwards = -left;
    around = math.sqrt(reach);
  }

  /// x, y and z of each corner in metres, with y up as in a GLB file.
  final Float32List positions;
  final Float32List normals;

  /// Three numbers from 0 to 1 for each corner, as in `COLOR_0` of an open kit
  /// (docs/assets.md): the baked shadow, the light received, and the colour
  /// slot.
  final Float32List colors;
  final Uint16List indices;

  /// Its lowest and highest y.
  late final double low;
  late final double high;

  /// How far it reaches towards -x, the side that a landmark turns to the shaft.
  late final double inwards;

  /// How far it reaches sideways in any direction.
  late final double around;

  int get triangles => indices.length ~/ 3;
}

import 'dart:convert';
import 'dart:math' as math;

import 'package:smashwell_core/src/sim/shard_layout.dart';

typedef Json = Map<String, dynamic>;

/// One entry of a shard file.
Json shardJson(
  int id,
  List<(double, double)> outline, {
  List<int> neighbours = const [],
  bool touchesRim = false,
}) => {
  'id': id,
  'centre': _areaCentre(outline),
  'outline': [
    for (final (x, z) in outline) [x, z],
  ],
  'neighbours': neighbours,
  'touchesRim': touchesRim,
};

List<double> _areaCentre(List<(double, double)> outline) {
  // Weighs triangles from the first corner, by twice their area.
  final (ax, az) = outline.first;
  var (total, x, z) = (0.0, 0.0, 0.0);
  for (var i = 1; i + 1 < outline.length; i++) {
    final (bx, bz) = outline[i];
    final (cx, cz) = outline[i + 1];
    final area = (bx - ax) * (cz - az) - (cx - ax) * (bz - az);
    total += area;
    x += area * (ax + bx + cx) / 3;
    z += area * (az + bz + cz) / 3;
  }
  return [x / total, z / total];
}

/// A box from ([x0], [z0]) to ([x1], [z1]).
List<(double, double)> box(double x0, double z0, double x1, double z1) => [
  (x0, z0),
  (x1, z0),
  (x1, z1),
  (x0, z1),
];

/// A whole shard file. It goes through text, as in the game.
Json layoutJson(
  List<Json> shards, {
  String type = 'flat',
  int pattern = 1,
  double thickness = 0.05,
}) => jsonDecode(
  jsonEncode({
    'version': 1,
    'name': 'glass_${type}_break_0$pattern',
    'type': type,
    'pattern': pattern,
    'seed': 1,
    'radius': 3.0,
    'thickness': thickness,
    'shards': shards,
  }),
) as Json;

ShardLayout layout(
  List<Json> shards, {
  String type = 'flat',
  int pattern = 1,
  double thickness = 0.05,
}) => ShardLayout.parse(
  jsonEncode(
    layoutJson(shards, type: type, pattern: pattern, thickness: thickness),
  ),
);

/// A 2 m square in the middle (0), held by four pieces: +z (1), +x (2), -z (3)
/// and -x (4). Only those four touch the rim.
List<Json> crossShards() => [
  shardJson(0, box(-1, -1, 1, 1), neighbours: [1, 2, 3, 4]),
  shardJson(
    1,
    [(1, 1), (2, 2), (-2, 2), (-1, 1)],
    neighbours: [0, 2, 4],
    touchesRim: true,
  ),
  shardJson(
    2,
    [(1, -1), (2, -2), (2, 2), (1, 1)],
    neighbours: [0, 1, 3],
    touchesRim: true,
  ),
  shardJson(
    3,
    [(-1, -1), (-2, -2), (2, -2), (1, -1)],
    neighbours: [0, 2, 4],
    touchesRim: true,
  ),
  shardJson(
    4,
    [(-1, 1), (-2, 2), (-2, -2), (-1, -1)],
    neighbours: [0, 1, 3],
    touchesRim: true,
  ),
];

ShardLayout cross({
  String type = 'flat',
  int pattern = 1,
  double thickness = 0.05,
}) => layout(crossShards(), type: type, pattern: pattern, thickness: thickness);

/// Four boxes in a row along x, each 1 m wide from -2 to 2 and held only by the
/// one before it. Only the first touches the rim.
ShardLayout row({int pattern = 1}) => layout([
  for (var i = 0; i < 4; i++)
    shardJson(
      i,
      box(i - 2.0, -1, i - 1.0, 1),
      neighbours: [if (i > 0) i - 1, if (i < 3) i + 1],
      touchesRim: i == 0,
    ),
], pattern: pattern);

/// Rotating glass until the real files exist: 12 pieces between the opening,
/// with its middle 0.45 m from the middle of the pane, and the rim.
ShardLayout rotatingRing({int pattern = 1}) {
  const count = 12;
  const middle = 0.45;
  // As far outside the circle of 0.9 m as inside it.
  final inner = 0.9 * 2 / (1 + math.cos(math.pi / count));
  (double, double) at(double side, {required bool isRim}) {
    final angle = side * 2 * math.pi / count;
    final (cos, sin) = (math.cos(angle), math.sin(angle));
    // To the circle of 3 m around the middle of the pane.
    final reach = isRim
        ? math.sqrt(9 - middle * middle * sin * sin) - middle * cos
        : inner;
    return (middle + reach * cos, reach * sin);
  }

  return layout(
    [
      for (var i = 0; i < count; i++)
        shardJson(
          i,
          [
            at(i.toDouble(), isRim: false),
            at(i.toDouble(), isRim: true),
            at(i + 0.5, isRim: true),
            at(i + 1.0, isRim: true),
            at(i + 1.0, isRim: false),
          ],
          neighbours: [(i + 1) % count, (i - 1) % count]..sort(),
          touchesRim: true,
        ),
    ],
    type: 'rotating',
    pattern: pattern,
  );
}

/// Iris glass until the real files exist: 8 closed blades, each cut into a
/// triangle at the middle (even IDs) and a piece at the rim (odd IDs). With a
/// [turn], all cuts are that share of a blade too far towards +z.
ShardLayout irisWedges({int pattern = 1, int blades = 8, double turn = 0}) {
  const cut = 1.3;
  (double, double) at(double radius, double part) => (
    radius * math.cos((part + turn) * 2 * math.pi / blades),
    radius * math.sin((part + turn) * 2 * math.pi / blades),
  );
  final count = 2 * blades;
  return layout(
    [
      for (var i = 0; i < blades; i++) ...[
        shardJson(
          2 * i,
          [(0, 0), at(cut, i.toDouble()), at(cut, i + 1.0)],
          neighbours: [(2 * i - 2) % count, 2 * i + 1, (2 * i + 2) % count]
            ..sort(),
        ),
        shardJson(
          2 * i + 1,
          [
            at(cut, i.toDouble()),
            for (var part = 0; part <= 3; part++) at(3, i + part / 3),
            at(cut, i + 1.0),
          ],
          neighbours: [2 * i, (2 * i - 1) % count, (2 * i + 3) % count]..sort(),
          touchesRim: true,
        ),
      ],
    ],
    type: 'iris',
    pattern: pattern,
  );
}

/// The shards of a bit mask, lowest first.
List<int> ids(int mask) => [
  for (var id = 0; id < 24; id++)
    if (mask & (1 << id) != 0) id,
];

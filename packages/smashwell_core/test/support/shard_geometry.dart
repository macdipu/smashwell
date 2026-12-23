import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

typedef _Shard = ({
  List<(double, double)> outline,
  List<int> neighbours,
  bool touchesRim,
});

/// The shard file of a broken pane, with just enough geometry to judge a
/// scripted run. The game's own version belongs to T012.
class ShardGeometry {
  ShardGeometry.load(int pattern) : _shards = _read(pattern);

  final List<_Shard> _shards;

  int get count => _shards.length;

  static List<_Shard> _read(int pattern) {
    final name = 'glass_flat_break_${'$pattern'.padLeft(2, '0')}.json';
    final json = jsonDecode(
      File('../../assets/models/$name').readAsStringSync(),
    ) as Map<String, dynamic>;
    return [
      for (final shard in (json['shards'] as List).cast<Map<String, dynamic>>())
        (
          outline: [
            for (final point
                in (shard['outline'] as List).cast<List<dynamic>>())
              ((point[0] as num).toDouble(), (point[1] as num).toDouble()),
          ],
          neighbours: (shard['neighbours'] as List).cast<int>(),
          touchesRim: shard['touchesRim'] as bool,
        ),
    ];
  }

  /// Distance from a point in the shaft to a shard of a pane turned by
  /// [angle], or 0 inside it.
  double distance(int id, double x, double z, double angle) {
    final cos = math.cos(angle);
    final sin = math.sin(angle);
    final px = x * cos + z * sin;
    final pz = z * cos - x * sin;
    final outline = _shards[id].outline;
    var inside = false;
    var nearest = double.infinity;
    var (ax, az) = outline.last;
    for (final (bx, bz) in outline) {
      if ((az > pz) != (bz > pz) &&
          px < (bx - ax) * (pz - az) / (bz - az) + ax) {
        inside = !inside;
      }
      final dx = bx - ax;
      final dz = bz - az;
      final t = (((px - ax) * dx + (pz - az) * dz) / (dx * dx + dz * dz)).clamp(
        0.0,
        1.0,
      );
      final ex = px - ax - t * dx;
      final ez = pz - az - t * dz;
      nearest = math.min(nearest, math.sqrt(ex * ex + ez * ez));
      (ax, az) = (bx, bz);
    }
    return inside ? 0 : nearest;
  }

  /// The shards a hit releases: those within [radius], then those left with no
  /// path to the rim.
  Set<int> released(double x, double z, double angle, double radius) {
    final hit = {
      for (var id = 0; id < count; id++)
        if (distance(id, x, z, angle) <= radius) id,
    };
    final held = {
      for (var id = 0; id < count; id++)
        if (_shards[id].touchesRim && !hit.contains(id)) id,
    };
    final open = held.toList();
    while (open.isNotEmpty) {
      for (final id in _shards[open.removeLast()].neighbours) {
        if (!hit.contains(id) && held.add(id)) open.add(id);
      }
    }
    return {
      for (var id = 0; id < count; id++)
        if (!held.contains(id)) id,
    };
  }
}

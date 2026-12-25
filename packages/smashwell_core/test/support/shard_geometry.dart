import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

typedef _Shard = ({
  List<(double, double)> outline,
  List<int> neighbours,
  bool touchesRim,
});

/// Where the shard files are. Another folder can be tried before its files are
/// approved: `GLASS_FOLDER=/some/folder dart test`.
final String _folder =
    Platform.environment['GLASS_FOLDER'] ?? '../../assets/models';

String _path(int pattern, [String type = 'flat']) =>
    '$_folder/glass_${type}_break_${'$pattern'.padLeft(2, '0')}.json';

/// The flat break patterns made so far.
final List<int> flatPatterns = [
  for (var pattern = 1; pattern <= 4; pattern++)
    if (File(_path(pattern)).existsSync()) pattern,
];

String flatShardText(int pattern) => File(_path(pattern)).readAsStringSync();

/// The break patterns of gap panes.
const gapPatterns = [1, 2, 3, 4];

String gapShardText(int pattern) =>
    File(_path(pattern, 'gap')).readAsStringSync();

/// The break patterns of frosted panes.
const frostedPatterns = [1, 2, 3, 4];

String frostedShardText(int pattern) =>
    File(_path(pattern, 'frosted')).readAsStringSync();

/// The break patterns of rotating panes. None before their files are approved,
/// unless GLASS_FOLDER has them.
final List<int> rotatingPatterns = [
  for (var pattern = 1; pattern <= 4; pattern++)
    if (File(_path(pattern, 'rotating')).existsSync()) pattern,
];

String rotatingShardText(int pattern) =>
    File(_path(pattern, 'rotating')).readAsStringSync();

/// The break patterns of a pane type whose files may not be approved yet, such
/// as `iris`. None before that, unless GLASS_FOLDER has them.
List<int> patternsOf(String type) => [
  for (var pattern = 1; pattern <= 4; pattern++)
    if (File(_path(pattern, type)).existsSync()) pattern,
];

String shardTextOf(String type, int pattern) =>
    File(_path(pattern, type)).readAsStringSync();

/// The shard file of a broken pane, with just enough geometry to judge a run.
/// Written apart from the rules' own version, so that each can check the other.
class ShardGeometry {
  ShardGeometry.load(int pattern) : _shards = _read(flatShardText(pattern));

  ShardGeometry.loadGap(int pattern) : _shards = _read(gapShardText(pattern));

  ShardGeometry.loadRotating(int pattern)
    : _shards = _read(rotatingShardText(pattern));

  ShardGeometry.loadType(String type, int pattern)
    : _shards = _read(shardTextOf(type, pattern));

  final List<_Shard> _shards;

  int get count => _shards.length;

  bool touchesRim(int id) => _shards[id].touchesRim;

  static List<_Shard> _read(String text) {
    final json = jsonDecode(text) as Map<String, dynamic>;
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

  /// Distance from a point in the shaft to the nearest glass of a whole pane.
  double toGlass(double x, double z, double angle) =>
      [for (var id = 0; id < count; id++) distance(id, x, z, angle)]
          .reduce(math.min);

  /// The shards a hit releases: those within [radius], then those left with no
  /// path to the rim. Those in [already] fell before and are not listed.
  Set<int> released(
    double x,
    double z,
    double angle,
    double radius, {
    Set<int> already = const {},
  }) {
    final hit = {
      for (var id = 0; id < count; id++)
        if (already.contains(id) || distance(id, x, z, angle) <= radius) id,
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
        if (!held.contains(id) && !already.contains(id)) id,
    };
  }
}

import 'dart:convert';

import 'package:smashwell_core/smashwell_core.dart';

/// Made up for the tests, and enough to fill rooms of all worlds. They are
/// written as files, so the loader checks them like real ones.
Map<String, String> segmentFiles(Balance balance) {
  final files = <String, String>{};

  void add(
    String id,
    double depth,
    List<Map<String, Object>> items, {
    int minWorld = 1,
    int weight = 2,
    int maxPerRoom = 5,
  }) {
    // Not before the first world of anything in it.
    var first = minWorld;
    for (final item in items) {
      final type = ObstacleType.values.asNameMap()[item['type']];
      final world = switch (item['kind']) {
        'jade' => 2,
        'star' => 5,
        _ => type == null ? 1 : balance.levels.firstWorld(type),
      };
      if (world > first) first = world;
    }
    files['$id.json'] = jsonEncode({
      'id': id,
      'depth': depth,
      'minWorld': first,
      'weight': weight,
      'maxPerRoom': maxPerRoom,
      'items': items,
    });
  }

  for (final type in ObstacleType.values) {
    final name = type.name;
    if (type == ObstacleType.heartPane) continue;
    if (type == ObstacleType.door) {
      // The button is 1 s above the door, also at 12 m/s.
      add('door_1', 16, [_door(14.5, 1.5)]);
      add('door_2', 16, [_door(14.2, 1), _gem('amber', 7)]);
      add('door_3', 14, [_door(12.8, 0.5), _gem('jade', 6)]);
      add('door_4', 13, [_door(12.6, 0.4)]);
      // Fair at the start of a room in world 4, but only 3.7 s from it.
      add('door_5', 9, [_door(4.1, 0.4)]);
      continue;
    }
    add('${name}_1', 8, [_obstacle(name, 4)]);
    add('${name}_2', 14, [_obstacle(name, 3), _gem('amber', 12.5)]);
    add('${name}_3', 16, [_gem('amber', 2), _obstacle(name, 13)]);
    // The whole group must fit.
    final up = type == ObstacleType.linkedPanes ? 0.95 : 0;
    add('${name}_4', 12, [_gem('jade', 2), _obstacle(name, 11.5 - up)]);
    add('${name}_5', 9.3, [_obstacle(name, 8.7 - up)]);
    add('${name}_6', 16, [_obstacle(name, 0.5)]);
  }
  add('pair_1', 12, [_obstacle('flatPane', 3), _obstacle('flatPane', 9)]);
  add('pair_2', 10.1, [
    _obstacle('flatPane', 2),
    _gem('amber', 5),
    _obstacle('flatPane', 8),
  ]);
  add('pair_3', 13, [_obstacle('thickPane', 4), _obstacle('flatPane', 11)]);
  add('pair_4', 12, [
    _obstacle('rods', 1),
    _gem('jade', 6),
    _obstacle('thickPane', 11),
  ]);
  add('gems_1', 8, [_gem('amber', 4)]);
  add('gems_2', 8.7, [_gem('amber', 2), _gem('amber', 7)]);
  add('gems_3', 9, [_gem('jade', 5)]);
  add('gems_4', 11, [_gem('jade', 3), _gem('amber', 8)]);
  add('gems_5', 10, [_gem('star', 6)]);
  add('empty_1', 8, const [], weight: 1);
  add('empty_2', 9, const [], weight: 1);
  add('star_1', 8, [_obstacle('flatPane', 2), _gem('star', 6)]);
  add('star_2', 12, [_gem('star', 5), _obstacle('thickPane', 10)]);
  add('heart_1', 16, [_gem('star', 8), _obstacle('heartPane', 14)]);
  add('heart_2', 12, [_gem('star', 5), _obstacle('heartPane', 11)]);
  return files;
}

List<Segment> testSegments(Balance balance) =>
    loadSegments(segmentFiles(balance), balance);

/// The file of a safe room with the segments of [room].
String safeFile(LevelRoom room, int number) => jsonEncode({
  'world': room.world,
  'room': number,
  'segments': [
    for (final segment in room.segments)
      if (!segment.isSpacer) segment.id,
  ],
});

Map<String, Object> _obstacle(String type, double y) => {
  'type': type,
  'y': y,
  if (type == 'gapPane' || type == 'rotatingPane') ...{
    'gapX': type == 'gapPane' ? 0.55 : 0.3,
    'gapZ': 0,
    'gapSize': 0.3,
  },
  if (type == 'rods') 'turn': 30,
  // Small, so that they fit wherever the others do.
  if (type == 'windZone') ...{'height': 0.3, 'turn': 200},
  if (type == 'linkedPanes') ...{'count': 2, 'gap': 0.95},
};

Map<String, Object> _door(double y, double button) => {
  'type': 'door',
  'y': y,
  'buttonX': 0.1,
  'buttonY': button,
  'buttonZ': 0,
};

Map<String, Object> _gem(String kind, double y) => {
  'type': 'gem',
  'kind': kind,
  'x': 0.5,
  'y': y,
  'z': 0.2,
};

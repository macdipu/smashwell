import 'dart:math' as math;

import 'package:smashwell_core/src/balance/balance.dart';
import 'package:smashwell_core/src/json/json_fields.dart';
import 'package:smashwell_core/src/sim/kinds.dart';

/// A level [file] has a bad [field].
class LevelException implements Exception {
  const LevelException(this.file, this.field, this.problem);

  final String file;

  /// The full path, such as `items[1].kind`. Empty for the whole file.
  final String field;
  final String problem;

  @override
  String toString() => '$file: ${field.isEmpty ? '' : '$field: '}$problem';
}

/// A piece of a room, from its file in `assets/levels/`, or an empty spacer.
class Segment {
  const Segment({
    required this.id,
    required this.depth,
    required this.minWorld,
    required this.weight,
    required this.maxPerRoom,
    required this.items,
    this.maxWorld,
  }) : isSpacer = false;

  /// Nothing for [depth] metres. A room builder makes these, not a file.
  const Segment.spacer(this.depth)
    : id = '',
      minWorld = 1,
      maxWorld = null,
      weight = 0,
      maxPerRoom = 0,
      items = const [],
      isSpacer = true;

  /// Reads the text of a [file]. The caller loads it, because this package has
  /// no file access.
  ///
  /// Refuses a field that is missing, unknown, repeated, of the wrong type or
  /// out of range, a place outside the segment or the shaft, things that would
  /// be in each other's way, and an obstacle or circling gem that the segment's
  /// first world does not know yet.
  factory Segment.parse(
    String text, {
    required String file,
    required Balance balance,
  }) => JsonFields.parse(
    text,
    (field, problem) => LevelException(file, field, problem),
  ).readAll((fields) => Segment._read(fields, balance));

  factory Segment._read(JsonFields fields, Balance balance) {
    final levels = balance.levels;
    final depth = fields.number(
      'depth',
      least: levels.leastSegmentDepth,
      most: levels.mostSegmentDepth,
    );
    final minWorld = fields.count('minWorld', most: balance.worldCount);
    final maxWorld = fields.countIfAny(
      'maxWorld',
      least: minWorld,
      most: balance.worldCount,
    );
    final items = fields.groups(
      'items',
      (item) => _readItem(item, depth, balance),
    );
    for (final item in items.whereType<ObstacleItem>()) {
      final first = levels.firstWorld(item.type);
      if (minWorld < first) {
        fields.fail(
          'minWorld',
          'must be $first or more with a ${item.type.name}, not $minWorld',
        );
      }
    }
    _checkTogether(fields, items, depth, balance);
    final firstCircling = levels.circlingGemWorld;
    if (minWorld < firstCircling && items.any(_isCircling)) {
      fields.fail(
        'minWorld',
        'must be $firstCircling or more with a $_circlingGem, not $minWorld',
      );
    }
    return Segment(
      id: fields.text('id'),
      depth: depth,
      minWorld: minWorld,
      maxWorld: maxWorld,
      weight: fields.count('weight'),
      maxPerRoom: fields.count('maxPerRoom'),
      items: items,
    );
  }

  /// Unique among the files. Empty for a spacer.
  final String id;

  /// Metres.
  final double depth;

  /// The first world that may use it.
  final int minWorld;

  /// The last world that may use it, or null if there is none. For this and for
  /// [minWorld], Endless counts as the last world of the game.
  final int? maxWorld;

  /// Whether [world], from 1 on, is neither too early nor too late for it.
  bool isIn(int world) =>
      world >= minWorld && (maxWorld == null || world <= maxWorld!);

  /// How often it is picked, compared to others.
  final int weight;
  final int maxPerRoom;

  /// In the order of the file.
  final List<SegmentItem> items;
  final bool isSpacer;
}

/// Something in a segment. Places across the shaft are metres from its middle,
/// though the file gives them as shares of its radius.
sealed class SegmentItem {
  const SegmentItem({required this.y});

  /// Metres from the top of the segment, above 0 and below its depth.
  final double y;
}

/// Something in the way of the camera. The types with more to them have their
/// own classes: [GapPaneItem], [DoorItem], [RodsItem], [WindZoneItem] and
/// [LinkedPanesItem].
class ObstacleItem extends SegmentItem {
  const ObstacleItem({required this.type, required super.y});

  final ObstacleType type;

  /// Metres from the top of the segment to the last of it. Only a wind zone and
  /// a linked group reach further down than [y].
  double get endY => y;
}

/// A gap pane or a rotating pane.
class GapPaneItem extends ObstacleItem {
  const GapPaneItem({
    required super.type,
    required super.y,
    required this.gapX,
    required this.gapZ,
    required this.gapSize,
  });

  /// The middle of the opening. For a rotating pane, that is where it is at the
  /// start of each turn, as far from the axis as it gets.
  final double gapX;
  final double gapZ;

  /// The radius of the opening as in the file, a share of the shaft radius.
  final double gapSize;
}

/// A door and the button that opens it.
class DoorItem extends ObstacleItem {
  const DoorItem({
    required super.y,
    required this.buttonX,
    required this.buttonY,
    required this.buttonZ,
  }) : super(type: ObstacleType.door);

  final double buttonX;

  /// Metres from the top of the segment, like [y], and above the door.
  final double buttonY;
  final double buttonZ;
}

/// Rods that hang around the shaft.
class RodsItem extends ObstacleItem {
  const RodsItem({required super.y, required this.turn})
    : super(type: ObstacleType.rods);

  /// The direction of the first rod in radians, from +x towards +z, though the
  /// file gives degrees.
  final double turn;
}

/// A wind zone from [y] down.
class WindZoneItem extends ObstacleItem {
  const WindZoneItem({
    required super.y,
    required this.height,
    required this.turn,
  }) : super(type: ObstacleType.windZone);

  /// Metres.
  final double height;

  /// The direction in which it blows in radians, from +x towards +z, though the
  /// file gives degrees.
  final double turn;

  @override
  double get endY => y + height;
}

/// Linked panes, the first at [y] and the others evenly below it.
class LinkedPanesItem extends ObstacleItem {
  const LinkedPanesItem({
    required super.y,
    required this.count,
    required this.gap,
  }) : super(type: ObstacleType.linkedPanes);

  final int count;

  /// Metres from one pane to the next.
  final double gap;

  @override
  double get endY => y + (count - 1) * gap;
}

class GemItem extends SegmentItem {
  const GemItem({
    required this.kind,
    required this.x,
    required super.y,
    required this.z,
    this.isCircling = false,
  });

  final GemKind kind;
  final double x;
  final double z;

  /// Whether it circles the axis. Then its place is that at the start of each
  /// turn.
  final bool isCircling;
}

class PowerUpItem extends SegmentItem {
  const PowerUpItem({
    required this.kind,
    required this.x,
    required super.y,
    required this.z,
  });

  final PowerUpKind kind;
  final double x;
  final double z;
}

/// Reads all segment files, given as text by file name. Leave out files that
/// are not segments, such as `w01_room.json`.
///
/// The result is in the order of the ids, so that the order of the files cannot
/// change which rooms a seed builds.
List<Segment> loadSegments(Map<String, String> files, Balance balance) {
  final segments = <Segment>[];
  final fileOf = <String, String>{};
  for (final file in files.keys.toList()..sort()) {
    final segment = Segment.parse(files[file]!, file: file, balance: balance);
    if (fileOf[segment.id] case final other?) {
      throw LevelException(file, 'id', '${segment.id} is already in $other');
    }
    fileOf[segment.id] = file;
    segments.add(segment);
  }
  return List.unmodifiable(segments..sort((a, b) => a.id.compareTo(b.id)));
}

const _gem = 'gem';
const _circlingGem = 'circlingGem';
const _powerUp = 'powerUp';

/// Every `type` that an item can have, by its name in the file.
final Map<String, Object> _itemTypes = {
  ...ObstacleType.values.asNameMap(),
  _gem: _gem,
  _circlingGem: _circlingGem,
  _powerUp: _powerUp,
};

SegmentItem _readItem(JsonFields item, double depth, Balance balance) {
  final type = item.choice('type', _itemTypes);
  final y = item.number('y', above: 0, below: depth);
  final physics = balance.physics;
  switch (type) {
    case _gem || _circlingGem:
      final kind = item.choice('kind', GemKind.values.asNameMap());
      // A circling gem stays as far from the axis as it starts.
      final (x, z) = _place(item, 'x', 'z', physics, size: physics.gemRadius);
      return GemItem(
        kind: kind,
        x: x,
        y: y,
        z: z,
        isCircling: type == _circlingGem,
      );
    case _powerUp:
      final kind = item.choice('kind', PowerUpKind.values.asNameMap());
      final (x, z) = _place(
        item,
        'x',
        'z',
        physics,
        size: physics.powerUpRadius,
      );
      return PowerUpItem(kind: kind, x: x, y: y, z: z);
    case ObstacleType.gapPane:
      final (x, z) = _place(item, 'gapX', 'gapZ', physics);
      if (!balance.isGapPlace(x, z)) {
        item.fail(
          'gapX',
          'with gapZ must be ${balance.gapDistance} from the axis, in any '
              'direction',
        );
      }
      final size = item.number('gapSize', above: 0, below: 1);
      if (size != balance.gapSize) {
        item.fail('gapSize', 'must be ${balance.gapSize}, not $size');
      }
      return GapPaneItem(
        type: ObstacleType.gapPane,
        y: y,
        gapX: x,
        gapZ: z,
        gapSize: size,
      );
    case ObstacleType.rotatingPane:
      final (x, z) = _place(item, 'gapX', 'gapZ', physics);
      if (!balance.isRotatingPlace(x, z)) {
        item.fail(
          'gapX',
          'with gapZ must be ${2 * balance.rotatingDistance} from the axis, in '
              'any direction',
        );
      }
      final size = item.number('gapSize', above: 0, below: 1);
      if (size != balance.rotatingSize) {
        item.fail('gapSize', 'must be ${balance.rotatingSize}, not $size');
      }
      return GapPaneItem(
        type: ObstacleType.rotatingPane,
        y: y,
        gapX: x,
        gapZ: z,
        gapSize: size,
      );
    case ObstacleType.door:
      final (x, z) = _place(
        item,
        'buttonX',
        'buttonZ',
        physics,
        size: balance.buttonRadius,
      );
      return DoorItem(
        y: y,
        buttonX: x,
        buttonY: item.number('buttonY', above: 0, below: y),
        buttonZ: z,
      );
    case ObstacleType.rods:
      return RodsItem(y: y, turn: _turn(item));
    case ObstacleType.windZone:
      final height = item.number('height', above: 0);
      if (y + height > depth + _rounding) {
        item.fail(
          'height',
          'must end inside the segment, not at ${y + height}',
        );
      }
      return WindZoneItem(y: y, height: height, turn: _turn(item));
    case ObstacleType.linkedPanes:
      final linked = LinkedPanesItem(
        y: y,
        count: item.count(
          'count',
          least: balance.leastLinkedPanes,
          most: balance.mostLinkedPanes,
        ),
        // So that a gem fits between two.
        gap: item.number('gap', above: 2 * physics.gemRadius),
      );
      if (linked.endY >= depth) {
        item.fail(
          'gap',
          'puts the last pane at ${linked.endY}, not inside the segment',
        );
      }
      return linked;
    default:
      return ObstacleItem(type: type as ObstacleType, y: y);
  }
}

/// A direction in radians, given in degrees.
double _turn(JsonFields item) =>
    item.number('turn', below: 360) * math.pi / 180;

bool _isCircling(SegmentItem item) => item is GemItem && item.isCircling;

/// Refuses items of one segment that would be in each other's way.
void _checkTogether(
  JsonFields fields,
  List<SegmentItem> items,
  double depth,
  Balance balance,
) {
  // Far enough that a circling gem touches nothing, not even a button, and
  // also nothing in the segments above and below.
  final away = balance.physics.gemRadius + balance.buttonRadius;
  final awayText = away.toStringAsFixed(2);
  for (final (i, item) in items.indexed) {
    Never refuse(int index, String problem) =>
        fields.fail('items[$index].y', problem);
    if (_isCircling(item) &&
        (item.y < away - _rounding || depth - item.y < away - _rounding)) {
      refuse(i, 'must be $awayText or more from the ends of the segment');
    }
    for (final (j, other) in items.indexed) {
      if (i == j) continue;
      if (_isCircling(item) &&
          _depthsOf(other).any((y) => (y - item.y).abs() < away - _rounding)) {
        refuse(i, 'must be $awayText or more in depth from items[$j]');
      }
      if (item is LinkedPanesItem &&
          other is ObstacleItem &&
          other is! WindZoneItem &&
          other.y <= item.endY + _rounding &&
          other.endY >= item.y - _rounding) {
        refuse(j, 'a ${other.type.name} cannot be between linked panes');
      }
      if (j > i &&
          item is WindZoneItem &&
          other is WindZoneItem &&
          other.y < item.endY - _rounding &&
          item.y < other.endY - _rounding) {
        refuse(j, 'overlaps another wind zone');
      }
    }
  }
}

/// Where an item has something that a circling gem could meet. Two circling
/// gems keep their distance, because all go round together.
List<double> _depthsOf(SegmentItem item) => switch (item) {
  WindZoneItem() || GemItem(isCircling: true) => const [],
  LinkedPanesItem(:final y, :final count, :final gap) => [
    for (var i = 0; i < count; i++) y + i * gap,
  ],
  DoorItem(:final y, :final buttonY) => [y, buttonY],
  _ => [item.y],
};

/// A place across the shaft in metres. A thing with a [size] must be wholly
/// inside.
(double, double) _place(
  JsonFields item,
  String xField,
  String zField,
  PhysicsBalance physics, {
  double size = 0,
}) {
  final x = item.number(xField, least: -1, most: 1) * physics.shaftRadius;
  final z = item.number(zField, least: -1, most: 1) * physics.shaftRadius;
  final reach = physics.shaftRadius - size + _rounding;
  if (x * x + z * z > reach * reach) {
    item.fail(xField, 'with $zField is partly or wholly outside the shaft');
  }
  return (x, z);
}

/// Metres. Something that exactly touches the wall is inside, as in the run.
const _rounding = 1e-9;

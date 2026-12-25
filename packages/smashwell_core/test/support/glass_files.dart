import 'package:smashwell_core/smashwell_core.dart';

import 'shard_geometry.dart';

/// The real glass of all worlds.
final List<ShardLayout> gameGlass = [
  for (final type in PaneType.values)
    for (var pattern = 1; pattern <= 4; pattern++)
      ShardLayout.parse(shardTextOf(type.name, pattern)),
];

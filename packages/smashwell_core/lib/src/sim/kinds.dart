/// The worlds at whose speeds the one room of the gate 2 build repeats. Only that
/// part of the app needs this, and it can go when that goes.
///
/// How many worlds the game has is `Balance.worldCount`, from the balance file.
/// The rules here use only that. World 0 is Endless.
const worldCount = 12;

enum GemKind { amber, jade, star }

enum PowerUpKind { feather, burst, rain }

/// The glass panes. Doors, rods and wind are not glass panes: see
/// [ObstacleType].
enum PaneType {
  flat(ObstacleType.flatPane),
  thick(ObstacleType.thickPane),
  gap(ObstacleType.gapPane),
  rotating(ObstacleType.rotatingPane),
  frosted(ObstacleType.frostedPane),
  iris(ObstacleType.irisPane),

  /// One pane of a linked group.
  linked(ObstacleType.linkedPanes),
  heart(ObstacleType.heartPane);

  PaneType(this.obstacle);

  /// Its name in the level files.
  final ObstacleType obstacle;
}

/// What can be in the way, named as in the level files.
enum ObstacleType {
  flatPane,
  gapPane,
  rotatingPane,
  door,
  thickPane,
  rods,
  frostedPane,
  irisPane,
  windZone,
  linkedPanes,
  heartPane,
}

/// What the rooms of a world are for. This is also their number and order.
enum RoomPurpose { meet, practise, calm, mix, push, test }

final int roomsPerWorld = RoomPurpose.values.length;

/// What broke a pane.
enum BreakCause { ball, crash }

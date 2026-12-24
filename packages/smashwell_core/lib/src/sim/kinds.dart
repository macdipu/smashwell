/// The worlds that the app has looks for so far. World 0 is Endless.
///
/// How many worlds the game has is `Balance.worldCount`, from the balance file.
/// The rules here use only that.
const worldCount = 12;

enum GemKind { amber, jade, star }

enum PowerUpKind { feather, burst, rain }

/// The glass panes built so far. Later worlds add more. Doors and rods are not
/// glass panes: see [ObstacleType].
enum PaneType {
  flat(ObstacleType.flatPane),
  thick(ObstacleType.thickPane),
  gap(ObstacleType.gapPane),
  rotating(ObstacleType.rotatingPane);

  PaneType(this.obstacle);

  /// Its name in the level files.
  final ObstacleType obstacle;
}

/// What can be in the way, named as in the level files. The rules for those
/// from world 7 on do not exist yet.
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

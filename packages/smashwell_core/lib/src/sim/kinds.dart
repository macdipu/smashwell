/// The worlds that the app has looks for so far. World 0 is Endless.
///
/// How many worlds the game has is `Balance.worldCount`, from the balance file.
/// The rules here use only that.
const worldCount = 12;

enum GemKind { amber, jade, star }

enum PowerUpKind { feather, burst, rain }

/// The panes built so far. Later worlds add more.
enum PaneType { flat, thick, gap }

/// What can be in the way, named as in the level files. The rules for most of
/// them come with later worlds.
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

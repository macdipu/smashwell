/// Numbered worlds, 1 to 12. World 0 is Endless.
const worldCount = 12;

enum GemKind { amber, jade, star }

enum PowerUpKind { feather, burst, rain }

/// The panes built so far. Later worlds add more.
enum PaneType { flat, thick }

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

/// What the four rooms of a world are for, in their order.
enum RoomPurpose { meet, practise, calm, test }

/// What broke a pane.
enum BreakCause { ball, crash }

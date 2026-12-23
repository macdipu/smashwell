/// Numbered worlds, 1 to 12. World 0 is Endless.
const worldCount = 12;

enum GemKind { amber, jade, star }

enum PowerUpKind { feather, burst, rain }

/// The panes built so far. Later worlds add more.
enum PaneType { flat, thick }

/// What broke a pane.
enum BreakCause { ball, crash }

import 'package:smashwell_core/smashwell_core.dart';

/// Metres from the middle of the glass up to the origin of its file. The bevel
/// of every pane begins at that origin, and only flat glass has its middle
/// there. Thick glass runs from 0.12 m below it to 0.03 m above it.
double _liftOf(PaneType type) => type == PaneType.thick ? 0.045 : 0;

/// Where the origin of a pane's file goes, so that its glass is where the rules
/// have it. The same for a whole pane, its remains and its flying shards.
double glassOriginDepth(PaneState pane) => pane.depth - _liftOf(pane.type);

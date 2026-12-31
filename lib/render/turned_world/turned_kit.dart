import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/turned_world/turned_place.dart';

/// The models of one place of the turned world. Lengths are metres. In all of
/// them y is up and -z is ahead.
class TurnedKit {
  const TurnedKit({
    required this.grounds,
    required this.backdrops,
    required this.pieces,
    required this.gates,
  });

  /// From the near to the far end of a piece of ground.
  static const groundMetres = 80.0;

  /// Pieces of ground of [groundMetres], all as wide. The origin is in the
  /// middle, straight below the flight, and y 0 is the usual height of the
  /// ground. They lie along the flight, at any slope. Their near and far ends
  /// are all the same line, which also looks the same from both sides, so each
  /// fits each, and half a turn is fine too.
  final List<SceneModel> grounds;

  /// Mountains so far away that they never come closer. Their origin is the eye
  /// and y 0 the horizon.
  final List<TurnedBackdrop> backdrops;

  /// What stands on the ground. Those that need the most room come first: a
  /// later kind leaves their places free.
  final List<TurnedPiece> pieces;

  /// What holds a pane. The origin is the middle of the pane, which lies in the
  /// plane of x and y. One pane after the other has the next of these. Doors
  /// and rods always have the first.
  final List<SceneModel> gates;

  /// So many of each gate share a draw call. Only those in use are drawn.
  static const gatesTogether = 8;
}

class TurnedBackdrop {
  const TurnedBackdrop(
    this.name,
    this.model, {
    required this.leastHaze,
    required this.sway,
  });

  final String name;
  final SceneModel model;

  /// The haze over its highest parts, from 0 to 1. Its foot is all haze.
  final double leastHaze;

  /// How far it slowly turns to each side on the way, in radians.
  final double sway;
}

/// One kind of thing on the ground, and where it stands. Its origin is its
/// foot.
class TurnedPiece {
  const TurnedPiece(
    this.name,
    this.model, {
    required this.copies,
    required this.metresApart,
    required this.from,
    required this.to,
    required this.smallest,
    required this.largest,
    this.sink = 0,
    this.room = 0,
    this.turns = true,
  });

  final String name;
  final SceneModel model;

  /// How many share the one draw call of this kind, up to 32.
  final int copies;

  /// From one to the next along the way. All [copies] together must reach
  /// further than the haze, or new ones appear at once: see [reach].
  final double metresApart;

  /// How near a new one can appear.
  double get reach => (copies - 2) * metresApart - TurnedPlace.behind;

  /// How far to the side its middle is, at least and at most. It goes further
  /// out where it would come too close to the flight.
  final double from;
  final double to;

  /// Its size, where 1 is that of the model.
  final double smallest;
  final double largest;

  /// How deep its foot is in the ground.
  final double sink;

  /// Later kinds keep this far away from its middle.
  final double room;

  /// Whether it is turned any way, or only a little to one side.
  final bool turns;
}

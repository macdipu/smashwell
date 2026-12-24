import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// What stands around the shaft in the prototype of the open worlds, in place
/// of its walls and props.
abstract interface class Surroundings {
  /// The same fog as in the well, for glass, gems and balls.
  static const fogStart = 34.0;
  static const fogEnd = 64.0;

  WorldLook look(GameState state);

  /// Sets the fog and places everything for a camera at depth [camera].
  void draw(GameState state, double camera);
}

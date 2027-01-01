import 'package:smashwell/render/scene_space.dart';

/// How fast what is only a picture falls, such as shards: in metres a second
/// each second, [along] the flight and [aside] to the bottom of the picture.
///
/// Balls fly by the rules. Over turned land `BallArcs` draws them beside that
/// path, towards the same ground but faster.
class PictureGravity {
  /// Straight down the well.
  const PictureGravity.down(this.along) : aside = 0;

  /// To the ground of a land that the flight goes down through at [slope]
  /// radians below the horizon.
  factory PictureGravity.inLand(double strength, double slope) {
    final down = SceneSpace.fromLand(right: 0, up: -1, ahead: 0, slope: slope);
    return PictureGravity._(
      SceneSpace.downFromY(down.y) * strength,
      down.z * strength,
    );
  }

  const PictureGravity._(this.along, this.aside);

  final double along;
  final double aside;
}

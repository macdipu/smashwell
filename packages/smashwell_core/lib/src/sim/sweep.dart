/// Swept tests: how long until a moving point touches something still.
///
/// A ball is tested as a point, by making the other thing larger by the ball's
/// radius. Times are seconds from now, whatever the length of a step, so
/// nothing is too thin or too fast to be found. Something touched already is
/// met at once, but only by a ball that moves further into it.
library;

import 'dart:math' as math;

/// The time when nothing is met.
const double noContact = double.infinity;

/// Time until a level slab from [top] to [bottom] is met, from either side. A
/// ball already inside belongs to the side it is nearer to.
double timeToFaces({
  required double depth,
  required double speed,
  required double top,
  required double bottom,
}) {
  final isAbove = depth <= (top + bottom) / 2;
  if (speed > 0 && isAbove) return math.max(0, (top - depth) / speed);
  if (speed < 0 && !isAbove) return math.max(0, (bottom - depth) / speed);
  return noContact;
}

/// Time until a ball inside the shaft is [reach] from its middle.
double timeToWall({
  required double x,
  required double z,
  required double vx,
  required double vz,
  required double reach,
}) {
  // Solves |p + v t| = reach for the time of leaving the circle.
  final a = vx * vx + vz * vz;
  if (a == 0) return noContact;
  final b = x * vx + z * vz;
  final c = x * x + z * z - reach * reach;
  final root = b * b - a * c;
  return root < 0 ? noContact : math.max(0, (math.sqrt(root) - b) / a);
}

/// Time until a ball is [reach] from the middle of a sphere. The position is
/// measured from that middle.
double timeToSphere({
  required double dx,
  required double dDepth,
  required double dz,
  required double vx,
  required double vDepth,
  required double vz,
  required double reach,
}) {
  // Solves |p + v t| = reach for the time of entering the sphere.
  final b = dx * vx + dDepth * vDepth + dz * vz;
  if (b >= 0) return noContact;
  final c = dx * dx + dDepth * dDepth + dz * dz - reach * reach;
  if (c <= 0) return 0;
  final a = vx * vx + vDepth * vDepth + vz * vz;
  final root = b * b - a * c;
  return root < 0 ? noContact : c / (math.sqrt(root) - b);
}

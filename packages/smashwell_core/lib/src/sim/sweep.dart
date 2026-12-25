/// Swept tests: how long until a moving point touches something still. For
/// something that moves, give the point's place and speed as seen from it.
///
/// A ball is tested as a point, by making the other thing larger by the ball's
/// radius. Times are seconds from now, whatever the length of a step, so
/// nothing is too thin or too fast to be found. Something touched already is
/// met at once, but only by a ball that moves further into it.
library;

import 'dart:math' as math;

import 'package:smashwell_core/src/sim/convex_outline.dart';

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

/// Time until a ball is [reach] from a shard: a flat piece of glass with this
/// [outline]. The position is measured from the middle of the pane, halfway
/// through the glass, and [reach] must be above 0. Contacts after [seconds] may
/// be left out.
double timeToShard({
  required ConvexOutline outline,
  required double x,
  required double depth,
  required double z,
  required double vx,
  required double vDepth,
  required double vz,
  required double halfThickness,
  required double reach,
  required double seconds,
}) {
  // A shard is convex, so along a straight line the distance to it falls, then
  // rises, and curves up all the way. Newton's method from the start therefore
  // closes in on the first contact and never goes past it.
  var time = 0.0;
  for (var i = 0; i < _maxTries; i++) {
    final px = x + vx * time;
    final pz = z + vz * time;
    final pDepth = depth + vDepth * time;
    final edge = outline.nearestEdge(px, pz);
    final dx = edge < 0 ? 0.0 : px - outline.nearestX(edge, px, pz);
    final dz = edge < 0 ? 0.0 : pz - outline.nearestZ(edge, px, pz);
    final dDepth = pDepth - pDepth.clamp(-halfThickness, halfThickness);
    final distance = math.sqrt(dx * dx + dDepth * dDepth + dz * dz);
    if (distance == 0) {
      // Its middle is in the glass. It leaves by the nearer face.
      return (pDepth <= 0 ? vDepth > 0 : vDepth < 0) ? time : noContact;
    }
    final closing = -(dx * vx + dDepth * vDepth + dz * vz) / distance;
    if (closing <= 0) return noContact;
    final gap = distance - reach;
    if (gap <= _closeEnough) return time;
    time += gap / closing;
    if (time > seconds) return noContact;
  }
  return time;
}

/// Time until a ball is [reach] from a level line from ([ax], [az]) to
/// ([bx], [bz]), such as the middle line of a rod. The depth is measured from
/// the line. Contacts after [seconds] may be left out.
double timeToRod({
  required double ax,
  required double az,
  required double bx,
  required double bz,
  required double x,
  required double depth,
  required double z,
  required double vx,
  required double vDepth,
  required double vz,
  required double reach,
  required double seconds,
}) {
  // A line is convex, so this is the search of [timeToShard].
  final alongX = bx - ax;
  final alongZ = bz - az;
  final square = alongX * alongX + alongZ * alongZ;
  var time = 0.0;
  for (var i = 0; i < _maxTries; i++) {
    final px = x + vx * time - ax;
    final pz = z + vz * time - az;
    final pDepth = depth + vDepth * time;
    final along = ((px * alongX + pz * alongZ) / square).clamp(0.0, 1.0);
    final dx = px - alongX * along;
    final dz = pz - alongZ * along;
    final distance = math.sqrt(dx * dx + pDepth * pDepth + dz * dz);
    if (distance == 0) return time;
    final closing = -(dx * vx + pDepth * vDepth + dz * vz) / distance;
    if (closing <= 0) return noContact;
    final gap = distance - reach;
    if (gap <= _closeEnough) return time;
    time += gap / closing;
    if (time > seconds) return noContact;
  }
  return time;
}

/// Metres from contact that count as contact. Far below what can be seen.
const _closeEnough = 1e-12;

/// Most paths need fewer than 10. A path that only just touches needs more.
const _maxTries = 64;

import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:smashwell_core/src/sim/sweep.dart';
import 'package:test/test.dart';

double _between(SeededRandom random, double low, double high) =>
    low + random.nextDouble() * (high - low);

void main() {
  group('level face', () {
    test('is met from above and from below', () {
      expect(timeToFaces(depth: 2, speed: 30, top: 5, bottom: 7), 0.1);
      expect(timeToFaces(depth: 10, speed: -30, top: 5, bottom: 7), 0.1);
    });

    test('is never met when moving away or along it', () {
      expect(timeToFaces(depth: 2, speed: -1, top: 5, bottom: 7), noContact);
      expect(timeToFaces(depth: 10, speed: 1, top: 5, bottom: 7), noContact);
      expect(timeToFaces(depth: 2, speed: 0, top: 5, bottom: 7), noContact);
      expect(timeToFaces(depth: 5, speed: 0, top: 5, bottom: 7), noContact);
    });

    test('is met at once by a ball already in it, only when moving in', () {
      expect(timeToFaces(depth: 5, speed: 1, top: 5, bottom: 7), 0);
      expect(timeToFaces(depth: 5.5, speed: 1, top: 5, bottom: 7), 0);
      expect(timeToFaces(depth: 5.5, speed: -1, top: 5, bottom: 7), noContact);
      expect(timeToFaces(depth: 6.5, speed: -1, top: 5, bottom: 7), 0);
      expect(timeToFaces(depth: 6.5, speed: 1, top: 5, bottom: 7), noContact);
    });
  });

  group('round wall', () {
    double time(double x, double z, double vx, double vz) =>
        timeToWall(x: x, z: z, vx: vx, vz: vz, reach: 2);

    test('is met from inside', () {
      expect(time(0, 0, 10, 0), closeTo(0.2, 1e-12));
      expect(time(-1, 0, 10, 0), closeTo(0.3, 1e-12));
      expect(time(0, 0, 0, 0), noContact);
    });

    test('is met at once by a ball touching it, only when moving out', () {
      expect(time(2, 0, 1, 0), 0);
      expect(time(2.01, 0, 1, 0), 0);
      // Moving in, it crosses the whole shaft first.
      expect(time(2, 0, -10, 0), closeTo(0.4, 1e-12));
    });

    test('every random path ends on the wall', () {
      final random = SeededRandom(11);
      for (var i = 0; i < 2000; i++) {
        final x = _between(random, -1.4, 1.4);
        final z = _between(random, -1.4, 1.4);
        final vx = _between(random, -40, 40);
        final vz = _between(random, -40, 40);
        final t = time(x, z, vx, vz);
        expect(t, greaterThan(0));
        final (ex, ez) = (x + vx * t, z + vz * t);
        expect(math.sqrt(ex * ex + ez * ez), closeTo(2, 1e-9));
        expect(ex * vx + ez * vz, greaterThanOrEqualTo(0));
      }
    });
  });

  group('sphere', () {
    test('is met head on, and at once when touching', () {
      expect(
        timeToSphere(
          dx: 0,
          dDepth: -4,
          dz: 0,
          vx: 0,
          vDepth: 30,
          vz: 0,
          reach: 1,
        ),
        closeTo(0.1, 1e-12),
      );
      expect(
        timeToSphere(
          dx: 0,
          dDepth: -1,
          dz: 0,
          vx: 0,
          vDepth: 30,
          vz: 0,
          reach: 1,
        ),
        0,
      );
      expect(
        timeToSphere(
          dx: 0,
          dDepth: -0.5,
          dz: 0,
          vx: 0,
          vDepth: 30,
          vz: 0,
          reach: 1,
        ),
        0,
      );
    });

    test('is not met when moving away, passing by or standing still', () {
      double time(double dx, double vDepth) => timeToSphere(
        dx: dx,
        dDepth: -1,
        dz: 0,
        vx: 0,
        vDepth: vDepth,
        vz: 0,
        reach: 1,
      );
      expect(time(0, -30), noContact);
      expect(time(1.01, 30), noContact);
      expect(time(0, 0), noContact);
    });

    test('agrees with small steps along 2,000 random paths', () {
      final random = SeededRandom(12);
      var hits = 0;
      for (var i = 0; i < 2000; i++) {
        final x = _between(random, -2, 2);
        final y = _between(random, -3, -1.1);
        final z = _between(random, -2, 2);
        final vx = _between(random, -20, 20);
        final vy = _between(random, -5, 40);
        final vz = _between(random, -20, 20);
        double distance(double t) {
          final (px, py, pz) = (x + vx * t, y + vy * t, z + vz * t);
          return math.sqrt(px * px + py * py + pz * pz);
        }

        final t = timeToSphere(
          dx: x,
          dDepth: y,
          dz: z,
          vx: vx,
          vDepth: vy,
          vz: vz,
          reach: 1,
        );
        var nearest = double.infinity;
        for (var s = 0.0; s < math.min(t, 0.5); s += 0.0005) {
          nearest = math.min(nearest, distance(s));
        }
        // Nothing was touched before the reported time.
        expect(nearest, greaterThan(1 - 1e-9));
        if (t != noContact) {
          hits++;
          expect(distance(t), closeTo(1, 1e-9));
        }
      }
      expect(hits, inInclusiveRange(200, 1800));
    });
  });
}

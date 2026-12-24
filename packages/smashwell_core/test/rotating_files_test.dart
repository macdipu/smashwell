import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/obstacles.dart';
import 'support/shard_geometry.dart';
import 'support/well.dart';

/// The real shard files of rotating panes, played with the rules. The other
/// tests of the rules use made-up glass.
void main() {
  final balance = Balance.parse(balanceText());
  final floating = balanceWith(physics: {'ballGravity': 0});
  final skip = rotatingPatterns.isEmpty
      ? 'The files are not in assets/ yet. Set GLASS_FOLDER to try new ones'
      : null;

  WellGameSim wellOf(PanePlacement pane, ShardLayout glass, Balance rules) =>
      WellGameSim(
        rules,
        seed: 1,
        glass: [glass],
        rooms: (index) => index > 0
            ? const RoomPlan(world: 1, depth: 120, speed: 4)
            : RoomPlan(world: 1, depth: 120, speed: 4, panes: [pane]),
      );

  PanePlacement turning(double depth, double angle) => PanePlacement.rotating(
    depth: depth,
    gapX: 0.9 * math.cos(angle),
    gapZ: 0.9 * math.sin(angle),
  );

  test('there are 4 patterns, with the opening of the balance', () {
    expect(rotatingPatterns, [1, 2, 3, 4]);
    final distance = balance.rotatingDistance * 3;
    final radius = balance.rotatingSize * 3;
    for (final pattern in rotatingPatterns) {
      final glass = ShardLayout.parse(rotatingShardText(pattern));
      expect(glass.type, PaneType.rotating);
      expect(glass.pattern, pattern);
      final shape = ShardGeometry.loadRotating(pattern);
      expect(
        shape.toGlass(distance, 0, 0),
        inInclusiveRange(radius - 0.04, radius),
      );
      for (var i = 0; i < 24; i++) {
        final angle = i * math.pi / 12;
        final x = distance + (radius + 0.04) * math.cos(angle);
        expect(shape.toGlass(x, (radius + 0.04) * math.sin(angle), 0), 0);
      }
    }
  }, skip: skip);

  test('the camera falls through a whole pane always within 0.23 s of the '
      'third beat, and never from 0.27 s on', () {
    for (final pattern in rotatingPatterns) {
      final glass = ShardLayout.parse(rotatingShardText(pattern));
      var passed = 0;
      for (final start in [0.0, 1.0, 4.0]) {
        // Every step of one turn. The camera falls 1/15 m a step.
        for (var step = 60; step < 210; step++) {
          final sim = wellOf(turning(step / 15, start), glass, balance);
          final depth = sim.state.panes.single.depth;
          final events = <GameEvent>[];
          while (sim.state.cameraDepth < depth) {
            events.addAll(run(sim, 1));
          }
          final isClear = events.isEmpty;
          final fromBeat = ((sim.state.step % 150) - 75).abs() / 60;
          final reason = 'pattern $pattern, start $start, $fromBeat s';
          if (fromBeat <= 0.23) expect(isClear, isTrue, reason: reason);
          if (fromBeat >= 0.27) expect(isClear, isFalse, reason: reason);
          if (isClear) passed++;
        }
      }
      // Of 450. The rules say about a fifth.
      expect(passed, inInclusiveRange(81, 99), reason: 'pattern $pattern');
    }
  }, skip: skip);

  test('a hit on the axis clears the way at any time of a turn', () {
    for (final pattern in rotatingPatterns) {
      final glass = ShardLayout.parse(rotatingShardText(pattern));
      var hits = 0;
      for (var step = 1; step <= 150; step++) {
        final sim = wellOf(turning(20, 3), glass, floating);
        run(sim, step - 1);
        ballAt(sim, 0, 19.75, 0);
        final events = run(sim, 2);
        if (events.isEmpty) continue; // Through the opening.
        hits++;
        expect(events.single, isA<PaneBroken>());
        expect(run(sim, 330).whereType<Crashed>(), isEmpty, reason: '$step');
      }
      expect(hits, inInclusiveRange(45, 70), reason: 'pattern $pattern');
    }
  }, skip: skip);

  test('a hit beside the axis clears the way about as often as with a gap '
      'pane', () {
    const camera = 0.6;
    // Shares of first hits after which no glass is in the way of the camera.
    // Only hits on glass count, with the pane where the camera would crash.
    double share(ShardGeometry shape, double out, {required bool isTurning}) {
      var hits = 0;
      var clear = 0;
      for (var turn = 0; turn < 48; turn++) {
        final angle = turn * math.pi / 24;
        // The pane's own middle, with its opening starting towards +x.
        final middle = isTurning ? 0.45 : 0.0;
        if (shape.toGlass(-middle, 0, angle) >= camera) continue;
        for (var i = 0; i < 48; i++) {
          final x = out * math.cos(i * math.pi / 24) - middle;
          final z = out * math.sin(i * math.pi / 24);
          if (shape.toGlass(x, z, angle) > 0) continue;
          hits++;
          final gone = shape.released(x, z, angle, 0.9);
          final isClear = [
            for (var id = 0; id < shape.count; id++)
              if (!gone.contains(id)) shape.distance(id, -middle, 0, angle),
          ].every((distance) => distance >= camera);
          if (isClear) clear++;
        }
      }
      return clear / hits;
    }

    for (final out in [0.0, 0.29, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.2]) {
      final gap = [
        for (final p in gapPatterns)
          share(ShardGeometry.loadGap(p), out, isTurning: false),
      ];
      final rotating = [
        for (final p in rotatingPatterns)
          share(ShardGeometry.loadRotating(p), out, isTurning: true),
      ];
      double average(List<double> shares) =>
          shares.reduce((a, b) => a + b) / shares.length;
      final reason = '$out m: gap $gap, rotating $rotating';
      // The hit clears 0.9 m, and the camera needs 0.6 m.
      if (out < 0.3) expect(rotating, everyElement(1), reason: reason);
      expect(
        average(rotating),
        // No spec asks for this margin. It was chosen from the first files,
        // where the largest difference was 0.096, at 0.6 m.
        greaterThan(average(gap) - 0.1),
        reason: reason,
      );
    }
  }, skip: skip);
}

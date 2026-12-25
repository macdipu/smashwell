import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/obstacles.dart';
import 'support/shard_geometry.dart';
import 'support/well.dart';

/// The real shard files of iris, linked and Heart panes, played with the rules.
/// The other tests of the rules use made-up glass.
void main() {
  final balance = Balance.parse(balanceText());
  final floating = balanceWith(physics: {'ballGravity': 0});

  String? skipOf(String type) => patternsOf(type).isEmpty
      ? 'The files are not in assets/ yet. Set GLASS_FOLDER to try new ones'
      : null;

  ShardLayout glassOf(String type, int pattern) =>
      ShardLayout.parse(shardTextOf(type, pattern));

  /// Falls at 4 m/s, so 1/15 m a step.
  WellGameSim wellOf(
    List<PanePlacement> panes,
    ShardLayout glass,
    Balance rules, {
    int seed = 1,
  }) => WellGameSim(
    rules,
    seed: seed,
    glass: [glass],
    rooms: (index) => RoomPlan(
      world: 1,
      depth: 120,
      speed: 4,
      panes: index == 0 ? panes : const [],
    ),
  );

  PanePlacement paneOf(PaneType type, double depth) =>
      PanePlacement(type: type, depth: depth);

  /// 2 m apart, the first at this depth.
  List<PanePlacement> linkedPanes(int count, double depth) => [
    for (var i = 0; i < count; i++)
      PanePlacement.linked(depth: depth + 2 * i, group: 0),
  ];

  for (final (type, thickness) in [
    (PaneType.iris, 0.05),
    (PaneType.linked, 0.05),
    (PaneType.heart, 0.24),
  ]) {
    final name = type.name;
    // The fewest that a room may have.
    final count = type == PaneType.linked ? 2 : 1;
    List<PanePlacement> panesAt(double depth) =>
        count > 1 ? linkedPanes(count, depth) : [paneOf(type, depth)];

    test('$name: there are 4 patterns, which the rules accept', () {
      expect(patternsOf(name), [1, 2, 3, 4]);
      for (final pattern in patternsOf(name)) {
        final glass = glassOf(name, pattern);
        expect(glass.type, type);
        expect(glass.pattern, pattern);
        expect(glass.thickness, thickness);
        expect(glass.count, inInclusiveRange(12, 24));
        if (type == PaneType.iris) {
          expect(glass.shardAcross(balance.irisBlades), isNull);
        }
      }
    }, skip: skipOf(name));

    test('$name: a hit on the axis leaves glass at the rim and clears the '
        'way', () {
      for (final pattern in patternsOf(name)) {
        final glass = glassOf(name, pattern);
        final sim = wellOf(panesAt(22), glass, balance);
        // At step 315 an iris pane is closed, and at step 330 too.
        run(sim, 314);
        final events = <GameEvent>[];
        for (var hit = 0; hit < 4 && sim.state.panes.first.isWhole; hit++) {
          ballAt(sim, 0, 21.7, 0);
          events.addAll(run(sim, 1));
        }
        final broken = events.whereType<PaneBroken>().toList();
        expect(broken, hasLength(count));
        // Only a linked pane loses all of its shards at any hit.
        expect(
          broken.first.releasedShards.length,
          type == PaneType.linked ? glass.count : lessThan(glass.count),
        );
        expect(run(sim, 60).whereType<Crashed>(), isEmpty, reason: '$pattern');
        expect(sim.state.cameraDepth, greaterThan(22));
      }
    }, skip: skipOf(name));

    test('$name: a crash takes all shards', () {
      for (final pattern in patternsOf(name)) {
        final glass = glassOf(name, pattern);
        // Reached at step 180, when an iris pane is closed.
        final sim = wellOf(panesAt(12), glass, balance);
        final events = run(sim, 190);
        expect(
          events.first,
          isA<Crashed>().having((e) => e.type, 'type', type),
        );
        final broken = events.skip(1).cast<PaneBroken>().toList();
        expect(broken, hasLength(count));
        for (final event in broken) {
          expect(event.releasedShards, hasLength(glass.count));
        }
      }
    }, skip: skipOf(name));
  }

  group('iris:', () {
    test('the camera falls through a whole pane inside the open beats, and '
        'crashes at any other time', () {
      for (final pattern in patternsOf('iris')) {
        final glass = glassOf('iris', pattern);
        for (var step = 60; step < 210; step++) {
          final sim = wellOf(
            [paneOf(PaneType.iris, step / 15)],
            glass,
            balance,
            seed: step,
          );
          final depth = sim.state.panes.single.depth;
          final events = <GameEvent>[];
          while (sim.state.cameraDepth < depth) {
            events.addAll(run(sim, 1));
          }
          final inTurn = sim.state.step % 150;
          expect(events.isEmpty, inTurn > 75, reason: '$pattern, $inTurn');
        }
      }
    });

    test('a hit on the axis clears the way at any time', () {
      for (final pattern in patternsOf('iris')) {
        final glass = glassOf('iris', pattern);
        var hits = 0;
        for (var before = 1; before <= 150; before++) {
          // The camera arrives at step 330, while a whole pane is closed.
          final sim = wellOf(
            [paneOf(PaneType.iris, 22)],
            glass,
            balance,
            seed: before,
          );
          run(sim, 330 - before - 1);
          ballAt(sim, 0, 21.8, 0);
          final isHit = run(sim, 1).isNotEmpty;
          if (isHit) hits++;
          final events = run(sim, before + 5);
          expect(events.whereType<Crashed>().isEmpty, isHit, reason: '$before');
        }
        expect(hits, inInclusiveRange(54, 58), reason: '$pattern');
      }
    });

    test('a hit loses the shards near it, where the blades are then', () {
      final blades = balance.irisBlades;
      final random = SeededRandom(3);
      for (final pattern in patternsOf('iris')) {
        final glass = glassOf('iris', pattern);
        final shape = ShardGeometry.loadType('iris', pattern);
        final bladeOf = [
          for (var id = 0; id < glass.count; id++)
            blades.bladeAt(
              glass.outlineOf(id).areaCentre.$1,
              glass.outlineOf(id).areaCentre.$2,
            ),
        ];
        var hits = 0;
        for (var i = 0; i < 150; i++) {
          final sim = wellOf(
            [paneOf(PaneType.iris, 100)],
            glass,
            floating,
            seed: i,
          );
          run(sim, i);
          final out = 2.7 * math.sqrt(random.nextDouble());
          final angle = 2 * math.pi * random.nextDouble();
          ballAt(sim, out * math.cos(angle), 99.8, out * math.sin(angle));
          final events = run(sim, 1);
          if (events.isEmpty) continue;
          hits++;
          final pane = sim.state.panes.single;
          final event = events.single as PaneBroken;
          final cos = math.cos(pane.angle);
          final sin = math.sin(pane.angle);
          final x = event.x * cos + event.z * sin;
          final z = event.z * cos - event.x * sin;
          for (var id = 0; id < glass.count; id++) {
            final distance = shape.distance(
              id,
              x - blades.shiftX(bladeOf[id], pane.opening),
              z - blades.shiftZ(bladeOf[id], pane.opening),
              0,
            );
            if (distance < 0.899) {
              expect(event.releasedShards, contains(id), reason: '$i');
            }
            // Others fall only if nothing holds them.
            if (distance > 0.901 && event.releasedShards.contains(id)) {
              expect(shape.touchesRim(id), isFalse, reason: '$i, $id');
            }
          }
        }
        expect(hits, greaterThan(100));
      }
    });

    test('a hit beside the axis of a closed pane clears the way about as '
        'often as with flat glass', () {
      double share(ShardGeometry shape, double out) {
        var clear = 0;
        for (var i = 0; i < 180; i++) {
          final x = out * math.cos(i * math.pi / 90);
          final z = out * math.sin(i * math.pi / 90);
          final gone = shape.released(x, z, 0, 0.9);
          if ([
            for (var id = 0; id < shape.count; id++)
              if (!gone.contains(id)) shape.distance(id, 0, 0, 0),
          ].every((distance) => distance >= 0.6)) {
            clear++;
          }
        }
        return clear / 180;
      }

      for (var step = 0; step <= 48; step++) {
        final out = step * 0.025;
        double average(String type) => [
          for (final pattern in patternsOf(type))
            share(ShardGeometry.loadType(type, pattern), out) / 4,
        ].reduce((a, b) => a + b);
        final (iris, flat) = (average('iris'), average('flat'));
        final reason = '$out m: iris $iris, flat $flat';
        // The hit clears 0.9 m, and the camera needs 0.6 m.
        if (out < 0.3) expect(iris, closeTo(1, 1e-9), reason: reason);
        if (step > 36) {
          // All blades meet on the axis, so glass stays there when the hit is
          // more than 0.9 m away.
          expect(iris, 0, reason: reason);
        } else {
          // No spec asks for this margin. It was chosen from the first files,
          // where the iris was behind only from 0.325 to 0.475 m, by at most
          // 0.121.
          expect(iris, greaterThan(flat - 0.15), reason: reason);
        }
      }
    });
  }, skip: skipOf('iris'));

  test('linked: a hit at the rim of any pane shatters the whole group', () {
    for (final pattern in patternsOf('linked')) {
      final glass = glassOf('linked', pattern);
      for (var hit = 0; hit < 3; hit++) {
        final sim = wellOf(linkedPanes(3, 20), glass, floating);
        ballAt(sim, 2.6, 19.8 + 2 * hit, 0);
        final events = run(sim, 1);
        expect(events, hasLength(3));
        for (final event in events.cast<PaneBroken>()) {
          expect(event.releasedShards, hasLength(glass.count));
        }
        expect(run(sim, 400).whereType<Crashed>(), isEmpty);
      }
    }
  }, skip: skipOf('linked'));

  test('Heart: it cracks three times at its full thickness, and breaks at the '
      'fourth hit', () {
    for (final pattern in patternsOf('heart')) {
      final sim = wellOf(
        [paneOf(PaneType.heart, 20)],
        glassOf('heart', pattern),
        floating,
      );
      for (final left in [3, 2, 1]) {
        final ball = ballAt(sim, 0.1, 19.6, 0);
        final event = run(sim, 1).single as PaneCracked;
        expect(event.hitsLeft, left);
        // It turns back where it touches the top, 0.12 m above the middle.
        expect(ball.velocityDepth, lessThan(0));
        expect(ball.depth, lessThan(20 - 0.12 - 0.15));
        ball.active = false;
      }
      ballAt(sim, 0.1, 19.6, 0);
      expect(run(sim, 1).single, isA<PaneBroken>());
      expect(run(sim, 330).whereType<Crashed>(), isEmpty);
    }
  }, skip: skipOf('heart'));
}

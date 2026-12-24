import 'dart:io';
import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';

/// The 24 worlds and Endless, as `balance.json` and `docs/levels.md` have them.
void main() {
  final balance = Balance.parse(balanceText());
  final levels = balance.levels;
  final spec = File('../../docs/levels.md').readAsStringSync();
  final worlds = [for (var w = 1; w <= balance.worldCount; w++) w];

  int metres(String text) => int.parse(text.replaceAll(',', ''));

  test('worlds 13 to 24 rise from 9.6 to 11.8 m/s by 0.2 a world', () {
    expect(balance.worldCount, 24);
    for (var world = 13; world <= 24; world++) {
      final speed = 9.6 + (world - 13) * 0.2;
      expect(balance.worldSpeed(world), closeTo(speed, 1e-9));
      expect(balance.roomDepth(world), closeTo(speed * 30, 1e-9));
    }
  });

  test('no world is slower than the one before, and Endless is faster than '
      'the last', () {
    for (final world in worlds.skip(1)) {
      expect(
        balance.worldSpeed(world),
        greaterThan(balance.worldSpeed(world - 1)),
      );
    }
    expect(
      balance.endlessSpeed(1),
      greaterThan(balance.worldSpeed(balance.worldCount)),
    );
  });

  test('every room of Endless falls at 12 m/s', () {
    for (final room in [1, 2, 13, 500]) {
      expect(balance.endlessSpeed(room), 12);
    }
  });

  test('each world starts where the world table says, and Endless at '
      '38,124 m', () {
    final starts = {
      for (final row in RegExp(
        r'^\| w(\d\d) \|.*\| ([\d,]+) \|$',
        multiLine: true,
      ).allMatches(spec))
        int.parse(row.group(1)!): metres(row.group(2)!),
    };
    expect(starts, hasLength(balance.worldCount + 1));
    var depth = 0.0;
    for (final world in worlds) {
      expect(starts[world], depth, reason: 'world $world');
      depth += balance.roomDepth(world) * roomsPerWorld;
    }
    expect(depth, 38124);
    expect(starts[0], depth);
  });

  test('R1: the clear view is long enough at the speed of every world', () {
    for (final speed in [
      for (final world in worlds) balance.worldSpeed(world),
      balance.endlessSpeed(1),
    ]) {
      expect(levels.clearView, greaterThan(speed * levels.visibleSeconds));
    }
  });

  group('budgets:', () {
    /// Throws, balls back and what is left, as above the table in the spec.
    (int, int, int) sums(int world) {
      final budget = levels.budget(world);
      var gems = 0;
      var value = 0;
      for (final kind in GemKind.values) {
        gems += budget.gems(kind);
        value += budget.gems(kind) * balance.gemBalls(kind);
      }
      // One more for each thick pane, as it needs two hits.
      final throws =
          (budget.panes +
              budget.thickPanes * (balance.thickPaneHits - 1) +
              gems) *
          balance.throwCost;
      final back = (value * 0.7).round();
      return (throws, back, back - throws);
    }

    test('throws, balls back and net in the table are added up right', () {
      final rows = RegExp(
        r'^\| (\d+) \| \d+ \(\d+\) \| \d+ \| \d+ \| \d+ \| (\d+) \| (\d+) '
        r'\| \+(\d+) \|$',
        multiLine: true,
      ).allMatches(spec).toList();
      expect(rows, hasLength(balance.worldCount));
      for (final row in rows) {
        final [world, throws, back, net] = [
          for (var i = 1; i <= 4; i++) int.parse(row.group(i)!),
        ];
        expect(sums(world), (throws, back, net), reason: 'world $world');
      }
    });

    test('no world has fewer panes or thick panes than the one before', () {
      for (final world in worlds.skip(1)) {
        final before = levels.budget(world - 1);
        final budget = levels.budget(world);
        expect(budget.panes, greaterThanOrEqualTo(before.panes));
        expect(budget.thickPanes, greaterThanOrEqualTo(before.thickPanes));
      }
    });

    test('worlds 13 to 24 give back as much as worlds 1 to 12 do', () {
      final nets = [for (final world in worlds.take(12)) sums(world).$3];
      for (final world in worlds.skip(12)) {
        expect(
          sums(world).$3,
          inInclusiveRange(nets.reduce(math.min), nets.reduce(math.max)),
        );
      }
    });

    test('Endless is as generous with world 24 as it was with world 12', () {
      expect(levels.budget(0), same(levels.budget(24)));
      expect(sums(0).$3, sums(12).$3);
    });
  });

  group('featured mixes of worlds 13 to 24:', () {
    final later = worlds.skip(12).toList();

    test('they are those of the world table', () {
      const names = {
        'gap panes': ObstacleType.gapPane,
        'rotating panes': ObstacleType.rotatingPane,
        'doors': ObstacleType.door,
        'thick glass': ObstacleType.thickPane,
        'rods': ObstacleType.rods,
        'frosted panes': ObstacleType.frostedPane,
        'iris panes': ObstacleType.irisPane,
        'wind zones': ObstacleType.windZone,
        'linked panes': ObstacleType.linkedPanes,
      };
      final rows = RegExp(
        r'^\| w(\d\d) \|[^|]*\| Mix: ([^|]*) \|',
        multiLine: true,
      ).allMatches(spec).toList();
      expect([for (final row in rows) int.parse(row.group(1)!)], later);
      for (final row in rows) {
        final world = int.parse(row.group(1)!);
        expect(levels.hasMix(world), isTrue);
        expect({
          for (final name in row.group(2)!.split(', ')) names[name],
        }, levels.shownIn(world));
      }
    });

    test('two worlds in a row have nothing in common', () {
      for (final world in later.skip(1)) {
        expect(
          levels.shownIn(world).intersection(levels.shownIn(world - 1)),
          isEmpty,
          reason: 'world $world',
        );
      }
    });

    test('no mix comes twice, and each obstacle is in 2 or more', () {
      final mixes = {
        for (final world in later)
          (levels.shownIn(world).map((type) => type.name).toList()..sort())
              .join(' '),
      };
      expect(mixes, hasLength(later.length));
      for (final type in ObstacleType.values) {
        // Flat panes are in every room anyway.
        if (type == ObstacleType.flatPane || type == ObstacleType.heartPane) {
          continue;
        }
        expect(
          later.where((world) => levels.shownIn(world).contains(type)).length,
          greaterThanOrEqualTo(2),
          reason: type.name,
        );
      }
    });
  });
}

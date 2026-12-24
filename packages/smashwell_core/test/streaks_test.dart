import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/glass.dart';
import 'support/well.dart';

/// The rules of the streak that `run_rules_test.dart` and `throwing_test.dart`
/// do not cover: there are the levels 8, 16 and 24, the cost of a throw and
/// where extra balls fly.
void main() {
  final balance = Balance.parse(balanceText());

  /// Rooms of 20 m that take 300 steps each, with a gem every 4 m.
  WellGameSim gemRun({
    Balance? rules,
    bool Function(int gem)? isAside,
    List<PanePlacement> panes = const [],
    int worldRooms = 100,
  }) => WellGameSim(
    rules ?? balance,
    seed: 1,
    glass: [cross()],
    rooms: (index) => RoomPlan(
      world: 1 + index ~/ worldRooms,
      depth: 20,
      speed: 4,
      panes: index == 0 ? panes : const [],
      gems: [
        for (var i = 0; i < 5; i++)
          GemPlacement(
            kind: GemKind.amber,
            x: isAside?.call(index * 5 + i) ?? false ? 2.4 : 0,
            depth: 2.0 + i * 4,
            z: 0,
          ),
      ],
    ),
  );

  /// Throws straight down whenever no ball flies, until [gems] were broken or
  /// missed. Returns the events with the streak after each.
  List<(int, GameEvent)> play(WellGameSim sim, int gems) {
    final events = <(int, GameEvent)>[];
    var streak = 0;
    var passed = 0;
    while (passed < gems && sim.state.step < 20000) {
      if (liveBalls(sim).isEmpty) sim.throwBall(straightDown);
      for (final event in sim.step()) {
        if (event is GemBroken) streak++;
        if (event is GemMissed || event is Crashed) streak = 0;
        if (event is GemBroken || event is GemMissed) passed++;
        events.add((streak, event));
      }
    }
    expect(passed, gems);
    return events;
  }

  List<(int, int, int)> levelsOf(List<(int, GameEvent)> events) => [
    for (final (streak, event) in events)
      if (event is StreakLevelChanged)
        (streak, event.level, event.ballsPerThrow),
  ];

  test('streak levels come from the balance, however many there are', () {
    final rules = balanceWith(
      top: {
        'startBalls': 1000,
        'streakLevels': [2, 3, 5, 9],
      },
      physics: {'ballLifeSeconds': 0.08},
    );
    final events = play(gemRun(rules: rules), 12);
    expect(levelsOf(events), [(2, 1, 2), (3, 2, 3), (5, 3, 4), (9, 4, 5)]);
    final last = events.map((e) => e.$2).whereType<BallThrown>().last;
    expect((last.ballsInThrow, last.cost), (5, 1));
  });

  test('gem missed: the streak starts again from 0 and must reach 8', () {
    // Balls that reach only the next gem, so that none is hit before the miss
    // above it counts.
    final sim = gemRun(
      rules: balanceWith(
        top: {'startBalls': 1000},
        physics: {'ballLifeSeconds': 0.08},
      ),
      isAside: (gem) => gem == 17,
    );
    final events = play(sim, 27);
    expect(levelsOf(events), [(8, 1, 2), (16, 2, 3), (0, 0, 1), (8, 1, 2)]);
    expect((sim.state.streak, sim.state.streakLevel), (9, 1));
    expect(sim.state.ballsPerThrow, 2);
  });

  test('crash: the streak falls from the highest level to 0 at once', () {
    final sim = gemRun(
      panes: const [PanePlacement(type: PaneType.flat, depth: 1)],
    );
    inside(sim)
      ..streak = 30
      ..streakLevel = 3;
    final events = [for (var n = 0; n < 15; n++) ...sim.step()];
    expect(events.whereType<Crashed>(), hasLength(1));
    expect(events.last, const StreakLevelChanged(level: 0, ballsPerThrow: 1));
    expect((sim.state.streak, sim.state.streakLevel), (0, 0));
  });

  test('a throw after a reset has one ball, also in the step of a miss', () {
    // The camera reaches the gem at 2 m in step 30, after the throws of that
    // step.
    for (final (step, balls) in [(30, 4), (31, 1)]) {
      final sim = gemRun(isAside: (_) => true);
      inside(sim)
        ..streak = 24
        ..streakLevel = 3;
      while (sim.state.step < step - 1) {
        sim.step();
      }
      final thrown = throwNow(sim, straightDown).first as BallThrown;
      expect(thrown.ballsInThrow, balls, reason: 'step $step');
    }
  });

  test('the streak goes on through rooms and worlds', () {
    // 5 gems in a room, and a new world after every 2 rooms.
    final sim = gemRun(worldRooms: 2);
    final events = play(sim, 25);
    expect(levelsOf(events), [(8, 1, 2), (16, 2, 3), (24, 3, 4)]);
    expect(sim.state.streak, 25);
    expect(sim.state.world, greaterThan(1));
    expect(
      events.map((entry) => entry.$2).whereType<WorldEntered>().length,
      greaterThan(1),
    );
  });

  test('throws that hit nothing and broken panes leave the streak alone', () {
    final sim = gemRun(
      isAside: (_) => true,
      panes: const [PanePlacement(type: PaneType.flat, depth: 1.5)],
    );
    inside(sim)
      ..streak = 8
      ..streakLevel = 1;
    sim.step();
    final aside = Aim(x: -1, depth: 1, z: 0);
    final events = [
      ...throwNow(sim, straightDown),
      ...throwNow(sim, aside),
      for (var n = sim.state.step; n < 27; n++) ...sim.step(),
    ];
    expect(events.whereType<PaneBroken>(), isNotEmpty);
    expect(events.whereType<StreakLevelChanged>(), isEmpty);
    expect((sim.state.streak, sim.state.streakLevel), (8, 1));
  });
}

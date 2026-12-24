import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/glass.dart';
import 'support/obstacles.dart';
import 'support/well.dart';

const _used = PowerUpUsed(kind: PowerUpKind.rain);
const _ended = PowerUpEnded(kind: PowerUpKind.rain);

void main() {
  final balance = Balance.parse(balanceText());

  /// Falls at 4 m/s through 20 m, so each room takes 300 steps. Only the first
  /// has anything in it.
  WellGameSim wellOf({
    int startBalls = 30,
    List<double> panes = const [],
    List<GemPlacement> gems = const [],
    List<PowerUpPlacement> powerUps = const [],
    double depth = 120,
  }) => WellGameSim(
    balanceWith(top: {'startBalls': startBalls}),
    seed: 1,
    glass: [cross()],
    rooms: (index) => index > 0
        ? RoomPlan(world: 1, depth: depth, speed: 4)
        : RoomPlan(
            world: 1,
            depth: depth,
            speed: 4,
            panes: [
              for (final depth in panes)
                PanePlacement(type: PaneType.flat, depth: depth),
            ],
            gems: gems,
            powerUps: powerUps,
          ),
  );

  List<GameEvent> use(WellGameSim sim, PowerUpKind kind) {
    inside(sim).heldPowerUp = kind;
    return (sim..usePowerUp()).step();
  }

  /// Uses a Rain in the next step.
  WellGameSim rain(WellGameSim sim) {
    expect(use(sim, PowerUpKind.rain), contains(_used));
    return sim;
  }

  /// Loses the last ball to a throw at nothing, with Rain active. The ball is
  /// taken away.
  WellGameSim emptied({double depth = 120, List<double> panes = const []}) {
    final sim = rain(wellOf(startBalls: 1, depth: depth, panes: panes));
    inside(sim).ballCount = 0;
    return sim;
  }

  /// The events up to and with this step, each with its step.
  List<(int, GameEvent)> eventsTo(WellGameSim sim, int step) {
    final events = <(int, GameEvent)>[];
    while (sim.state.step < step && sim.state.phase == RunPhase.playing) {
      events.addAll(sim.step().map((event) => (sim.state.step, event)));
    }
    return events;
  }

  void clearBalls(WellGameSim sim) {
    for (final ball in inside(sim).balls) {
      ball.active = false;
    }
  }

  group('throws cost nothing', () {
    test('for 5 s, from the step of its event', () {
      final sim = wellOf()
        ..step()
        ..throwBall(straightDown);
      // Used in the same step as the throw.
      expect(use(sim, PowerUpKind.rain), [
        _used,
        const BallThrown(ballsInThrow: 1, cost: 0, ballsLeft: 30),
      ]);
      expect(sim.state.activePowerUpStepsLeft, 300);
      expect(sim.state.fallSpeed, 4);
      eventsTo(sim, 300);
      expect(throwNow(sim, straightDown), [
        const BallThrown(ballsInThrow: 1, cost: 0, ballsLeft: 30),
      ]);
      // The step in which it ends is no longer part of it.
      expect(throwNow(sim, straightDown), [
        _ended,
        const BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 29),
      ]);
    });

    test('also with a streak that throws several balls', () {
      final sim = rain(wellOf());
      inside(sim).streakLevel = 3;
      expect(throwNow(sim, straightDown), [
        const BallThrown(ballsInThrow: 4, cost: 0, ballsLeft: 30),
      ]);
      expect(liveBalls(sim), hasLength(4));
    });

    test('but at most 8 a second are allowed', () {
      final sim = rain(wellOf());
      var thrown = 0;
      for (var n = 0; n < 60; n++) {
        sim.throwBall(straightDown);
        thrown += sim.step().whereType<BallThrown>().length;
      }
      expect(thrown, 8);
    });

    test('a ball that hits nothing changes neither balls nor streak', () {
      final sim = rain(wellOf());
      inside(sim).streak = 5;
      throwNow(sim, straightDown);
      expect(eventsTo(sim, 250), isEmpty);
      expect((sim.state.ballCount, sim.state.streak), (30, 5));
    });

    test('a gem hit with a free ball pays in full', () {
      final sim = rain(
        wellOf(
          gems: const [GemPlacement(kind: GemKind.jade, x: 0, depth: 6, z: 0)],
        ),
      );
      throwNow(sim, straightDown);
      eventsTo(sim, 60);
      expect((sim.state.ballCount, sim.state.streak), (36, 1));
    });
  });

  group('edge case: Rain active with 0 balls', () {
    test('the player can throw, and the run ends when Rain ends', () {
      final sim = emptied();
      expect(eventsTo(sim, 50), isEmpty);
      expect(throwNow(sim, straightDown), [
        const BallThrown(ballsInThrow: 1, cost: 0, ballsLeft: 0),
      ]);
      final events = eventsTo(sim, 1000);
      expect([for (final (step, _) in events) step], [301, 301]);
      expect(events.first.$2, _ended);
      expect(events.last.$2, isA<RunEnded>());
    });

    test('without Rain a throw with 0 balls does nothing', () {
      final sim = wellOf(startBalls: 1);
      throwNow(sim, straightDown);
      expect(throwNow(sim, straightDown), isEmpty);
    });

    test('the run goes on if a gem brought balls', () {
      final sim = rain(
        wellOf(
          startBalls: 1,
          gems: const [GemPlacement(kind: GemKind.amber, x: 0, depth: 6, z: 0)],
        ),
      );
      inside(sim).ballCount = 0;
      throwNow(sim, straightDown);
      final events = eventsTo(sim, 1000);
      expect(events.first.$2, isA<GemBroken>());
      expect(events.last, (301, _ended));
      expect(sim.state.ballCount, 3);
    });

    test('a gem hit in the very step in which Rain ends saves the run', () {
      final sim = rain(
        wellOf(
          startBalls: 1,
          gems: const [
            GemPlacement(kind: GemKind.amber, x: 0, depth: 60, z: 0),
          ],
        ),
      );
      inside(sim).ballCount = 0;
      eventsTo(sim, 299);
      final ball = ballAt(sim, 0, 59, 0);
      expect(sim.step(), [_ended, isA<GemBroken>()]);
      ball.active = false;
      expect(eventsTo(sim, 400), isEmpty);
      expect(sim.state.phase, RunPhase.playing);
    });

    test('balls still in the air when Rain ends are waited for', () {
      // Thrown in step 290, and lives 180 steps.
      final sim = emptied();
      eventsTo(sim, 289);
      throwNow(sim, straightDown);
      final events = eventsTo(sim, 1000);
      expect(events.first, (301, _ended));
      expect(events.last.$1, 470);
      expect(events.last.$2, isA<RunEnded>());
      expect(events, hasLength(2));
      // It is no longer Rain, so nothing can be thrown meanwhile.
      final other = emptied();
      eventsTo(other, 299);
      throwNow(other, straightDown);
      expect(other.state.step, 300);
      expect(throwNow(other, straightDown), [_ended]);
    });

    test('one of those can still save the run', () {
      final sim = rain(
        wellOf(
          startBalls: 1,
          gems: const [
            GemPlacement(kind: GemKind.amber, x: 0, depth: 60, z: 0),
          ],
        ),
      );
      inside(sim).ballCount = 0;
      eventsTo(sim, 298);
      ballAt(sim, 0, 55, 0);
      final events = eventsTo(sim, 400);
      expect(events.map((e) => e.$2), [_ended, isA<GemBroken>()]);
      expect(sim.state.ballCount, 3);
    });

    test('a crash costs 0 balls and the streak, and the run goes on', () {
      final sim = emptied(panes: [6]);
      inside(sim)
        ..streak = 9
        ..streakLevel = 1;
      final events = [for (final (_, event) in eventsTo(sim, 200)) event];
      final crash = events.first as Crashed;
      expect((crash.ballsLost, crash.ballsLeft), (0, 0));
      expect((sim.state.streak, sim.state.streakLevel), (0, 0));
      expect(sim.state.phase, RunPhase.playing);
      expect(throwNow(sim, straightDown), hasLength(1));
    });

    test('a crash with balls costs 8 as ever, and the run goes on at 0', () {
      final sim = rain(wellOf(startBalls: 5, panes: [6]));
      final crash = eventsTo(sim, 200).first.$2 as Crashed;
      expect((crash.ballsLost, crash.ballsLeft), (5, 0));
      expect(sim.state.phase, RunPhase.playing);
      expect(sim.state.endReason, isNull);
    });

    test('it carries into the next room, which starts with 0 balls', () {
      final sim = wellOf(startBalls: 1, depth: 20);
      eventsTo(sim, 99);
      rain(sim);
      inside(sim).ballCount = 0;
      final events = eventsTo(sim, 1000);
      expect(events.take(3), [
        (
          300,
          const RoomEnded(world: 1, room: 1, ballsAtStart: 1, ballsAtEnd: 0),
        ),
        (300, const RoomEntered(world: 1, room: 2)),
        (400, _ended),
      ]);
      expect(events.last.$1, 400);
      expect((events.last.$2 as RunEnded).room, 2);
    });
  });

  group('used with 0 balls', () {
    test('it saves the run while the last ball still flies', () {
      final sim = wellOf(startBalls: 1);
      // Gone in step 181.
      throwNow(sim, straightDown);
      eventsTo(sim, 180);
      expect(use(sim, PowerUpKind.rain), [_used]);
      expect(liveBalls(sim), isEmpty);
      expect(sim.state.phase, RunPhase.playing);
      expect(throwNow(sim, straightDown), hasLength(1));
    });

    test('one that is only held does not', () {
      final sim = wellOf(startBalls: 1);
      throwNow(sim, straightDown);
      inside(sim).heldPowerUp = PowerUpKind.rain;
      final (step, event) = eventsTo(sim, 1000).single;
      expect(step, 181);
      expect(event, isA<RunEnded>());
    });
  });

  group('replaced with 0 balls', () {
    test('by another kind: Rain ends, and with it the run', () {
      for (final kind in [PowerUpKind.feather, PowerUpKind.burst]) {
        final sim = emptied();
        eventsTo(sim, 50);
        final events = use(sim, kind);
        expect(events, [_ended, PowerUpUsed(kind: kind), isA<RunEnded>()]);
      }
    });

    test('but balls still in the air are waited for', () {
      final sim = emptied();
      throwNow(sim, straightDown);
      expect(use(sim, PowerUpKind.feather), hasLength(2));
      expect(sim.state.phase, RunPhase.playing);
      expect(throwNow(sim, straightDown), isEmpty);
    });

    test('by another Rain: the run goes on for its full time', () {
      final sim = emptied();
      eventsTo(sim, 50);
      expect(use(sim, PowerUpKind.rain), [_ended, _used]);
      final events = eventsTo(sim, 1000);
      expect(events.first, (351, _ended));
      expect(events.last.$2, isA<RunEnded>());
    });

    test('Rain in place of another keeps the run going', () {
      final sim = wellOf(startBalls: 1);
      use(sim, PowerUpKind.feather);
      throwNow(sim, straightDown);
      expect(use(sim, PowerUpKind.rain).last, _used);
      clearBalls(sim);
      sim.step();
      expect(sim.state.phase, RunPhase.playing);
      expect(sim.state.fallSpeed, 4);
    });
  });

  group('why a run ended after Rain', () {
    RunEndReason? reasonOf(WellGameSim sim) {
      while (sim.state.phase == RunPhase.playing) {
        if (sim.state.step > 3000) fail('the run goes on');
        expect(sim.state.endReason, isNull);
        sim.step();
      }
      return sim.state.endReason;
    }

    test(
      'a crash took the last balls: free throws after it change nothing',
      () {
        final sim = rain(wellOf(startBalls: 5, panes: [6]));
        eventsTo(sim, 100);
        expect(sim.state.ballCount, 0);
        throwNow(sim, straightDown);
        expect(reasonOf(sim), RunEndReason.crash);
      },
    );

    test('the last ball was thrown before Rain: out of balls, also after a '
        'crash that costs nothing', () {
      final sim = wellOf(startBalls: 1, panes: [6]);
      throwNow(sim, straightDown);
      inside(sim).balls.first.depth = 8;
      rain(sim);
      expect(eventsTo(sim, 100).first.$2, isA<Crashed>());
      throwNow(sim, straightDown);
      expect(reasonOf(sim), RunEndReason.outOfBalls);
    });
  });

  test('every kind is held when hit, used once, and works for its time', () {
    for (final kind in PowerUpKind.values) {
      final sim = wellOf(
        powerUps: [PowerUpPlacement(kind: kind, x: 0, depth: 6, z: 0)],
      );
      inside(sim).heldPowerUp = PowerUpKind.values[(kind.index + 1) % 3];
      throwNow(sim, straightDown);
      final hit = eventsTo(sim, 60).single.$2 as PowerUpCollected;
      expect(hit.kind, kind);
      expect(sim.state.heldPowerUp, kind);
      expect(sim.state.activePowerUp, isNull);
      expect((sim..usePowerUp()).step(), [PowerUpUsed(kind: kind)]);
      expect(sim.state.heldPowerUp, isNull);
      expect((sim..usePowerUp()).step(), isEmpty);
      final steps = stepsIn(balance.powerUpSeconds(kind));
      expect(eventsTo(sim, 1000), [(61 + steps, PowerUpEnded(kind: kind))]);
    }
  });
}

import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/glass.dart';
import 'support/well.dart';

const PowerUpKind _feather = PowerUpKind.feather;

PowerUpPlacement _at(double depth, {double x = 0, double z = 0}) =>
    PowerUpPlacement(kind: _feather, x: x, depth: depth, z: z);

const _used = PowerUpUsed(kind: _feather);
const _ended = PowerUpEnded(kind: _feather);
const _roomEnded = RoomEnded(
  world: 1,
  room: 1,
  ballsAtStart: 30,
  ballsAtEnd: 30,
);

void main() {
  final balance = Balance.parse(balanceText());
  final floating = balanceWith(physics: {'ballGravity': 0});

  Balance feather({double seconds = 5, double speedFactor = 0.5}) {
    final powerUps = balanceJson()['powerUps'] as Map<String, dynamic>;
    return balanceWith(
      top: {
        'powerUps': {
          ...powerUps,
          'feather': {'seconds': seconds, 'speedFactor': speedFactor},
        },
      },
    );
  }

  WellGameSim runWith({
    Balance? rules,
    Iterable<PanePlacement> panes = const [],
    Iterable<GemPlacement> gems = const [],
    Iterable<PowerUpPlacement> powerUps = const [],
  }) => WellGameSim(
    rules ?? balance,
    seed: 1,
    glass: [cross()],
    rooms: oneRoom(
      rules ?? balance,
      panes: panes,
      gems: gems,
      powerUps: powerUps,
    ),
  );

  /// Empty rooms of these depths and speeds. The last one repeats.
  WellGameSim roomsOf(List<(int, double, double)> rooms, {Balance? rules}) =>
      WellGameSim(
        rules ?? balance,
        seed: 1,
        glass: [cross()],
        rooms: (index) {
          final (world, depth, speed) =
              rooms[math.min(index, rooms.length - 1)];
          return RoomPlan(world: world, depth: depth, speed: speed);
        },
      );

  void hold(WellGameSim sim) => inside(sim).heldPowerUp = _feather;

  /// Uses a Feather in the next step.
  List<GameEvent> useNow(WellGameSim sim) {
    hold(sim);
    return (sim..usePowerUp()).step();
  }

  /// The events up to and with this step, each with its step.
  List<(int, GameEvent)> eventsTo(WellGameSim sim, int step) {
    final events = <(int, GameEvent)>[];
    while (sim.state.step < step && sim.state.phase == RunPhase.playing) {
      events.addAll(sim.step().map((event) => (sim.state.step, event)));
    }
    return events;
  }

  double fallen(WellGameSim sim) =>
      sim.state.cameraDepth - sim.state.previousCameraDepth;

  group('collected by hitting it', () {
    test('it is held and says where it was, and pays nothing', () {
      final sim = runWith(powerUps: [_at(6, x: 0.2, z: -0.1)])..step();
      final item = sim.state.powerUps.single;
      expect((item.kind, item.x, item.depth, item.z), (_feather, 0.2, 6, -0.1));
      expect(item.isCollected, isFalse);
      throwNow(sim, straightDown);
      expect(sim.state.heldPowerUp, isNull);
      final (_, event) = eventsTo(sim, 20).single;
      expect(
        event,
        PowerUpCollected(
          powerUpId: item.id,
          kind: _feather,
          x: 0.2,
          depth: 6,
          z: -0.1,
        ),
      );
      final state = sim.state;
      expect(state.heldPowerUp, _feather);
      expect(state.activePowerUp, isNull);
      expect((state.ballCount, state.streak), (29, 0));
      expect(state.fallSpeed, 4);
    });

    test('it stays listed for its event, then leaves', () {
      final sim = runWith(powerUps: [_at(6), _at(5, x: 2)])..step();
      throwNow(sim, straightDown);
      PowerUpCollected? hit;
      for (var n = 0; n < 40 && hit == null; n++) {
        hit = sim.step().whereType<PowerUpCollected>().firstOrNull;
      }
      final item = sim.state.powerUps.firstWhere((p) => p.id == hit!.powerUpId);
      expect(item.isCollected, isTrue);
      sim.step();
      expect(sim.state.powerUps.map((item) => item.depth), [5]);
    });

    test('the ball keeps 60% of its speed and flies on', () {
      final sim = runWith(
        rules: floating,
        powerUps: [_at(6)],
        gems: const [GemPlacement(kind: GemKind.amber, x: 0, depth: 8, z: 0)],
      )..step();
      throwNow(sim, straightDown);
      final ball = inside(sim).balls.first;
      final before = ball.velocityDepth;
      while (sim.state.heldPowerUp == null && sim.state.step < 100) {
        sim.step();
      }
      expect(ball.velocityDepth, closeTo(before * 0.6, 1e-9));
      expect(eventsTo(sim, 40).single.$2, isA<GemBroken>());
    });

    test('several balls that hit it collect it once', () {
      final sim = runWith(powerUps: [_at(6)])..step();
      inside(sim).streakLevel = 3;
      throwNow(sim, straightDown);
      expect(eventsTo(sim, 40).single.$2, isA<PowerUpCollected>());
      expect(sim.state.streak, 0);
    });

    test('its size comes from the balance', () {
      // The ball has a radius of 0.15 m and passes 0.5 m beside the middle.
      for (final (radius, isHit) in [(0.45, true), (0.34, false)]) {
        final sim = runWith(
          rules: balanceWith(physics: {'powerUpRadius': radius}),
          powerUps: [_at(6, x: 0.5)],
        )..step();
        throwNow(sim, straightDown);
        eventsTo(sim, 40);
        expect(sim.state.heldPowerUp, isHit ? _feather : null);
      }
    });

    test('the nearer of a gem and a power-up is hit first', () {
      for (final (gem, item) in [(5.0, 7.0), (7.0, 5.0)]) {
        final sim = runWith(
          gems: [GemPlacement(kind: GemKind.amber, x: 0, depth: gem, z: 0)],
          powerUps: [_at(item)],
        )..step();
        throwNow(sim, straightDown);
        final events = [for (final (_, event) in eventsTo(sim, 60)) event];
        expect(events, hasLength(2));
        expect(
          events.first,
          gem < item ? isA<GemBroken>() : isNot(isA<GemBroken>()),
        );
      }
    });
  });

  test('missing a power-up does not reset the streak', () {
    final sim = runWith(powerUps: [_at(6, x: 1.5)]);
    inside(sim)
      ..streak = 9
      ..streakLevel = 1;
    eventsTo(sim, 89);
    expect(sim.state.powerUps, hasLength(1));
    // No event either.
    expect(sim.step(), isEmpty);
    expect(sim.state.powerUps.single.isCollected, isFalse);
    expect(sim.step(), isEmpty);
    expect(sim.state.powerUps, isEmpty);
    expect((sim.state.streak, sim.state.streakLevel), (9, 1));
    expect(sim.state.heldPowerUp, isNull);
  });

  test('edge case: a new power-up replaces the held one', () {
    final sim = runWith(powerUps: [_at(6)])..step();
    inside(sim).heldPowerUp = PowerUpKind.burst;
    throwNow(sim, straightDown);
    eventsTo(sim, 20);
    expect(sim.state.heldPowerUp, _feather);
    // Only one was held, also if both were Feathers.
    sim.usePowerUp();
    expect(sim.step(), [_used]);
    expect(sim.state.heldPowerUp, isNull);
    sim.usePowerUp();
    expect(sim.step(), isEmpty);
  });

  group('used with the button', () {
    test('the fall is at half speed for 5 s, from the step of its event', () {
      final sim = runWith();
      eventsTo(sim, 99);
      expect(useNow(sim), [_used]);
      final state = sim.state;
      expect(state.step, 100);
      expect((state.heldPowerUp, state.activePowerUp), (null, _feather));
      expect(state.activePowerUpStepsLeft, 300);
      expect(state.fallSpeed, 2);
      expect(fallen(sim), closeTo(2 / 60, 1e-12));
      for (var left = 299; left > 0; left--) {
        expect(sim.step(), isEmpty);
        expect(state.activePowerUpStepsLeft, left);
        expect((state.activePowerUp, state.fallSpeed), (_feather, 2));
        expect(fallen(sim), closeTo(2 / 60, 1e-12));
      }
      expect(state.step, 399);
      expect(sim.step(), [_ended]);
      expect(state.activePowerUp, isNull);
      expect((state.activePowerUpStepsLeft, state.fallSpeed), (0, 4));
      expect(fallen(sim), closeTo(4 / 60, 1e-12));
      // 100 steps at full speed and 300 at half speed.
      expect(state.cameraDepth, 250 * 120 / 1800);
    });

    test('its time and speed come from the balance', () {
      final sim = runWith(rules: feather(seconds: 2, speedFactor: 0.25));
      eventsTo(sim, 9);
      useNow(sim);
      expect(sim.state.fallSpeed, 1);
      expect(sim.state.activePowerUpStepsLeft, 120);
      expect(eventsTo(sim, 500), [(130, _ended)]);
    });

    test('nothing happens without one, and the tap is not kept for later', () {
      final sim = runWith(powerUps: [_at(6)])
        ..step()
        ..usePowerUp();
      expect(sim.step(), isEmpty);
      throwNow(sim, straightDown);
      expect(eventsTo(sim, 60).map((e) => e.$2), [isA<PowerUpCollected>()]);
      expect(sim.state.heldPowerUp, _feather);
      expect(sim.state.activePowerUp, isNull);
    });

    test('two taps in one step use it once', () {
      final sim = runWith()..step();
      hold(sim);
      sim
        ..usePowerUp()
        ..usePowerUp();
      expect(sim.step(), [_used]);
      expect(sim.step(), isEmpty);
    });

    test(
      'a second one used while the first is active starts the time again',
      () {
        final sim = runWith();
        eventsTo(sim, 99);
        useNow(sim);
        eventsTo(sim, 199);
        hold(sim);
        eventsTo(sim, 249);
        expect(sim.state.heldPowerUp, _feather);
        sim.usePowerUp();
        expect(sim.step(), [_ended, _used]);
        expect(sim.state.activePowerUpStepsLeft, 300);
        expect(sim.state.fallSpeed, 2);
        expect(eventsTo(sim, 1000), [(550, _ended)]);
      },
    );

    test('one hit by a ball while the first is active is held', () {
      final sim = runWith(powerUps: [_at(6)])..step();
      useNow(sim);
      final started = sim.state.step;
      throwNow(sim, straightDown);
      PowerUpCollected? hit;
      for (var n = 0; n < 60 && hit == null; n++) {
        hit = sim.step().whereType<PowerUpCollected>().firstOrNull;
      }
      expect(hit, isNotNull);
      final state = sim.state;
      expect((state.heldPowerUp, state.activePowerUp), (_feather, _feather));
      expect(state.activePowerUpStepsLeft, 300 - (state.step - started));
      expect(state.fallSpeed, 2);
      expect(eventsTo(sim, 1000), [(started + 300, _ended)]);
      expect(state.heldPowerUp, _feather);
    });

    test('one used in the step in which the first ends follows at once', () {
      final sim = runWith();
      eventsTo(sim, 99);
      useNow(sim);
      eventsTo(sim, 399);
      expect(useNow(sim), [_ended, _used]);
      expect(fallen(sim), closeTo(2 / 60, 1e-12));
      expect(eventsTo(sim, 1000), [(700, _ended)]);
    });

    test('a crash and a missed gem do not end it', () {
      final sim = runWith(
        panes: const [PanePlacement(type: PaneType.flat, depth: 6)],
        gems: const [GemPlacement(kind: GemKind.amber, x: 2, depth: 5, z: 0)],
      )..step();
      useNow(sim);
      final events = eventsTo(sim, 400);
      expect(events.map((e) => e.$2).whereType<GemMissed>(), hasLength(1));
      expect(events.map((e) => e.$2).whereType<Crashed>(), hasLength(1));
      expect(events.last, (302, _ended));
    });
  });

  group('edge case: Feather active', () {
    test('the room ends by depth, so it lasts longer than 30 s', () {
      final sim = runWith();
      eventsTo(sim, 99);
      useNow(sim);
      final events = eventsTo(sim, 2000);
      expect(events, [
        (400, _ended),
        // 150 steps late.
        (1950, _roomEnded),
        (1950, const RoomEntered(world: 1, room: 2)),
      ]);
      expect(sim.state.roomStartDepth, 120);
      expect(sim.state.cameraDepth, 120 + 50 * 120 / 1800);
    });

    test('the room ends at its depth for any speed factor', () {
      for (final factor in [0.1, 0.3, 0.7, 1.0]) {
        final sim = runWith(rules: feather(speedFactor: factor))..step();
        useNow(sim);
        while (sim.state.room == 1) {
          sim.step();
          expect(fallen(sim), greaterThan(0));
          expect(
            sim.state.cameraDepth,
            sim.state.room == 1 ? lessThan(120) : greaterThanOrEqualTo(120),
          );
        }
        expect(sim.state.step, closeTo(1800 + 300 * (1 - factor), 1));
        expect(sim.state.cameraDepth, closeTo(120, 4 / 60));
      }
    });

    test('timers keep their tempo: throws, crash grace and ball life', () {
      final sim = runWith(
        rules: floating,
        panes: [
          const PanePlacement(type: PaneType.flat, depth: 6),
          // 59 and 60 steps later at half speed.
          const PanePlacement(type: PaneType.flat, depth: 6 + 59 / 30),
          const PanePlacement(type: PaneType.flat, depth: 6 + 60 / 30),
        ],
      );
      eventsTo(sim, 49);
      useNow(sim);
      final crashes = [
        for (final (step, event) in eventsTo(sim, 300))
          if (event is Crashed) step,
      ];
      expect(crashes, hasLength(2));
      expect(crashes.last - crashes.first, 60);

      final other = runWith(rules: floating)..step();
      useNow(other);
      final thrown = <int>[];
      while (other.state.step < 122) {
        for (var tap = 0; tap < 8; tap++) {
          other.throwBall(straightDown);
        }
        for (final event in other.step()) {
          if (event is BallThrown) thrown.add(other.state.step);
        }
      }
      expect(thrown, [
        for (final step in [3, 63])
          for (var n = 0; n < 8; n++) step,
      ]);
      expect(liveBalls(other), hasLength(16));
      eventsTo(other, 182);
      expect(liveBalls(other), hasLength(16));
      other.step();
      expect(liveBalls(other), hasLength(8));
    });

    test('a new ball flies at 30 m/s from the camera, one in the air goes on '
        'as before', () {
      final sim = runWith(rules: floating)..step();
      throwNow(sim, straightDown);
      final old = sim.state.balls.first;
      useNow(sim);
      expect((old.depth - old.previousDepth) * 60, closeTo(34, 1e-9));
      throwNow(sim, straightDown);
      final ball = sim.state.balls[1];
      for (var n = 1; n <= 30; n++) {
        sim.step();
        expect(ball.depth - sim.state.cameraDepth, closeTo(n / 2, 1e-9));
        expect((old.depth - old.previousDepth) * 60, closeTo(34, 1e-9));
      }
    });

    test('pause: while nothing steps, the time left stands still', () async {
      final sim = runWith()..step();
      useNow(sim);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(sim.state.activePowerUpStepsLeft, 300);
    });
  });

  group('edge case: active at the end of a room', () {
    test('it carries into the next room, at half of the new speed', () {
      // The first room takes 300 steps, and 100 of them are slow.
      final sim = roomsOf([(1, 20, 4), (2, 120, 10)]);
      eventsTo(sim, 249);
      useNow(sim);
      final events = eventsTo(sim, 351);
      expect(sim.state.fallSpeed, 5);
      events.addAll(eventsTo(sim, 600));
      expect(events, [
        (351, _roomEnded),
        (351, const WorldEntered(world: 2)),
        (351, const RoomEntered(world: 2, room: 1)),
        (550, _ended),
      ]);
      // 249 whole steps and 102 halves are 300 steps, the length of the first
      // room. 198 slow ones and 51 whole ones follow.
      expect(sim.state.cameraDepth, closeTo(20 + (99 + 51) / 6, 1e-9));
    });

    test('a room that ends in the middle of a step loses no time', () {
      final sim = roomsOf([(1, 20, 4)], rules: feather(speedFactor: 0.3));
      eventsTo(sim, 251);
      useNow(sim);
      // 49 steps of the first room are left, which take 163.3 slow ones.
      while (sim.state.step < 551) {
        expect(fallen(sim), closeTo(0.3 / 15, 1e-9));
        sim.step();
      }
      expect(sim.state.room, 2);
      eventsTo(sim, 700);
      expect(sim.state.cameraDepth, closeTo((700 - 300 * 0.7) / 15, 1e-9));
    });

    test('a held one stays held', () {
      final sim = roomsOf([(1, 20, 4)]);
      hold(sim);
      eventsTo(sim, 1000);
      expect(sim.state.heldPowerUp, _feather);
    });

    test('its end is told before the room that starts in the same step', () {
      final sim = roomsOf([(1, 20, 4)]);
      eventsTo(sim, 149);
      // 149 whole and 300 half steps are 299, so the room ends one step later.
      useNow(sim);
      expect(eventsTo(sim, 460), [
        (450, _ended),
        (450, _roomEnded),
        (450, const RoomEntered(world: 1, room: 2)),
      ]);
    });
  });

  test('after the run its time stands still and the button does nothing', () {
    final sim = runWith(
      rules: balanceWith(top: {'startBalls': 8}),
      panes: const [PanePlacement(type: PaneType.flat, depth: 1)],
    )..step();
    useNow(sim);
    hold(sim);
    final events = eventsTo(sim, 100);
    // Its end is not told, because the run ended first.
    expect(events.last.$2, isA<RunEnded>());
    final left = sim.state.activePowerUpStepsLeft;
    for (var n = 0; n < 400; n++) {
      sim.usePowerUp();
      expect(sim.step(), isEmpty);
    }
    expect(sim.state.activePowerUpStepsLeft, left);
    expect(sim.state.heldPowerUp, _feather);
  });

  group('power-ups in rooms', () {
    test('keep their order and share no ID with panes and gems', () {
      final sim = WellGameSim(
        balance,
        seed: 1,
        glass: [cross()],
        rooms: (index) => RoomPlan(
          world: 1,
          depth: 20,
          speed: 4,
          panes: const [PanePlacement(type: PaneType.flat, depth: 9)],
          gems: const [GemPlacement(kind: GemKind.star, x: 1, depth: 5, z: 0)],
          powerUps: [_at(15, x: 2), _at(3, x: -2)],
        ),
      );
      final state = sim.state;
      expect(state.powerUps.take(4).map((p) => p.depth), [3, 15, 23, 35]);
      final ids = [
        for (final pane in state.panes) pane.id,
        for (final gem in state.gems) gem.id,
        for (final item in state.powerUps) item.id,
      ];
      expect(ids.toSet(), hasLength(ids.length));
    });

    void refused(String name, PowerUpPlacement item, List<String> words) {
      test('refused: $name', () {
        // The bad one is second, so its number is 1.
        expect(
          () => runWith(powerUps: [_at(1), item]),
          throwsA(
            isA<ArgumentError>().having(
              (error) => error.message,
              'message',
              allOf([
                contains('power-up 1'),
                for (final word in words) contains(word),
              ]),
            ),
          ),
        );
      });
    }

    for (final depth in [0.0, 120.0, -1.0, double.nan]) {
      refused('depth $depth', _at(depth), ['depth', '$depth']);
    }
    refused('x not a number', _at(5, x: double.nan), ['x', 'NaN']);
    refused('z not a number', _at(5, z: double.nan), ['z', 'NaN']);
    refused('partly outside', _at(5, x: 2.56), ['x', '2.56', 'shaft']);
    // They come with T031.
    for (final kind in [PowerUpKind.burst, PowerUpKind.rain]) {
      refused(
        '${kind.name}, which has no rules yet',
        PowerUpPlacement(kind: kind, x: 0, depth: 5, z: 0),
        [kind.name, 'no rules'],
      );
    }

    test('one that only touches the wall is inside', () {
      runWith(powerUps: [_at(5, x: 2.55)]);
    });
  });

  test('same seed and same inputs give the same run, with Feathers', () {
    List<Object> play(int seed) {
      final random = SeededRandom(seed);
      final sim = WellGameSim(
        balance,
        seed: seed,
        glass: [cross()],
        rooms: (index) => RoomPlan(
          world: 1 + index % 3,
          depth: 20,
          speed: 4.0 + index % 5,
          panes: const [PanePlacement(type: PaneType.flat, depth: 16)],
          gems: const [
            GemPlacement(kind: GemKind.star, x: 0.3, depth: 5, z: 0),
          ],
          powerUps: [_at(10, x: -0.2)],
        ),
      );
      final seen = <Object>[];
      while (sim.state.phase == RunPhase.playing && sim.state.step < 6000) {
        if (random.nextInt(20) == 0) {
          sim.throwBall(Aim(x: random.nextDouble() - 0.5, depth: 3, z: 0));
        }
        if (random.nextInt(150) == 0) sim.usePowerUp();
        seen
          ..addAll(sim.step())
          ..add(sim.state.cameraDepth);
        final state = sim.state;
        final active = state.activePowerUp != null;
        expect(state.activePowerUpStepsLeft > 0, active);
        expect(state.cameraDepth, greaterThanOrEqualTo(state.roomStartDepth));
        expect(state.cameraDepth, lessThan(state.roomEndDepth));
      }
      return seen;
    }

    for (var seed = 0; seed < 5; seed++) {
      final seen = play(seed);
      expect(seen, containsAll([_used, _ended]));
      expect(play(seed), seen);
    }
    expect(play(1), isNot(play(2)));
  });
}

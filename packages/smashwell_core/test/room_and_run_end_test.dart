import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/glass.dart';
import 'support/well.dart';

typedef _Log = List<(int, GameEvent)>;

/// Every room here is 20 m deep at 4 m/s, unless a test says otherwise. So it
/// takes 300 steps, and the second room starts in step 300.
RoomPlan _room({
  int world = 1,
  double depth = 20,
  double speed = 4,
  List<double> panes = const [],
  List<double> gems = const [],
}) => RoomPlan(
  world: world,
  depth: depth,
  speed: speed,
  panes: [
    for (final depth in panes) PanePlacement(type: PaneType.flat, depth: depth),
  ],
  gems: [
    for (final depth in gems)
      GemPlacement(kind: GemKind.amber, x: 0, depth: depth, z: 0),
  ],
);

/// These rooms, and then empty ones like the last.
WellGameSim _runOf(
  List<RoomPlan> rooms, {
  int startBalls = 30,
  Balance? rules,
}) {
  final last = rooms.last;
  return WellGameSim(
    rules ?? balanceWith(top: {'startBalls': startBalls}),
    seed: 1,
    glass: [cross()],
    rooms: (index) => index < rooms.length
        ? rooms[index]
        : _room(world: last.world, depth: last.depth, speed: last.speed),
  );
}

/// The events up to and with this step, each with its step.
_Log _playTo(GameSim sim, int step) {
  final log = <(int, GameEvent)>[];
  while (sim.state.step < step && sim.state.phase == RunPhase.playing) {
    log.addAll(sim.step().map((event) => (sim.state.step, event)));
  }
  return log;
}

RoomEnded _end(int room, int start, int end, {int world = 1}) =>
    RoomEnded(world: world, room: room, ballsAtStart: start, ballsAtEnd: end);

List<RoomEnded> _endsIn(_Log log) => [
  for (final (_, event) in log)
    if (event is RoomEnded) event,
];

void main() {
  group('the end of a room', () {
    test('is told in the step in which the next one starts, before it', () {
      final sim = _runOf([_room(), _room(), _room(world: 2), _room(world: 0)]);
      expect(_playTo(sim, 1500), [
        (1, const WorldEntered(world: 1)),
        (1, const RoomEntered(world: 1, room: 1)),
        (300, _end(1, 30, 30)),
        (300, const RoomEntered(world: 1, room: 2)),
        (600, _end(2, 30, 30)),
        (600, const WorldEntered(world: 2)),
        (600, const RoomEntered(world: 2, room: 1)),
        (900, _end(1, 30, 30, world: 2)),
        (900, const WorldEntered(world: 0)),
        (900, const RoomEntered(world: 0, room: 1)),
        (1200, _end(1, 30, 30, world: 0)),
        (1200, const RoomEntered(world: 0, room: 2)),
        (1500, _end(2, 30, 30, world: 0)),
        (1500, const RoomEntered(world: 0, room: 3)),
      ]);
    });

    test('has the balls at its start and end, from the first room on', () {
      final sim = _runOf([
        _room(panes: [6]),
        _room(gems: [10]),
        _room(),
      ]);
      final log = _playTo(sim, 320);
      throwNow(sim, straightDown);
      log.addAll(_playTo(sim, 900));
      expect(_endsIn(log), [_end(1, 30, 22), _end(2, 22, 24), _end(3, 24, 24)]);
    });

    test('a room that repeats counts on, as in the gate 2 build', () {
      final sim = _runOf([_room()]);
      expect(_endsIn(_playTo(sim, 1200)).map((end) => (end.world, end.room)), [
        (1, 1),
        (1, 2),
        (1, 3),
        (1, 4),
      ]);
    });
  });

  group('the step that reaches the next room belongs to that room', () {
    test('a throw', () {
      final sim = _runOf([_room()]);
      _playTo(sim, 299);
      expect(throwNow(sim, straightDown), [
        _end(1, 30, 30),
        const RoomEntered(world: 1, room: 2),
        const BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 29),
      ]);
      expect(_endsIn(_playTo(sim, 600)), [_end(2, 30, 29)]);
    });

    test('a crash, also into the last pane of the room before', () {
      // At 19.93 m after step 299, and at 20 m after step 300.
      final sim = _runOf([
        _room(panes: [19.99]),
      ]);
      _playTo(sim, 299);
      final events = sim.step();
      expect(events.take(2), [
        _end(1, 30, 30),
        const RoomEntered(world: 1, room: 2),
      ]);
      expect((events[2] as Crashed).ballsLeft, 22);
      expect(_endsIn(_playTo(sim, 600)), [_end(2, 30, 22)]);
    });

    test('a gem', () {
      final sim = _runOf([
        _room(),
        _room(gems: [5.3]),
      ]);
      _playTo(sim, 289);
      throwNow(sim, straightDown);
      _playTo(sim, 299);
      final events = sim.step();
      expect(events.first, _end(1, 30, 29));
      expect((events.last as GemBroken).ballsLeft, 32);
      expect(_endsIn(_playTo(sim, 600)), [_end(2, 29, 32)]);
    });

    test('but a power-up used in it was used just before', () {
      final sim = _runOf([_room(), _room(world: 2)]);
      _playTo(sim, 299);
      inside(sim).heldPowerUp = PowerUpKind.feather;
      // Half a step does not reach the next room, so this comes a step later.
      expect((sim..usePowerUp()).step(), [
        const PowerUpUsed(kind: PowerUpKind.feather),
      ]);
      expect(sim.step().first, _end(1, 30, 30));

      final other = _runOf([_room(), _room(world: 2)]);
      _playTo(other, 298);
      inside(other).heldPowerUp = PowerUpKind.feather;
      (other..usePowerUp()).step();
      _playTo(other, 301);
      inside(other).heldPowerUp = PowerUpKind.feather;
      expect((other..usePowerUp()).step(), [
        const PowerUpEnded(kind: PowerUpKind.feather),
        const PowerUpUsed(kind: PowerUpKind.feather),
        _end(1, 30, 30),
        const WorldEntered(world: 2),
        const RoomEntered(world: 2, room: 1),
      ]);
    });
  });

  test('a ball in the air at the end of a room pays into the next one', () {
    final sim = _runOf([
      _room(),
      _room(gems: [10]),
    ], startBalls: 1);
    final log = _playTo(sim, 289);
    throwNow(sim, straightDown);
    log.addAll(_playTo(sim, 600));
    expect(_endsIn(log), [_end(1, 1, 0), _end(2, 0, 3)]);
  });

  group('Feather', () {
    test('ends the room later, once and with the same balls', () {
      final sim = _runOf([_room()]);
      _playTo(sim, 249);
      inside(sim).heldPowerUp = PowerUpKind.feather;
      (sim..usePowerUp()).step();
      // 249 whole and 102 half steps.
      expect(_playTo(sim, 351), [
        (351, _end(1, 30, 30)),
        (351, const RoomEntered(world: 1, room: 2)),
      ]);
    });

    test('no step skips a room, even among the shortest', () {
      final json = balanceJson()['powerUps'] as Map<String, dynamic>;
      for (final factor in [0.3, 0.7, 1.0]) {
        final sim = _runOf(
          [_room(depth: 12, speed: 12)],
          rules: balanceWith(
            top: {
              'powerUps': {
                ...json,
                'feather': {'seconds': 5, 'speedFactor': factor},
              },
            },
          ),
        );
        inside(sim).heldPowerUp = PowerUpKind.feather;
        sim.usePowerUp();
        var ended = 0;
        while (sim.state.step < 1200) {
          final ends = sim.step().whereType<RoomEnded>().toList();
          expect(ends.length, lessThan(2));
          if (ends.isNotEmpty) expect(ends.single, _end(++ended, 30, 30));
          expect(sim.state.room, ended + 1);
        }
        expect(ended, greaterThan(14));
      }
    });
  });

  group('the room in which a run ends', () {
    test('has no end, because it was not passed', () {
      final sim = _runOf([
        _room(),
        _room(panes: [6]),
      ], startBalls: 8);
      final log = _playTo(sim, 1000);
      expect(_endsIn(log), [_end(1, 8, 8)]);
      final end = log.last.$2 as RunEnded;
      expect((end.world, end.room), (1, 2));
    });

    test('in the first room no room end is told', () {
      final sim = _runOf([
        _room(panes: [6]),
      ], startBalls: 8);
      final log = _playTo(sim, 1000);
      expect(_endsIn(log), isEmpty);
      expect((log.last.$2 as RunEnded).room, 1);
    });

    test('is the next one, if the last balls go exactly where it starts', () {
      final crashed = _runOf([
        _room(panes: [19.99]),
      ], startBalls: 8);
      _playTo(crashed, 299);
      final events = crashed.step();
      expect(events, hasLength(5));
      expect(events.first, _end(1, 8, 8));
      expect(events[2], isA<Crashed>());
      expect(
        events.last,
        const RunEnded(depth: 20, world: 1, room: 2, steps: 300),
      );

      // Thrown in step 120, and lives 3 s.
      final thrown = _runOf([_room()], startBalls: 1);
      _playTo(thrown, 119);
      throwNow(thrown, straightDown);
      expect(_playTo(thrown, 1000), [
        (300, _end(1, 1, 0)),
        (300, const RoomEntered(world: 1, room: 2)),
        (300, const RunEnded(depth: 20, world: 1, room: 2, steps: 300)),
      ]);
    });
  });

  test('in long runs every change of the count is in exactly one room', () {
    for (var seed = 0; seed < 20; seed++) {
      final random = SeededRandom(seed);
      final sim = _runOf([
        for (var i = 0; i < 40; i++)
          _room(
            world: 1 + i ~/ 6,
            panes: [for (var d = 3.0; d < 20; d += 5) d, 19.99],
            gems: [0.01, 2, 7, 12, 17, 19.98],
          ),
      ], startBalls: 60);
      var (balls, atStart) = (60, 60);
      var (world, room) = (0, 0);
      var rooms = 0;
      while (sim.state.phase == RunPhase.playing && sim.state.room < 40) {
        if (random.nextInt(25) == 0) {
          sim.throwBall(
            Aim(x: (random.nextDouble() - 0.5) / 4, depth: 1, z: 0),
          );
        }
        for (final event in sim.step()) {
          switch (event) {
            case BallThrown(:final ballsLeft) ||
                GemBroken(:final ballsLeft) ||
                Crashed(:final ballsLeft):
              balls = ballsLeft;
            case RoomEnded():
              expect(event, _end(room, atStart, balls, world: world));
              atStart = balls;
              rooms++;
            case RoomEntered():
              (world, room) = (event.world, event.room);
            case RunEnded():
              expect((event.world, event.room), (world, room));
            default:
          }
        }
        expect(sim.state.ballCount, balls);
      }
      expect(rooms, greaterThan(0));
    }
  });

  group('why a run ended', () {
    /// Plays on until the run is over.
    RunEndReason? reasonOf(WellGameSim sim) {
      while (sim.state.phase == RunPhase.playing) {
        if (sim.state.step > 5000) fail('the run goes on');
        expect(sim.state.endReason, isNull);
        sim.step();
      }
      final reason = sim.state.endReason;
      sim.step();
      expect(sim.state.endReason, reason);
      return reason;
    }

    test('a crash that takes the last balls', () {
      for (final balls in [1, 8]) {
        final sim = _runOf([
          _room(panes: [6]),
        ], startBalls: balls);
        expect(reasonOf(sim), RunEndReason.crash);
      }
    });

    test('the last ball, thrown and with nothing brought back', () {
      final sim = _runOf([_room()], startBalls: 1);
      throwNow(sim, straightDown);
      expect(reasonOf(sim), RunEndReason.outOfBalls);
    });

    test('a crash that takes the last balls while one still flies', () {
      final sim = _runOf([
        _room(panes: [6]),
      ], startBalls: 5);
      _playTo(sim, 60);
      throwNow(sim, straightDown);
      // Already below the pane.
      inside(sim).balls.first.depth = 8;
      _playTo(sim, 90);
      expect(sim.state.ballCount, 0);
      expect(sim.state.phase, RunPhase.playing);
      expect(reasonOf(sim), RunEndReason.crash);
    });

    test('a crash with no balls left to lose is not the reason', () {
      final sim = _runOf([
        _room(panes: [6]),
      ], startBalls: 1);
      _playTo(sim, 60);
      throwNow(sim, straightDown);
      inside(sim).balls.first.depth = 8;
      final crash = _playTo(sim, 90).first.$2 as Crashed;
      expect(crash.ballsLost, 0);
      expect(reasonOf(sim), RunEndReason.outOfBalls);
    });

    test('a throw and a crash in one step: the crash took the last ones', () {
      final sim = _runOf([
        _room(panes: [6]),
      ], startBalls: 8);
      _playTo(sim, 89);
      throwNow(sim, straightDown);
      expect(sim.state.ballCount, 0);
      expect(reasonOf(sim), RunEndReason.crash);
    });

    test('a gem saves the run, so what comes after it counts', () {
      // A crash to 0, a gem for 3, and three throws at nothing.
      final sim = _runOf([
        _room(panes: [6], gems: [15]),
      ], startBalls: 5);
      _playTo(sim, 80);
      throwNow(sim, straightDown);
      inside(sim).balls.first.depth = 8;
      _playTo(sim, 90);
      expect(sim.state.ballCount, 0);
      while (sim.state.ballCount == 0 && sim.state.phase == RunPhase.playing) {
        sim.step();
      }
      for (var n = 0; n < 3; n++) {
        throwNow(sim, straightDown);
      }
      expect(sim.state.ballCount, 0);
      expect(reasonOf(sim), RunEndReason.outOfBalls);

      // The last ball, a gem for 3, and a crash.
      final other = _runOf([
        _room(gems: [10], panes: [19]),
      ], startBalls: 1);
      throwNow(other, straightDown);
      _playTo(other, 30);
      expect(other.state.ballCount, 3);
      // Or it would break the pane as well.
      inside(other).balls.first.active = false;
      expect(reasonOf(other), RunEndReason.crash);
    });

    test('a last ball that flies into the next room', () {
      final sim = _runOf([_room()], startBalls: 1);
      _playTo(sim, 289);
      throwNow(sim, straightDown);
      expect(reasonOf(sim), RunEndReason.outOfBalls);
      expect(sim.state.room, 2);
    });
  });

  test('the scripted run ends in its only room, by a crash', () {
    final sim = ScriptedGameSim(Balance.parse(balanceText()));
    final log = _playTo(sim, 1799);
    expect(sim.state.endReason, isNull);
    log.addAll(_playTo(sim, 1800));
    expect(sim.state.endReason, RunEndReason.crash);
    expect(_endsIn(log), isEmpty);
    expect(log.last.$2, isA<RunEnded>());
  });
}

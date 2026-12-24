import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/obstacles.dart';
import 'support/segments.dart';
import 'support/well.dart';

void main() {
  test('after the run has ended, moving obstacles stand still between the '
      'last two steps', () {
    final sim = courseOf(
      Balance.parse(balanceText()),
      panes: const [PanePlacement.rotating(depth: 60, gapX: 0.9, gapZ: 0)],
      doors: const [
        DoorPlacement(depth: 100, buttonX: 0, buttonDepth: 10, buttonZ: 0),
      ],
      rods: const [RodsPlacement(depth: 80, turn: 0)],
    );
    ballAt(sim, 0, 9.1, 0);
    ballAt(sim, 1.75, 79.6, 0);
    run(sim, 20);
    for (final ball in inside(sim).balls) {
      ball.active = false;
    }
    inside(sim).ballCount = 0;
    expect(run(sim, 1).single, isA<RunEnded>());

    final state = sim.state;
    final pane = state.panes.single;
    final door = state.doors.single;
    final rods = state.rods.single;
    final last = (pane.angle, door.slide, rods.swing);
    // All three were on the move.
    expect(pane.previousAngle, isNot(pane.angle));
    expect(door.previousSlide, isNot(door.slide));
    expect(rods.previousSwing, isNot(rods.swing));
    for (var i = 0; i < 2; i++) {
      expect(sim.step(), isEmpty);
      expect((pane.angle, door.slide, rods.swing), last);
      expect((
        pane.previousAngle,
        door.previousSlide,
        rods.previousSwing,
      ), last);
    }
  });

  test('after the run has ended, iris panes and circling gems stand still '
      'between the last two steps', () {
    final sim = courseOf(
      Balance.parse(balanceText()),
      panes: const [
        PanePlacement(type: PaneType.iris, depth: 60),
        PanePlacement(type: PaneType.iris, depth: 70),
      ],
      gems: const [
        GemPlacement.circling(kind: GemKind.jade, x: 1, depth: 80, z: 0),
      ],
    );
    run(sim, 70);
    inside(sim).ballCount = 0;
    expect(run(sim, 1).single, isA<RunEnded>());

    final state = sim.state;
    final gem = state.gems.single;
    final last = (state.panes.last.opening, gem.x, gem.z);
    // Both were on the move.
    expect(state.panes.last.previousOpening, isNot(last.$1));
    expect((gem.previousX, gem.previousZ), isNot((gem.x, gem.z)));
    for (var i = 0; i < 2; i++) {
      expect(sim.step(), isEmpty);
      for (final pane in state.panes) {
        expect((pane.opening, pane.previousOpening), (last.$1, last.$1));
      }
      expect((gem.x, gem.z), (last.$2, last.$3));
      expect((gem.previousX, gem.previousZ), (last.$2, last.$3));
    }
  });

  // Enough balls to get to the end, whatever is hit.
  final balance = Balance.fromJson(balanceJson()..['startBalls'] = 100000);

  test('built rooms of worlds 7 to 24 and Endless are played to the end, with '
      'and without throws', () {
    final builder = RoomBuilder(balance, segments: testSegments(balance));
    final rooms = [
      for (var world = 7; world <= balance.worldCount; world++)
        for (var room = 1; room <= roomsPerWorld; room++)
          builder.build(seed: 8, world: world, room: room).room,
      for (var room = 1; room <= 4; room++)
        builder.build(seed: 8, world: 0, room: room).room,
    ];
    final types = {
      for (final room in rooms)
        for (final (_, item) in room.items)
          if (item is ObstacleItem) item.type,
    };
    expect(types, ObstacleType.values.toSet());
    final plans = [for (final room in rooms) room.toPlan()];
    for (final isThrowing in [false, true]) {
      final sim = WellGameSim(
        balance,
        seed: 8,
        glass: allGlass,
        rooms: (index) => index < plans.length ? plans[index] : plans.last,
      );
      final random = SeededRandom(3);
      double place() => random.nextDouble() * 0.5 - 0.25;
      final events = <GameEvent>[];
      while (events.whereType<RoomEnded>().length < rooms.length) {
        // One room at a time, so that the count above stays cheap.
        for (var i = 0; i < 1800; i++) {
          if (isThrowing && sim.state.step % 15 == 0) {
            sim.throwBall(Aim(x: place(), depth: 1, z: place()));
          }
          events.addAll(sim.step());
        }
        // Every room takes exactly 30 s, so nothing holds the camera up.
        if (sim.state.step > rooms.length * 1800) break;
      }
      expect(sim.state.step, rooms.length * 1800);
      final cause = isThrowing ? BreakCause.ball : BreakCause.crash;
      expect({
        for (final event in events.whereType<PaneBroken>())
          if (event.cause == cause) event.obstacle,
      }, types.difference({ObstacleType.windZone}));
    }
  });

  for (final isThrowing in [false, true]) {
    test('built rooms of worlds 3 to 6 are played to the end '
        '${isThrowing ? 'with' : 'without'} throws', () {
      final builder = RoomBuilder(balance, segments: testSegments(balance));
      final rooms = [
        for (var world = 3; world <= 6; world++)
          for (var room = 1; room <= roomsPerWorld; room++)
            builder.build(seed: 8, world: world, room: room).room,
      ];
      final types = {
        for (final room in rooms)
          for (final (_, item) in room.items)
            if (item is ObstacleItem) item.type,
      };
      expect(types, {
        ObstacleType.flatPane,
        ObstacleType.gapPane,
        ObstacleType.rotatingPane,
        ObstacleType.door,
        ObstacleType.thickPane,
        ObstacleType.rods,
      });

      final plans = [for (final room in rooms) room.toPlan()];
      final sim = WellGameSim(
        balance,
        seed: 8,
        glass: allGlass,
        rooms: (index) => index < plans.length
            ? plans[index]
            : const RoomPlan(world: 7, depth: 222, speed: 7.4),
      );
      final random = SeededRandom(3);
      double place() => random.nextDouble() * 0.5 - 0.25;
      final events = <GameEvent>[];
      while (sim.state.world < 7) {
        if (isThrowing && sim.state.step % 15 == 0) {
          sim.throwBall(Aim(x: place(), depth: 1, z: place()));
        }
        events.addAll(sim.step());
        // Every room takes exactly 30 s, so nothing holds the camera up.
        if (sim.state.step > rooms.length * 1800) break;
      }
      expect(sim.state.world, 7);
      expect(sim.state.step, rooms.length * 1800);
      expect(events.whereType<RoomEnded>(), hasLength(rooms.length));
      final crashed = events
          .whereType<Crashed>()
          .map((crash) => crash.obstacle)
          .toSet();
      if (isThrowing) {
        final broken = {
          for (final event in events.whereType<PaneBroken>())
            if (event.cause == BreakCause.ball) event.obstacle,
        };
        expect(broken, types);
      } else {
        expect(crashed, types);
      }
    });
  }
}

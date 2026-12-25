import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/obstacles.dart';
import 'support/well.dart';

void main() {
  final balance = Balance.parse(balanceText());
  final floating = balanceWith(physics: {'ballGravity': 0});
  final push = balance.windPush;

  test('wind speeds a ball up sideways, in its direction, as gravity does '
      'downwards', () {
    for (final turn in [0.0, 1.0, 2.5, 5.0]) {
      final sim = courseOf(
        balance,
        winds: [WindPlacement(depth: 80, height: 12, turn: turn)],
      );
      final ball = ballAt(sim, 0, 80, 0);
      for (var step = 1; step <= 15; step++) {
        expect(run(sim, 1), isEmpty);
        final time = step / 60;
        final side = push * time * time / 2;
        expect(ball.x, closeTo(side * math.cos(turn), 1e-9));
        expect(ball.z, closeTo(side * math.sin(turn), 1e-9));
        expect(ball.depth, closeTo(80 + 30 * time + 2 * time * time, 1e-9));
        expect(ball.velocityX, closeTo(push * time * math.cos(turn), 1e-9));
      }
    }
  });

  test('wind blows on a ball in each step that begins with the middle of the '
      'ball in the zone, and not above or below it', () {
    final sim = courseOf(
      floating,
      winds: const [WindPlacement(depth: 80, height: 5, turn: 0)],
    );
    // Half a metre a step: 79.8, 80.3 ... 84.8, 85.3.
    final ball = ballAt(sim, 0, 79.3, 0);
    run(sim, 2);
    expect((ball.x, ball.velocityX), (0, 0));
    run(sim, 10);
    expect(ball.depth, closeTo(85.3, 1e-9));
    expect(ball.velocityX, closeTo(push * 10 / 60, 1e-9));
    // It keeps the sideways speed.
    final x = ball.x;
    run(sim, 10);
    expect(ball.velocityX, closeTo(push * 10 / 60, 1e-9));
    expect(ball.x, closeTo(x + push / 36, 1e-9));
  });

  test('a ball thrown above the zone is pushed once it gets there, and one '
      'thrown inside it at once', () {
    final sim = courseOf(
      balance,
      winds: const [WindPlacement(depth: 10, height: 8, turn: math.pi / 2)],
    );
    throwNow(sim, straightDown);
    final above = liveBalls(sim).single;
    while (above.depth < 10) {
      expect(above.z, 0);
      run(sim, 1);
    }
    run(sim, 2);
    expect(above.z, greaterThan(0));
    expect(above.x, closeTo(0, 1e-9));

    run(sim, 170);
    expect(sim.state.cameraDepth, inExclusiveRange(10, 18));
    throwNow(sim, straightDown);
    final inside = liveBalls(sim).single;
    run(sim, 1);
    expect(inside.z, greaterThan(0));
  });

  test('each zone blows in its own direction, and between them there is no '
      'wind', () {
    final sim = courseOf(
      floating,
      winds: const [
        WindPlacement(depth: 80, height: 5, turn: 0),
        WindPlacement(depth: 90, height: 5, turn: math.pi / 2),
        WindPlacement(depth: 95, height: 5, turn: math.pi),
      ],
    );
    (double, double) pushedAt(double depth) {
      final ball = ballAt(sim, 0, depth, 0);
      run(sim, 1);
      ball.active = false;
      return (ball.velocityX * 60 / push, ball.velocityZ * 60 / push);
    }

    void blows(double depth, double x, double z) {
      final (pushedX, pushedZ) = pushedAt(depth);
      expect(pushedX, closeTo(x, 1e-9), reason: '$depth');
      expect(pushedZ, closeTo(z, 1e-9), reason: '$depth');
    }

    blows(82, 1, 0);
    blows(87, 0, 0);
    blows(90, 0, 1);
    blows(94.9, 0, 1);
    blows(95, -1, 0);
    blows(100, 0, 0);
  });

  test('wind still blows on a ball just above the camera, after the camera '
      'has left the zone', () {
    final sim = courseOf(
      floating,
      winds: const [WindPlacement(depth: 5, height: 3, turn: 0)],
    );
    // The camera falls 1/15 m a step, so now it is at 8.07 m.
    run(sim, 120);
    final ball = ballAt(sim, 0, 7.99, 0, down: 0.5);
    expect(sim.state.cameraDepth, greaterThan(8));
    run(sim, 1);
    expect(ball.active, isTrue);
    expect(ball.velocityX, closeTo(push / 60, 1e-9));
  });

  test('wind moves nothing but balls', () {
    WellGameSim make({required bool isWindy}) => courseOf(
      balance,
      panes: const [
        PanePlacement(type: PaneType.flat, depth: 14),
        PanePlacement(type: PaneType.iris, depth: 12),
      ],
      gems: const [
        GemPlacement.circling(kind: GemKind.jade, x: 1, depth: 9, z: 0),
      ],
      rods: const [RodsPlacement(depth: 13, turn: 0)],
      doors: const [
        DoorPlacement(depth: 15, buttonX: 0, buttonDepth: 8, buttonZ: 0),
      ],
      winds: [if (isWindy) const WindPlacement(depth: 6, height: 10, turn: 1)],
    );
    final windy = make(isWindy: true);
    final still = make(isWindy: false);
    for (var i = 0; i < 300; i++) {
      expect(windy.step(), still.step());
      expect(windy.state.cameraDepth, still.state.cameraDepth);
      expect(
        [for (final gem in windy.state.gems) (gem.x, gem.z)],
        [for (final gem in still.state.gems) (gem.x, gem.z)],
      );
    }
    expect(windy.state.ballCount, still.state.ballCount);
  });

  test('a ball that the wind pushes to the wall stays in the shaft, loses its '
      'speed there and is gone after its 3 s', () {
    final sim = courseOf(
      balance,
      winds: const [WindPlacement(depth: 60, height: 50, turn: 0.5)],
    );
    final ball = ballAt(sim, 2, 60, 1, down: 10)
      ..lastStep = sim.state.step + 180;
    for (var i = 0; i < 180; i++) {
      expect(ball.active, isTrue);
      expect(run(sim, 1), isEmpty);
      final fromAxis = math.sqrt(ball.x * ball.x + ball.z * ball.z);
      expect(fromAxis, lessThan(2.85 + 1e-9));
    }
    expect(ball.active, isFalse);
    expect(ball.depth, inExclusiveRange(61, 75));
  });

  test('a wind zone is listed until no ball can be in it: 0.15 m after the '
      'camera has passed all of it', () {
    final sim = courseOf(
      balance,
      winds: const [
        WindPlacement(depth: 20, height: 4, turn: 1),
        WindPlacement(depth: 5, height: 3, turn: 0),
      ],
      panes: const [PanePlacement(type: PaneType.flat, depth: 90)],
      rods: const [RodsPlacement(depth: 80, turn: 0)],
    );
    final winds = sim.state.winds;
    expect(
      [for (final wind in winds) (wind.depth, wind.bottomDepth)],
      [(5, 8), (20, 24)],
    );
    expect(winds.first.turn, 0);
    // Last, so that they change no ID in a room without them.
    expect(sim.state.panes.single.id, 1);
    expect(sim.state.rods.single.id, 2);
    expect([for (final wind in winds) wind.id], [3, 4]);
    expect(winds.clear, throwsUnsupportedError);
    // Then the camera is at 8.13 m, and a step later at 8.2 m.
    run(sim, 122);
    expect(winds, hasLength(2));
    run(sim, 2);
    expect(winds.single.depth, 20);
  });

  test('the player can aim against the wind: at the speed of every world from '
      '10 on and Endless, some throw hits the middle of the shaft and places '
      'near the wall, in the zone and below it', () {
    final speeds = [
      for (var world = 10; world <= balance.worldCount; world++)
        balance.worldSpeed(world),
      balance.endlessMaxSpeed,
    ];
    // The longest zone that a segment can hold.
    final height = balance.levels.mostSegmentDepth;
    for (final speed in speeds) {
      for (final (below, target) in [(8.0, 48.0), (12.0, 58.0), (20.0, 60.0)]) {
        for (final (x, z) in const [(0.0, 0.0), (2.2, 0.0), (-2.2, 0.0)]) {
          // Metres from the target when the ball passes it.
          (double, double)? miss(double aimX, double aimZ) {
            final sim = WellGameSim(
              balance,
              seed: 1,
              glass: allGlass,
              rooms: (_) => RoomPlan(
                world: 10,
                depth: 300,
                speed: speed,
                winds: [WindPlacement(depth: 40, height: height, turn: 0)],
              ),
            );
            while (sim.state.cameraDepth < target - below) {
              sim.step();
            }
            throwNow(sim, Aim(x: aimX, depth: 1, z: aimZ));
            final ball = liveBalls(sim).single;
            while (ball.active && ball.depth < target) {
              sim.step();
            }
            if (!ball.active) return null;
            final part =
                (target - ball.previousDepth) /
                (ball.depth - ball.previousDepth);
            return (
              ball.previousX + (ball.x - ball.previousX) * part - x,
              ball.previousZ + (ball.z - ball.previousZ) * part - z,
            );
          }

          // Corrects the aim by the miss, as a player would.
          var aimX = x / below;
          var aimZ = z / below;
          var error = double.infinity;
          for (var i = 0; i < 12; i++) {
            final off = miss(aimX, aimZ);
            if (off == null) break;
            error = math.sqrt(off.$1 * off.$1 + off.$2 * off.$2);
            aimX -= off.$1 / below;
            aimZ -= off.$2 / below;
          }
          // A gem or button is hit up to 0.6 m from its middle.
          expect(error, lessThan(0.3), reason: '$speed m/s, $below m, $x $z');
        }
      }
    }
  });

  test('without aiming against it, a ball misses what is 14 m further down in '
      'the wind', () {
    final sim = courseOf(
      balance,
      winds: const [WindPlacement(depth: 1, height: 16, turn: 0)],
      gems: const [GemPlacement(kind: GemKind.amber, x: 0, depth: 16, z: 0)],
    );
    run(sim, 30);
    throwNow(sim, straightDown);
    expect(run(sim, 60), isEmpty);
  });

  test('a wind zone that leaves its room, has no height or overlaps another '
      'is refused', () {
    void make(List<WindPlacement> winds) => courseOf(balance, winds: winds);
    WindPlacement at(double depth, double height) =>
        WindPlacement(depth: depth, height: height, turn: 0);
    make([at(10, 5), at(15, 5), at(110, 10)]);
    for (final winds in [
      [at(110, 10.1)],
      [at(10, 0)],
      [at(10, double.nan)],
      [at(10, 5), at(14.9, 5)],
      [at(14.9, 5), at(10, 5)],
      [at(10, 9), at(12, 2)],
      [const WindPlacement(depth: 9, height: 1, turn: double.infinity)],
    ]) {
      expect(() => make(winds), throwsArgumentError);
    }
  });
}

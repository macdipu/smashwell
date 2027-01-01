// The forecast for the arcs of balls has its own copy of some rules. So it is
// compared with what the rules then do, in rooms of all worlds.
//
// Only one ball is in the air at a time, and what the camera breaks ends a
// comparison. So nothing changes on its way.
//
// --dart-define=RUN_SEEDS=480 plays more runs, and FIRST_SEED other ones.
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/well/ball_forecast.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../app/runs/game_levels.dart';

const _seeds = int.fromEnvironment('RUN_SEEDS', defaultValue: 96);
const _first = int.fromEnvironment('FIRST_SEED', defaultValue: 1);

/// How many of a hundred things that are forecast may not be hit then, by
/// kind, and one more. All others must always be. The forecast makes a ball
/// 1 cm larger, so this happens where it nearly touches an edge.
const _mostNotThere = {
  'flat, broken': 4.0,
  'gap, broken': 4.0,
  'rotating': 3.0,
  'rotating, broken': 4.0,
  'thick, broken': 4.0,
  'frosted, broken': 4.0,
  'iris': 1.5,
  'gap': 1.0,
  'gem': 0.5,
  'circling gem': 0.5,
  'power-up': 0.5,
  'iris, broken': 4.0,
  'door': 1.0,
  'rods': 12.0,
};

/// What the forecasts said about one kind of thing.
class _Tally {
  int met = 0;

  /// The ball turned although nothing was said to be in its way.
  int missed = 0;

  /// It was said to be hit, but the ball flew on.
  int notThere = 0;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final balance = gameBalance(startBalls: 100000);
  final physics = balance.physics;

  test('says what the rules then do, in $_seeds runs', () {
    final builder = gameBuilder(balance);
    final tallies = <String, _Tally>{};
    final wrong = <String>[];
    // How far iris panes were seen open in each step of their rhythm.
    final rhythm =
        (balance.beatSeconds(balance.irisOpenBeats + balance.irisClosedBeats) *
                stepsPerSecond)
            .round();
    final openings = List<double?>.filled(rhythm, null);
    for (var seed = _first; seed < _first + _seeds; seed++) {
      final world = 1 + seed % 24;
      final sim =
          gameRuns(
                balance,
                builder: builder,
                firstSeed: seed,
                firstWorld: world,
              ).start()
              as GameSim;
      final state = sim.state;
      final ball = state.balls[0];
      final forecast = BallForecast(balance, gameGlass);
      final random = SeededRandom(seed, stream: 96);

      String nameOf(int id) {
        for (final pane in state.panes) {
          if (pane.id == id) {
            return '${pane.type.name}${pane.isWhole ? '' : ', broken'}';
          }
        }
        if (state.rods.any((rods) => rods.id == id)) return 'rods';
        if (state.doors.any((door) => door.id == id)) return 'door';
        for (final gem in state.gems) {
          if (gem.id == id) return gem.isCircling ? 'circling gem' : 'gem';
        }
        return state.powerUps.any((item) => item.id == id)
            ? 'power-up'
            : 'nothing';
      }

      // What is nearest to a ball that turned.
      String nearest() {
        var (name, least) = ('nothing', 1.0);
        void offer(int id, double depth) {
          final away = (depth - ball.depth).abs();
          if (away < least) (name, least) = (nameOf(id), away);
        }

        for (final pane in state.panes) {
          offer(pane.id, pane.depth);
        }
        for (final gem in state.gems) {
          offer(gem.id, gem.depth);
        }
        for (final door in state.doors) {
          offer(door.id, door.depth);
          offer(door.id, door.buttonDepth);
        }
        for (final rods in state.rods) {
          offer(rods.id, rods.depth);
        }
        return name;
      }

      double side() => 2 * random.nextDouble() - 1;

      // Towards this place, more or less.
      Aim at(double x, double depth, double z) {
        final away = depth - state.cameraDepth;
        final more =
            (1 + state.fallSpeed / physics.ballSpeedRelativeToCamera) / away;
        return Aim(x: x * more, depth: 1, z: z * more);
      }

      // At the edge of an iris pane that opens or closes when the ball comes
      // there. Null if none does now, and false if none is near.
      (bool, Aim?) aimAtIris() {
        for (final pane in state.panes) {
          final away = pane.depth - state.cameraDepth;
          if (pane.type != PaneType.iris || !pane.isWhole || away < 4) continue;
          if (away > 30) break;
          final steps =
              away / physics.ballSpeedRelativeToCamera * stepsPerSecond;
          double? openIn(int steps) => openings[(state.step + steps) % rhythm];
          final open = openIn(steps.round());
          if (open == null || openIn(steps.round() + 1) == open) {
            return (true, null);
          }
          final edge = open + 0.5 * side();
          final turn = 2 * math.pi * random.nextDouble();
          return (
            true,
            at(
              pane.x + edge * math.cos(turn),
              pane.depth,
              pane.z + edge * math.sin(turn),
            ),
          );
        }
        return (false, null);
      }

      // Mostly anywhere, and often at doors and iris panes, or there would be
      // too few balls near their edges while they open.
      Aim aim() {
        if (random.nextInt(2) == 0) {
          for (final door in state.doors) {
            final away = door.buttonDepth - state.cameraDepth;
            if (away > 30) break;
            if (door.isButtonBroken) {
              if (door.slide >= physics.shaftRadius) continue;
              final edge = door.slide + 1.2 * random.nextDouble();
              return at(
                random.nextInt(2) == 0 ? edge : -edge,
                door.depth,
                side(),
              );
            }
            if (away > 3) {
              return at(door.buttonX, door.buttonDepth, door.buttonZ);
            }
          }
          for (final pane in state.panes) {
            final away = pane.depth - state.cameraDepth;
            if (pane.type != PaneType.iris || !pane.isWhole || away < 2) {
              continue;
            }
            if (away > 40) break;
            return at(1.5 * side(), pane.depth, 1.5 * side());
          }
        }
        final wide = random.nextInt(4) == 0 ? 0.6 : 0.16;
        return Aim(x: wide * side(), depth: 1, z: wide * side());
      }

      var start = -1;
      var waited = 0;
      var lastLeft = 0;
      var name = '';
      ({double x, double depth, double z})? move;
      for (var step = 1; step <= 60 * stepsPerSecond; step++) {
        for (final pane in state.panes) {
          if (pane.type == PaneType.iris && pane.isWhole) {
            openings[state.step % rhythm] = pane.opening;
          }
        }
        if (!ball.active) {
          final (isNear, atIris) = aimAtIris();
          // For a while it waits for the right moment.
          if (isNear && atIris == null && waited++ < rhythm ~/ 2) {
            sim.step();
            continue;
          }
          waited = 0;
          sim.throwBall(atIris ?? aim());
          start = -1;
          lastLeft = stepsIn(physics.ballLifeSeconds);
          move = null;
        }
        final wasActive = ball.active;
        final events = sim.step();
        if (!ball.active) continue;
        // It does not move in the step in which it is thrown.
        if (wasActive) lastLeft--;
        final last = move;
        final now = move = (
          x: ball.x - ball.previousX,
          depth: ball.depth - ball.previousDepth,
          z: ball.z - ball.previousZ,
        );
        // The camera breaks things too.
        final isDisturbed = events.any(
          (event) => switch (event) {
            PaneBroken(:final cause) => cause != BreakCause.ball,
            Crashed() || PowerUpUsed() => true,
            _ => false,
          },
        );
        final isHit = events.any(
          (event) =>
              event is PaneBroken ||
              event is PaneCracked ||
              event is GemBroken ||
              event is PowerUpCollected,
        );
        if (start >= 0) {
          final n = state.step - start;
          const same = 1e-6;
          final isAsSaid =
              n <= forecast.steps &&
              (ball.x - forecast.x(n)).abs() < same &&
              (ball.depth - forecast.depth(n)).abs() < same &&
              (ball.z - forecast.z(n)).abs() < same;
          String when() => 'seed $seed, world $world, step ${state.step}';
          if (isDisturbed) {
            start = -1;
          } else if (n == forecast.contactStep) {
            final tally = tallies[name] ??= _Tally();
            tally.met++;
            if (isAsSaid && !isHit) {
              tally.notThere++;
              if (wrong.length < 20) wrong.add('no $name at ${when()}');
            }
            start = -1;
          } else if (!isAsSaid || isHit) {
            final what = nearest();
            (tallies[what] ??= _Tally()).missed++;
            if (wrong.length < 20) wrong.add('$what missed at ${when()}');
            start = -1;
          }
          if (start < 0) move = null;
          continue;
        }
        if (last == null) continue;
        // Its speed is known once two steps are alike but for wind and gravity
        // and nothing was hit at the end of the last one.
        const second = 1 / stepsPerSecond;
        final wind = balance.windPush * second * second + 1e-7;
        final fall = physics.ballGravity * second * second;
        if (isHit ||
            (now.x - last.x).abs() > wind ||
            (now.z - last.z).abs() > wind ||
            (now.depth - last.depth - fall).abs() > 1e-7) {
          continue;
        }
        forecast.look(state, ball, lastLeft);
        start = state.step;
        name = nameOf(forecast.contactId);
      }
    }
    for (final MapEntry(key: name, value: tally) in tallies.entries) {
      debugPrint(
        '$name: ${tally.met} forecast, ${tally.notThere} of them not there, '
        '${tally.missed} missed',
      );
    }
    final all = [
      // No room has one with a heart.
      for (final type in PaneType.values)
        if (type != PaneType.heart) type.name,
      'broken',
      'rods',
      'door',
      'gem',
      'circling gem',
      'power-up',
    ];
    for (final kind in all) {
      final count = tallies.entries
          .where(
            (one) =>
                kind == 'broken' ? one.key.endsWith(kind) : one.key == kind,
          )
          .fold(0, (sum, one) => sum + one.value.met);
      expect(count, greaterThan(5), reason: kind);
    }
    for (final MapEntry(key: name, value: tally) in tallies.entries) {
      final reason = '$name\n${wrong.join('\n')}';
      // A ball that is not told of something flies through it in the picture.
      // One rod in some hundred swings into a ball from the side.
      final missed = name == 'rods' ? tally.met ~/ 300 : 0;
      expect(tally.missed, lessThanOrEqualTo(missed), reason: reason);
      // One that is told too much only looks again.
      final share = _mostNotThere[name];
      final notThere = share == null ? 0 : 1 + tally.met * share ~/ 100;
      expect(tally.notThere, lessThanOrEqualTo(notThere), reason: reason);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}

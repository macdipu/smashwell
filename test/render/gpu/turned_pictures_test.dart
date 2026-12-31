// Pictures of the turned world as a phone shows it, 1080x2340, and the frames
// of a film. Runs only with --dart-define=PICTURES=<folder>.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../app/runs/game_levels.dart';
import '../open_world/kits.dart';
import '../well/fake_sim.dart';
import 'harness.dart';
import 'turned_stage.dart';

const _pictures = String.fromEnvironment('PICTURES');
const _slopes = String.fromEnvironment('SLOPES', defaultValue: '0,5,10');
const _world = int.fromEnvironment('WORLD', defaultValue: 1);
const _seed = int.fromEnvironment('SEED', defaultValue: 7);

/// Steps of the run to draw.
const _steps = String.fromEnvironment('STEPS', defaultValue: '330,1500,3300');

/// The world after world 1 is Moss Valley, as in the game. If not, it is the
/// same land again.
const _game = bool.fromEnvironment('GAME');

/// Frames of a film, 30 a second, from the first of [_steps] on.
const _film = int.fromEnvironment('FILM');

/// 3 for the pixels of a phone.
const _density = int.fromEnvironment('DENSITY', defaultValue: 3);

void main() {
  if (_pictures == '' || !setUpGpuTests('turned pictures')) {
    test('turned', () {}, skip: 'Draws pictures for people to look at.');
    return;
  }

  for (final slope in _slopes.split(',')) {
    testWidgets('pictures at a slope of $slope', (tester) async {
      final stage = TurnedStage(
        tester,
        slope: double.parse(slope),
        source: _game ? BorrowedKits.ofGame() : null,
      );
      await stage.open(density: _density);
      final sim = gameRuns(
        // So that a player who misses does not end the run.
        gameBalance(startBalls: 500),
        firstSeed: _seed,
        // It is another one with --dart-define=WORLD.
        // ignore: avoid_redundant_argument_values
        firstWorld: _world,
      ).start();
      final run = await Future.value(sim);
      final player = SelfPlayer();
      stage.scene.restart();
      Future<void> playTo(int step) async {
        while (run.state.step < step) {
          player.play(run);
          stage.scene.afterStep(run.state, run.step());
          if (run.state.step % 60 != 0) continue;
          // The next kit loads beside the frames. Reading begins in the draw,
          // and must not wait for the clock of the test.
          await tester.runAsync(() async {
            stage.scene.draw(run.state, 1);
            await stage.kits.allSettled();
          });
        }
        stage.scene.draw(run.state, 1);
      }

      final steps = _steps.split(',').map(int.parse).toList();
      if (_film > 0) {
        for (var i = 0; i < _film; i++) {
          await playTo(steps.first + 2 * i);
          await stage.picture('$_pictures/${'$i'.padLeft(4, '0')}.png');
        }
        return;
      }
      for (final step in steps) {
        await playTo(step);
        // On to the next moment with a ball, a pane and a gem in view.
        bool isNear(double depth) {
          final down = depth - run.state.cameraDepth;
          return down > 4 && down < 14;
        }

        for (var more = 1; more < 600; more++) {
          final state = run.state;
          if (state.balls.any(
                (ball) =>
                    ball.active &&
                    isNear(ball.depth) &&
                    ball.depth - state.cameraDepth < 7,
              ) &&
              state.panes.any((pane) => pane.isWhole && isNear(pane.depth)) &&
              state.gems.any((gem) => !gem.isBroken && isNear(gem.depth))) {
            break;
          }
          await playTo(step + more);
        }
        await stage.picture('$_pictures/slope${slope}_$step.png');
        debugPrint(
          'slope $slope, step $step: ${stage.calls} calls, '
          '${stage.triangles} triangles',
        );
      }
      // The hardest case for "not a tube": six panes, one behind the other.
      final row = FakeState()
        ..cameraDepth = 500
        ..previousCameraDepth = 500;
      for (var i = 0; i < 6; i++) {
        row.panes.add(FakePane(id: i, depth: 508 + 6.0 * i));
      }
      row.gems.add(FakeGem(id: 1, depth: 511, x: -1.2, z: 0.8));
      stage.scene
        ..restart()
        ..draw(row, 1);
      await stage.picture('$_pictures/slope${slope}_six_in_a_row.png');
    }, timeout: const Timeout(Duration(minutes: 10)));
  }
}

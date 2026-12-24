import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/screens/game_flow.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/power_up_button.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_sim.dart';
import 'harness.dart';

/// Counts what the button asks for.
class _Sim extends FakeSim {
  _Sim([super.onStep]);

  int used = 0;

  @override
  void usePowerUp() => used++;
}

void main() {
  final mark = find.byType(PowerUpMark);

  Future<TestApp> start(WidgetTester tester, GameSim sim) async {
    final app = TestApp(tester)..makeSim = () => sim;
    await app.launchGame();
    await app.startGame(l10n.play);
    // Past the guard of a new run.
    await app.frames(30);
    return app;
  }

  testWidgets('with the real rules: a Feather is hit, used, halves the speed '
      'for 5 s and is gone', (tester) async {
    final balance = loadBalance();
    RoomPlan room(int index) => const RoomPlan(
      world: 1,
      depth: 120,
      speed: 4,
      powerUps: [
        PowerUpPlacement(kind: PowerUpKind.feather, x: 0, depth: 12, z: 0),
      ],
    );
    final app = await start(
      tester,
      WellGameSim(balance, seed: 1, glass: const [], rooms: room),
    );
    final state = app.sims.single.state;
    expect(mark, findsNothing);
    // The fake renderer sees straight down there.
    await tester.tapAt(Offset.zero);
    for (var i = 0; i < 60 && state.heldPowerUp == null; i++) {
      await app.frames(1);
    }
    expect(state.heldPowerUp, PowerUpKind.feather);
    await app.frames(1);
    expect(find.bySemanticsLabel(l10n.usePowerUp('feather')), findsOneWidget);
    final speed = state.fallSpeed;
    final balls = state.ballCount;

    await tester.pump(PowerUpButton.guard);
    await tester.tap(mark);
    await app.frames(3);
    expect(state.activePowerUp, PowerUpKind.feather);
    expect(state.fallSpeed, speed / 2);
    expect(state.ballCount, balls, reason: 'no ball is thrown');
    expect(findLabel(l10n.secondsLeft(5)), findsOneWidget);
    await app.frames(60);
    expect(findLabel(l10n.secondsLeft(4)), findsOneWidget);

    // A pause stops its time too.
    await app.pause();
    final left = state.activePowerUpStepsLeft;
    await tester.pump(const Duration(seconds: 9));
    await tester.tap(findLabel(l10n.resume));
    await tester.pump(const Duration(seconds: 3));
    expect(state.activePowerUpStepsLeft, left);
    expect(findLabel(l10n.secondsLeft(4)), findsOneWidget);

    // Taps on it throw no ball while it only shows the time.
    await tester.tap(mark);
    await app.frames(2);
    expect(state.ballCount, balls);
    await app.frames(left + 5);
    expect(state.activePowerUp, isNull);
    expect(state.fallSpeed, speed);
    expect(mark, findsNothing);
  });

  testWidgets('a player who is tapping there when it appears does not use it', (
    tester,
  ) async {
    final sim = _Sim();
    final app = await start(tester, sim);
    final state = sim.state..heldPowerUp = PowerUpKind.feather;
    await app.frames(2);
    final place = tester.getCenter(mark);
    sim.aims.clear();
    await tester.tapAt(place);
    final early = await tester.startGesture(place);
    await tester.pump(PowerUpButton.guard);
    await early.up();
    await tester.pump();
    expect(sim.used, 0);
    await tester.tapAt(place);
    expect(sim.used, 1);
    expect(sim.aims, isEmpty);

    // The second tap of a double tap neither uses the next one nor throws.
    state
      ..heldPowerUp = null
      ..activePowerUp = PowerUpKind.feather
      ..activePowerUpStepsLeft = 300;
    await app.frames(2);
    await tester.tapAt(place);
    state.heldPowerUp = PowerUpKind.feather;
    await app.frames(2);
    await tester.tapAt(place);
    expect(sim.used, 1);
    await tester.pump(PowerUpButton.guard);
    await tester.tapAt(place);
    expect(sim.used, 2, reason: 'one that is held can end the active one');
    expect(sim.aims, isEmpty);
  });

  testWidgets('near misses throw no ball, and without a power-up the corner '
      'is part of the well', (tester) async {
    final sim = _Sim();
    final app = await start(tester, sim);
    sim.state.heldPowerUp = PowerUpKind.feather;
    await app.frames(2);
    final near = tester.getCenter(mark) + const Offset(32, 32);
    await tester.tapAt(near);
    expect(sim.aims, isEmpty);
    sim.state.heldPowerUp = null;
    await app.frames(2);
    await tester.tapAt(near);
    expect(sim.aims, hasLength(1));
  });

  testWidgets('a press that a pause interrupts is not kept for later', (
    tester,
  ) async {
    final sim = _Sim()..state.heldPowerUp = PowerUpKind.feather;
    final app = await start(tester, sim);
    await tester.pump(PowerUpButton.guard);
    final finger = await tester.startGesture(tester.getCenter(mark));
    await tester.binding.handlePopRoute();
    await tester.pump();
    await finger.up();
    expect(sim.used, 0);
    await app.frames(2);
  });

  testWidgets('it is gone when the run ends, without a PowerUpEnded', (
    tester,
  ) async {
    final sim = _Sim((state) {
      if (state.step == 40) {
        state
          ..heldPowerUp = PowerUpKind.feather
          ..activePowerUp = PowerUpKind.feather
          ..activePowerUpStepsLeft = 200;
      }
      if (state.step != 60) return const [];
      state.phase = RunPhase.ended;
      return [runEnded(5)];
    });
    final app = await start(tester, sim);
    while (sim.state.step < 50) {
      await app.frames(1);
    }
    expect(mark, findsOneWidget);
    while (sim.state.phase == RunPhase.playing) {
      await app.frames(1);
    }
    await app.frames(2);
    expect(mark, findsNothing);
    await tester.pump(GameFlow.endHold);
    await tester.pump();
    expect(find.byType(GameOverScreen), findsOneWidget);
    await tester.pump(GameOverScreen.tapGuard);
  });

  testWidgets('a screen reader hears what it does and the time left', (
    tester,
  ) async {
    final sim = _Sim()..state.heldPowerUp = PowerUpKind.feather;
    final app = await start(tester, sim);
    await tester.pump(PowerUpButton.guard);
    await app.frames(1);
    tester.semantics.tap(find.semantics.byLabel('Use Feather'));
    expect(sim.used, 1);
    sim.state
      ..heldPowerUp = null
      ..activePowerUp = PowerUpKind.feather
      ..activePowerUpStepsLeft = 61;
    await app.frames(2);
    expect(find.bySemanticsLabel('Feather, 2 seconds left'), findsOneWidget);
    sim.state.activePowerUpStepsLeft = 60;
    await app.frames(2);
    expect(find.bySemanticsLabel('Feather, 1 second left'), findsOneWidget);
  });
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/sim_stand_in.dart';
import 'package:smashwell_core/smashwell_core.dart';

import 'harness.dart';

void main() {
  testWidgets('a whole scripted run ends at 110 m, and Play again starts a '
      'new one', (tester) async {
    final app = TestApp(tester);
    await app.launch(buildView: SimStandIn.new);
    // The stand-in never settles, so pump single frames.
    await tester.tap(find.text(l10n.play));
    await tester.pump();
    expect(find.text(l10n.depthMetres(0)), findsOneWidget);
    expect(find.text(l10n.ballsLeft(loadBalance().startBalls)), findsOneWidget);

    var frames = 0;
    while (find.byType(GameOverScreen).evaluate().isEmpty) {
      await tester.pump(const Duration(microseconds: 16667));
      expect(++frames, lessThan(1850), reason: 'the run never ended');
    }
    expect(frames, inInclusiveRange(1795, 1805), reason: '60 steps a second');
    expect(find.text(l10n.depthMetres(110)), findsOneWidget);
    expect(app.savedReplays, [0]);

    await tester.pump(GameOverScreen.tapGuard);
    await tester.tap(find.text(l10n.playAgain));
    await tester.pump();
    expect(find.byType(GameOverScreen), findsNothing);
    expect(find.text(l10n.depthMetres(0)), findsOneWidget);
    expect(app.sims, hasLength(2));
    expect(app.savedReplays, [1]);
  });

  testWidgets('the replay count survives a restart', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.reachGameOver();
    await app.playAgain();
    await app.reachGameOver();
    await app.playAgain();

    await app.launch();
    await app.openReplayCounts(l10n.appTitle);
    expect(find.text(l10n.playerReplays(1, 2)), findsOneWidget);
  });

  testWidgets('the first run and a run after a restart are not replays', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.launch();
    await app.play();
    expect(app.savedReplays, [0]);
  });

  testWidgets('taps in the same frame start one run and count once', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await tester.tap(find.text(l10n.play));
    await tester.tap(find.text(l10n.play), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(app.sims, hasLength(1));

    await app.reachGameOver();
    final button = find.text(l10n.playAgain);
    await tester.tap(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(app.sims, hasLength(2));
    expect(app.savedReplays, [1]);
  });

  testWidgets('two fingers on Play again count once', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.reachGameOver();
    final centre = tester.getCenter(find.text(l10n.playAgain));
    final first = await tester.startGesture(centre, pointer: 11);
    final second = await tester.startGesture(centre, pointer: 12);
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
    expect(app.savedReplays, [1]);
  });

  testWidgets('a player still tapping to throw does not press Play again', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.endRun();
    final centre = tester.getCenter(find.text(l10n.playAgain));

    await tester.tapAt(centre);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tapAt(centre);
    // A finger put down too early does not count when it lifts later.
    final early = await tester.startGesture(centre);
    await tester.pump(GameOverScreen.tapGuard);
    await early.up();
    await tester.pumpAndSettle();
    expect(find.byType(GameOverScreen), findsOneWidget);
    expect(app.savedReplays, [0]);

    await app.playAgain();
    expect(app.savedReplays, [1]);
    expect(
      GameOverScreen.tapGuard,
      lessThan(const Duration(seconds: 1)),
      reason: 'docs/ui.md: Play again works within 1 s',
    );
  });

  testWidgets('only the first end of the current run counts', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    app.sendEvents.last([runEnded(), runEnded(50)]);
    app.sendEvents.last([runEnded(60)]);
    await tester.pumpAndSettle();
    expect(find.byType(GameOverScreen), findsOneWidget);
    expect(find.text(l10n.depthMetres(110)), findsOneWidget);

    await tester.pump(GameOverScreen.tapGuard);
    await app.playAgain();
    app.sendEvents.first([runEnded(70)]);
    await tester.pumpAndSettle();
    expect(find.byType(GameOverScreen), findsNothing);
  });

  testWidgets('other events do not end the run', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    app.sendEvents.last(const [
      WorldEntered(world: 1),
      Crashed(paneId: 1, type: PaneType.flat, ballsLost: 1, ballsLeft: 0),
    ]);
    await tester.pumpAndSettle();
    expect(find.byType(GameOverScreen), findsNothing);
  });

  group('back button', () {
    late List<String> platformCalls;

    Future<TestApp> start(WidgetTester tester) async {
      platformCalls = [];
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
          platformCalls.add(call.method);
          return null;
        });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      return app;
    }

    testWidgets('does not leave or end a run', (tester) async {
      final app = await start(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(Placeholder), findsOneWidget);
      expect(app.sims, hasLength(1));
      expect(platformCalls, isNot(contains('SystemNavigator.pop')));
    });

    testWidgets('leaves the app from game over, counting nothing', (
      tester,
    ) async {
      final app = await start(tester);
      await app.reachGameOver();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(platformCalls, contains('SystemNavigator.pop'));
      expect(app.savedReplays, [0]);
    });

    testWidgets('closes the replay counts first', (tester) async {
      final app = await start(tester);
      await app.reachGameOver();
      await app.openReplayCounts(l10n.gameOver);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(l10n.replayCountsTitle), findsNothing);
      expect(find.byType(GameOverScreen), findsOneWidget);
      expect(platformCalls, isNot(contains('SystemNavigator.pop')));
    });
  });

  testWidgets('the run stands still while another app is in front', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch(buildView: SimStandIn.new);
    await tester.tap(find.text(l10n.play));
    Future<void> frames(int count) async {
      for (var i = 0; i < count; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
    }

    await frames(60);
    final state = app.sims.single.state;
    expect(state.step, inInclusiveRange(55, 61));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    // One frame may still be on its way.
    await frames(1);
    final step = state.step;
    await frames(300);
    expect(state.step, step);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await frames(1);
    expect(state.step, lessThanOrEqualTo(step + 5), reason: 'no catching up');
    await frames(60);
    expect(state.step, greaterThan(step + 50));
  });
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_renderer.dart';
import 'harness.dart';

void main() {
  testWidgets('a whole scripted run ends at 110 m, and Play again starts a '
      'new one', (tester) async {
    final app = TestApp(tester);
    await app.launchGame();
    // The game never settles, so pump single frames.
    await app.startGame(l10n.play);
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
    app.renderer = FakeRenderer();
    await app.startGame(l10n.playAgain);
    expect(find.byType(GameOverScreen), findsNothing);
    expect(find.text(l10n.depthMetres(0)), findsOneWidget);
    expect(app.sims, hasLength(2));
    expect(app.savedReplays, [1]);
    await app.frames(60);
    expect(app.sims.last.state.step, inInclusiveRange(55, 61));
  });

  group('the player gets to game over and can play again when', () {
    Future<void> expectPlayAgain(WidgetTester tester, TestApp app) async {
      await tester.pump();
      expect(find.byType(GameOverScreen), findsOneWidget);
      final depth = app.sims.last.state.cameraDepth;
      expect(find.text(l10n.depthMetres(depth.floor())), findsOneWidget);
      await tester.pump(GameOverScreen.tapGuard);
      await tester.pump();
      app.renderer = FakeRenderer();
      final before = app.sims.length;
      await app.startGame(l10n.playAgain);
      await app.frames(5);
      expect(app.sims, hasLength(before + 1));
      expect(app.sims.last.state.step, greaterThan(0));
    }

    testWidgets('something that listens to events fails', (tester) async {
      final app = TestApp(tester);
      var fails = true;
      await app.launchGame(
        alsoOnEvents: (events) {
          if (fails && app.sims.last.state.step > 60) {
            throw StateError('sound');
          }
        },
      );
      await app.startGame(l10n.play);
      while (tester.takeException() == null) {
        await app.frames(1);
        expect(app.sims.last.state.step, lessThan(400));
      }
      fails = false;
      await expectPlayAgain(tester, app);
    });

    testWidgets('a picture cannot be drawn', (tester) async {
      final app = TestApp(tester);
      await app.launchGame();
      await app.startGame(l10n.play);
      await app.frames(30);
      app.renderer.onDrawFailed!();
      await expectPlayAgain(tester, app);
    });

    testWidgets('the rules refuse the next room in the middle of a run', (
      tester,
    ) async {
      final balance = loadBalance();
      RoomPlan room(int index) => RoomPlan(
        world: 1,
        // The third room is far too deep.
        depth: index < 2 ? 60 : 20000,
        speed: 4,
      );
      final app = TestApp(tester)
        ..makeSim = () =>
            WellGameSim(balance, seed: 1, glass: const [], rooms: room);
      await app.launchGame();
      await app.startGame(l10n.play);
      Object? error;
      for (var i = 0; i < 1000 && error == null; i++) {
        await app.frames(1);
        error = tester.takeException();
      }
      expect(error, isArgumentError);
      expect(app.sims.last.state.step, greaterThan(0));
      app.makeSim = null;
      await expectPlayAgain(tester, app);
    });

    testWidgets('the models cannot be loaded', (tester) async {
      final app = TestApp(tester)..renderer.fails = true;
      await app.launchGame();
      await app.startGame(l10n.play);
      expect(tester.takeException(), isStateError);
      await expectPlayAgain(tester, app);
    });
  });

  testWidgets('a run that cannot be made counts nothing and can be tried '
      'again', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.reachGameOver();
    app.makeSim = () => throw ArgumentError('bad room');
    await app.playAgain();
    expect(tester.takeException(), isArgumentError);
    expect(find.byType(GameOverScreen), findsOneWidget);
    expect(app.savedReplays, [0]);
    app.makeSim = null;
    await app.playAgain();
    expect(find.byType(GameOverScreen), findsNothing);
    expect(app.savedReplays, [1]);
  });

  testWidgets('a failure of an old run does not end the new one', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    final oldFailure = app.sendFailure;
    await app.reachGameOver();
    await app.playAgain();
    oldFailure();
    await tester.pumpAndSettle();
    expect(find.byType(GameOverScreen), findsNothing);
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
    expect(find.text(l10n.playerCounts(1, 2, 0)), findsOneWidget);
  });

  testWidgets('a later Play by a player who finished a run is a reopening', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    expect(app.savedReopened, [0]);
    await app.reachGameOver();
    await app.playAgain();
    await app.reachGameOver();

    await app.launch();
    await app.play();
    expect(app.savedReplays, [1]);
    expect(app.savedReopened, [1]);
    await app.launch();
    await app.openReplayCounts(l10n.appTitle);
    expect(find.text(l10n.playerCounts(1, 1, 1)), findsOneWidget);
    expect(find.text('Player 1: 1 replay, 1 reopened'), findsOneWidget);
    await app.startNextPlayer(2);
    await app.play();
    expect(app.savedReopened, [1, 0]);
  });

  testWidgets('a run left before its end is neither replay nor reopening', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.launch();
    await app.play();
    expect(app.savedReplays, [0]);
    expect(app.savedReopened, [0]);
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

  testWidgets('tapping on and on after the end is never a replay', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.endRun();
    final centre = tester.getCenter(find.text(l10n.playAgain));
    final corner = tester.getTopLeft(find.byType(GameOverScreen));
    bool looksReady() =>
        tester.widget<FilledButton>(find.byType(FilledButton)).enabled;

    for (var i = 0; i < 20; i++) {
      // Some taps are elsewhere on the screen.
      await tester.tapAt(i % 3 == 1 ? corner + const Offset(5, 5) : centre);
      await tester.pump(const Duration(milliseconds: 250));
      expect(looksReady(), isFalse);
    }
    expect(app.savedReplays, [0]);

    // After a pause, one normal tap works at once.
    await tester.pump(const Duration(milliseconds: 150));
    expect(looksReady(), isTrue);
    final finger = await tester.startGesture(centre);
    await tester.pump(const Duration(milliseconds: 80));
    await finger.moveBy(const Offset(2, 1));
    await tester.pump(const Duration(milliseconds: 20));
    expect(looksReady(), isTrue);
    await finger.up();
    await tester.pumpAndSettle();
    expect(app.savedReplays, [1]);
  });

  testWidgets('a touch elsewhere makes a ready Play again wait', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.reachGameOver();
    for (final other in [
      tester.getCenter(find.text(l10n.gameOver)),
      const Offset(5, 5),
    ]) {
      final resting = await tester.startGesture(other, pointer: 21);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text(l10n.playAgain));
      await tester.pump(const Duration(milliseconds: 100));
      await resting.up();
      await tester.pump(GameOverScreen.quietTime);
    }
    expect(app.savedReplays, [0]);
    await app.playAgain();
    expect(app.savedReplays, [1]);
  });

  testWidgets(
    'a resting finger that moves a little does not block Play again',
    (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      await app.endRun();
      final resting = await tester.startGesture(
        const Offset(5, 5),
        pointer: 21,
      );
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await resting.moveBy(Offset(0, i.isEven ? 1 : -1));
      }
      await tester.pump();
      await tester.tap(find.text(l10n.playAgain), pointer: 22);
      await tester.pumpAndSettle();
      await resting.up();
      expect(app.savedReplays, [1]);
    },
  );

  testWidgets('a cancelled touch also makes Play again wait', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.reachGameOver();
    final other = await tester.startGesture(const Offset(5, 5), pointer: 21);
    await tester.pump(GameOverScreen.quietTime);
    await other.cancel();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text(l10n.playAgain));
    await tester.pumpAndSettle();
    expect(app.savedReplays, [0]);
    await app.playAgain();
    expect(app.savedReplays, [1]);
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
    await app.launchGame();
    await app.startGame(l10n.play);
    final frames = app.frames;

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
    // The first two frames only start the clock again. The third would see all
    // the time that has passed.
    await frames(3);
    expect(state.step, inInclusiveRange(step + 1, step + 5));
    await frames(60);
    expect(state.step, inInclusiveRange(step + 55, step + 66));
  });
}

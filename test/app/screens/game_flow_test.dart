import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/game_flow.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/render/well/well_view.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_renderer.dart';
import '../../render/well/fake_sim.dart';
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
      expect(++frames, lessThan(1900), reason: 'the run never ended');
    }
    // 1800 steps, and then the end is held for 48 frames.
    expect(frames, inInclusiveRange(1843, 1853), reason: '60 steps a second');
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
    // The numbers are those of the very end, not of the frame before it.
    expect(
      app.logLines.where((line) => line.contains('ended at')).single,
      contains('ended at 110.0 m, room 1, 30.0 s'),
    );
  });

  group('when a crash ends the run', () {
    /// Shatters the glass and ends in step 5.
    GameSim crashSim() => FakeSim((state) {
      if (state.step == 1) state.panes.add(FakePane(id: 1, depth: 2));
      if (state.step != 5) return const [];
      state.panes.single.released.addAll([0, 1, 2]);
      state
        ..cameraDepth = 2
        ..ballCount = 0
        ..phase = RunPhase.ended;
      return [
        const Crashed(
          paneId: 1,
          type: PaneType.flat,
          ballsLost: 8,
          ballsLeft: 0,
        ),
        const PaneBroken(
          paneId: 1,
          type: PaneType.flat,
          releasedShards: [0, 1, 2],
          cause: BreakCause.crash,
          depth: 2,
          x: 0,
          z: 0,
        ),
        runEnded(2),
      ];
    });

    Future<TestApp> crash(
      WidgetTester tester, {
      void Function(List<GameEvent>)? alsoOnEvents,
    }) async {
      final app = TestApp(tester)..makeSim = crashSim;
      await app.launchGame(alsoOnEvents: alsoOnEvents);
      await app.startGame(l10n.play);
      while (app.sims.last.state.phase != RunPhase.ended) {
        await app.frames(1);
      }
      return app;
    }

    testWidgets('it is seen before game over, and its events come once', (
      tester,
    ) async {
      final heard = <Type>[];
      await crash(
        tester,
        alsoOnEvents: (events) =>
            heard.addAll(events.map((event) => event.runtimeType)),
      );
      expect(heard, [Crashed, PaneBroken, RunEnded], reason: 'at once');
      await tester.pump(const Duration(milliseconds: 16));
      for (var i = 0; i < 7; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(WellView), findsOneWidget);
        expect(find.text(l10n.ballsLeft(0)), findsOneWidget);
        expect(find.byType(GameOverScreen), findsNothing);
      }
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.byType(GameOverScreen), findsOneWidget);
      expect(find.text(l10n.depthMetres(2)), findsOneWidget);
      expect(heard, [Crashed, PaneBroken, RunEnded]);
    });

    testWidgets('taps neither throw nor press Play again', (tester) async {
      final app = await crash(tester);
      const centre = Offset(400, 300);
      final sim = app.sims.last as FakeSim;
      for (var i = 0; i < 7; i++) {
        await tester.tapAt(centre);
        await tester.pump(const Duration(milliseconds: 100));
      }
      // Lifted on the button.
      final late = await tester.startGesture(centre);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();
      final button = tester.getCenter(find.text(l10n.playAgain));
      await late.moveTo(button);
      await late.up();
      await tester.tapAt(button);
      await tester.pump();
      expect(sim.aims, isEmpty);
      expect(app.sims, hasLength(1));
      expect(app.savedReplays, [0]);
      await tester.pump(GameOverScreen.tapGuard);
    });

    testWidgets('the run is saved as finished at once', (tester) async {
      final app = await crash(tester);
      await app.launch();
      await app.play();
      expect(app.savedReopened, [1]);
    });

    testWidgets('a failure then goes straight to game over, and the run still '
        'counts as finished', (tester) async {
      final app = await crash(tester);
      app.renderer.onDrawFailed!();
      await tester.pump();
      await tester.pump();
      expect(find.byType(GameOverScreen), findsOneWidget);
      expect(find.text(l10n.depthMetres(2)), findsOneWidget);
      expect(app.savedBroken, [0]);
      await tester.pump(GameFlow.endHold + GameOverScreen.tapGuard);
      await app.playAgain();
      expect(app.savedReplays, [1]);
    });

    testWidgets('leaving the app then still leads to game over', (
      tester,
    ) async {
      await crash(tester);
      final binding = tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(const Duration(seconds: 5));
      binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byType(GameOverScreen), findsOneWidget);
      await tester.pump(GameOverScreen.tapGuard);
    });
  });

  group('sounds', () {
    /// Goes on without a sound until something stops the output.
    Future<Duration> untilQuiet(WidgetTester tester, TestApp app) async {
      var waited = Duration.zero;
      while (app.player.started) {
        await tester.pump(const Duration(milliseconds: 10));
        waited += const Duration(milliseconds: 10);
        expect(waited, lessThan(const Duration(seconds: 10)));
      }
      return waited;
    }

    testWidgets('play in a run and not on the start screen', (tester) async {
      final app = TestApp(tester);
      await app.launchGame();
      expect(app.player.loaded, isNotEmpty);
      expect(app.player.started, isFalse);
      await app.startGame(l10n.play);
      expect(app.player.started, isTrue);
      await app.frames(205);
      final kinds = [
        for (final file in app.player.files) file.substring(4, file.length - 3),
      ];
      expect(kinds, ['throw', 'gem', 'throw', 'break']);
      expect(app.player.from.map((from) => from.step), [120, 134, 180, 194]);
      // The test is faster than a vibration lasts, so two may be one.
      expect(app.vibrator.felt, isNotEmpty);
    });

    testWidgets('of the last crash end by themselves, also in game over', (
      tester,
    ) async {
      final app = TestApp(tester)
        ..makeSim = () => FakeSim((state) {
          if (state.step != 5) return const [];
          state
            ..ballCount = 0
            ..phase = RunPhase.ended;
          return [
            const Crashed(
              paneId: 1,
              type: PaneType.flat,
              ballsLost: 8,
              ballsLeft: 0,
            ),
            runEnded(2),
          ];
        });
      await app.launchGame();
      await app.startGame(l10n.play);
      final stops = app.player.stops;
      for (var i = 0; i < 20 && app.player.played.isEmpty; i++) {
        await app.frames(1);
      }
      expect(app.player.files.single, startsWith('sfx_crash_'));
      await tester.pump(GameFlow.endHold);
      await tester.pump();
      expect(find.byType(GameOverScreen), findsOneWidget);
      expect(app.player.started, isTrue);
      expect(app.player.stops, stops);
      // The longest crash sound takes 1.45 s at its lowest pitch.
      final rest = await untilQuiet(tester, app);
      expect(
        rest + GameFlow.endHold,
        greaterThan(const Duration(milliseconds: 1450)),
      );
      expect(rest, lessThan(const Duration(seconds: 2)));

      app.renderer = FakeRenderer();
      await app.startGame(l10n.playAgain);
      expect(app.player.started, isTrue);
    });

    testWidgets('of a run started at once are not cut off', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      await app.reachGameOver();
      await app.playAgain();
      await tester.pump(const Duration(seconds: 5));
      expect(app.player.started, isTrue);
    });

    testWidgets('end after a run that broke down', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      app.sendFailure();
      await untilQuiet(tester, app);
      expect(find.byType(GameOverScreen), findsOneWidget);
    });

    testWidgets('stop while another app is in front', (tester) async {
      final app = TestApp(tester);
      await app.launchGame();
      await app.startGame(l10n.play);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(app.player.started, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(app.player.started, isTrue);
    });

    testWidgets('that fail do not end a run or stop a new one', (tester) async {
      final app = TestApp(tester);
      await app.launchGame();
      app.player.breaks = true;
      await app.startGame(l10n.play);
      await app.frames(260);
      expect(app.sims.last.state.step, greaterThan(200));
      expect(find.byType(GameOverScreen), findsNothing);
      expect(tester.takeException(), isNull);
      app.player.breaks = false;
    });
  });

  group('a broken run', () {
    testWidgets('is counted, but playing again after it is no replay', (
      tester,
    ) async {
      final app = TestApp(tester)..renderer.fails = true;
      await app.launchGame();
      await app.startGame(l10n.play);
      for (var broken = 1; broken <= 4; broken++) {
        expect(tester.takeException(), isStateError);
        await tester.pump();
        expect(app.savedBroken, [broken]);
        await tester.pump(GameOverScreen.tapGuard);
        await tester.pump();
        await app.startGame(l10n.playAgain);
      }
      expect(tester.takeException(), isStateError);
      expect(app.savedReplays, [0]);
      expect(app.savedBroken, [5]);
      expect(app.logLines, hasLength(5));
      expect(app.logLines, everyElement(contains('FAILED at 0.0 m')));
    });

    testWidgets('leaves replays after good runs as they are', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      await app.reachGameOver();
      await app.playAgain();
      expect(app.savedReplays, [1]);
      app.sendFailure();
      await tester.pumpAndSettle();
      await tester.pump(GameOverScreen.tapGuard);
      await app.playAgain();
      expect(app.savedReplays, [1], reason: 'after the broken run');
      await app.reachGameOver();
      await app.playAgain();
      expect(app.savedReplays, [2]);
      expect(app.savedBroken, [1]);
      await app.launch();
      await app.openReplayCounts(l10n.appTitle);
      expect(
        find.text('Player 1: 2 replays, 0 reopened, 1 broken'),
        findsOneWidget,
      );
    });

    testWidgets('does not make the next Play a reopening', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      app.sendFailure();
      await tester.pumpAndSettle();
      await tester.pump(GameOverScreen.tapGuard);
      await app.launch();
      await app.play();
      expect(app.savedReopened, [0]);
      expect(app.savedBroken, [1]);
    });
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

    testWidgets('loading never answers', (tester) async {
      final app = TestApp(tester);
      final stuck = app.renderer..hangs = true;
      await app.launchGame();
      await app.startGame(l10n.play);
      await tester.pump(WellView.loadLimit - const Duration(seconds: 1));
      expect(find.byType(GameOverScreen), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isA<TimeoutException>());
      expect(stuck.abandoned, 1);
      await expectPlayAgain(tester, app);
      expect(app.savedBroken, [1]);
      expect(app.savedReplays, [0]);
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
    expect(find.text(l10n.playerCounts(1, 2, 0, 0)), findsOneWidget);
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
    expect(find.text(l10n.playerCounts(1, 1, 1, 0)), findsOneWidget);
    expect(
      find.text('Player 1: 1 replay, 1 reopened, 0 broken'),
      findsOneWidget,
    );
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
    await tester.pump(GameFlow.endHold);
    await tester.pumpAndSettle();
    expect(find.byType(GameOverScreen), findsOneWidget);
    expect(find.text(l10n.depthMetres(110)), findsOneWidget);

    await tester.pump(GameOverScreen.tapGuard);
    await app.playAgain();
    app.sendEvents.first([runEnded(70)]);
    await tester.pump(GameFlow.endHold);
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

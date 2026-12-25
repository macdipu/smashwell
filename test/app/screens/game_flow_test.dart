import 'dart:async';
import 'dart:developer' show Timeline;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/audio/sound_player.dart';
import 'package:smashwell/app/screens/game_flow.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/home_screen.dart';
import 'package:smashwell/render/well/well_view.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_renderer.dart';
import '../../render/well/fake_sim.dart';
import '../audio/fakes.dart' show FakePlayer;
import 'harness.dart';

void main() {
  testWidgets('a whole scripted run ends at 110 m, and Play again starts a '
      'new one', (tester) async {
    final app = TestApp(tester);
    await app.launchGame();
    // The game never settles, so pump single frames.
    await app.startGame(l10n.play);
    expect(findLabel(l10n.depthMetres(0)), findsOneWidget);
    expect(findLabel(l10n.ballCount(loadBalance().startBalls)), findsOneWidget);

    var frames = 0;
    while (find.byType(GameOverScreen).evaluate().isEmpty) {
      await tester.pump(const Duration(microseconds: 16667));
      expect(++frames, lessThan(1900), reason: 'the run never ended');
    }
    // 1800 steps, and then the end is held for 48 frames.
    expect(frames, inInclusiveRange(1843, 1853), reason: '60 steps a second');
    expect(findLabel(l10n.depthMetres(110)), findsOneWidget);
    expect(app.savedReplays, [0]);

    await tester.pump(GameOverScreen.tapGuard);
    app.renderer = FakeRenderer();
    await app.startGame(l10n.playAgain);
    expect(find.byType(GameOverScreen), findsNothing);
    expect(findLabel(l10n.depthMetres(0)), findsOneWidget);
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
      FakePlayer? player,
    }) async {
      final app = TestApp(tester)..makeSim = crashSim;
      if (player != null) app.player = player;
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
        expect(findLabel(l10n.ballCount(0)), findsOneWidget);
        expect(find.byType(GameOverScreen), findsNothing);
      }
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.byType(GameOverScreen), findsOneWidget);
      expect(findLabel(l10n.depthMetres(2)), findsOneWidget);
      expect(heard, [Crashed, PaneBroken, RunEnded]);
    });

    testWidgets('it is heard and felt once, and plays out at game over', (
      tester,
    ) async {
      final app = await crash(tester);
      expect(app.player.runFiles.single, startsWith('sfx_crash_'));
      expect(app.vibrator.felt, [Vibration.strong]);
      final stops = app.player.stops;
      await tester.pump(GameFlow.endHold);
      await tester.pump();
      expect(find.byType(GameOverScreen), findsOneWidget);
      expect(app.player.stops, stops);
      await tester.pump(GameOverScreen.tapGuard);
      app.renderer = FakeRenderer();
      await app.startGame(l10n.playAgain);
      await app.frames(10);
      expect(app.player.runFiles, hasLength(2), reason: 'the next run too');
      expect(app.player.stops, stops, reason: 'over the end of the last one');
    });

    testWidgets('it ends the same without any sound', (tester) async {
      final missing = {
        for (final MapEntry(key: sfx, value: count) in shippedFiles.entries)
          for (var number = 1; number <= count; number++) sfx.file(number),
      };
      final app = await crash(tester, player: FakePlayer(missing: missing));
      expect(app.player.files, isEmpty);
      await tester.pump(GameFlow.endHold);
      await tester.pump();
      expect(find.byType(GameOverScreen), findsOneWidget);
      await tester.pump(GameOverScreen.tapGuard);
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
      final button = tester.getCenter(findLabel(l10n.playAgain));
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
      expect(findLabel(l10n.depthMetres(2)), findsOneWidget);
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

  testWidgets('sounds are measured from the start of their step', (
    tester,
  ) async {
    late int inStep;
    final app = TestApp(tester)
      ..makeSim = () => FakeSim((state) {
        if (state.step != 5) return const [];
        inStep = Timeline.now;
        // A slow step, so that a time taken after it is clearly later.
        while (Timeline.now < inStep + 1000) {}
        return const [BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 29)];
      });
    await app.launchGame();
    await app.startGame(l10n.play);
    await app.frames(10);
    final thrown = app.player.files.indexWhere(
      (file) => file.startsWith('sfx_throw_'),
    );
    expect(app.player.runFiles, hasLength(1));
    final from = app.player.from[thrown];
    expect(from.step, 5);
    expect(from.at.inMicroseconds, lessThanOrEqualTo(inStep));
  });

  testWidgets('a run that is left stops its sounds', (tester) async {
    final app = TestApp(tester);
    await app.launchGame();
    await app.startGame(l10n.play);
    await app.frames(5);
    final stops = app.player.stops;
    await tester.pumpWidget(const SizedBox());
    expect(app.player.stops, stops + 1);
    await tester.pump(const Duration(seconds: 2));
    expect(app.logLines.last, contains('left at'));
  });

  group('when sounds throw', () {
    /// Throws a ball in step 5, and ends in step 20.
    GameSim shortSim() => FakeSim((state) {
      if (state.step == 5) {
        return const [BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 29)];
      }
      if (state.step != 20) return const [];
      state.phase = RunPhase.ended;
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

    Future<TestApp> start(WidgetTester tester) async {
      final app = TestApp(tester)..makeSim = shortSim;
      await app.launchGame();
      await app.startGame(l10n.play);
      return app;
    }

    Future<void> stepTo(TestApp app, int step) async {
      for (var i = 0; i < 60 && app.sims.last.state.step < step; i++) {
        await app.frames(1);
      }
      expect(app.sims.last.state.step, step, reason: 'the run goes on');
    }

    /// The run ends as any other, and Play again after it is a replay.
    Future<void> expectCounts(WidgetTester tester, TestApp app) async {
      await tester.pump(GameFlow.endHold);
      await tester.pump();
      expect(find.byType(GameOverScreen), findsOneWidget);
      expect(app.savedBroken, [0]);
      await tester.pump(GameOverScreen.tapGuard + const Duration(seconds: 1));
      expect(app.logLines.where((l) => l.contains('ended at')), hasLength(1));
      app.renderer = FakeRenderer();
      await app.startGame(l10n.playAgain);
      await app.frames(3);
      expect(app.sims, hasLength(2));
      expect(app.savedReplays, [1]);
      // Counted only for a player who finished a run.
      await app.launch();
      await app.play();
      expect(app.savedReopened, [1]);
    }

    testWidgets('on an ordinary step, the run goes on', (tester) async {
      final app = await start(tester);
      app.player.fails = true;
      await stepTo(app, 6);
      expect(tester.takeException(), isStateError);
      app.player.fails = false;
      await stepTo(app, 20);
      expect(app.player.runFiles.single, startsWith('sfx_crash_'));
      await expectCounts(tester, app);
    });

    testWidgets('on the last step, the run still counts', (tester) async {
      final app = await start(tester);
      await stepTo(app, 10);
      app.player.fails = true;
      await stepTo(app, 20);
      expect(tester.takeException(), isStateError);
      app.player.fails = false;
      await expectCounts(tester, app);
    });

    testWidgets('when the view goes away, the log is still written', (
      tester,
    ) async {
      final app = await start(tester);
      await stepTo(app, 10);
      app.player.fails = true;
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isStateError);
      app.player.fails = false;
      await tester.pump(const Duration(seconds: 2));
      expect(app.logLines.last, contains('left at'));
      expect(app.savedBroken, [0]);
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

    testWidgets('leaves no heartbeat behind', (tester) async {
      final app = TestApp(tester)
        ..makeSim = () => FakeSim((state) {
          state.ballCount = 3;
          return const [BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 3)];
        });
      await app.launchGame(soundFiles: {Sfx.low: 1});
      await app.startGame(l10n.play);
      await app.frames(70);
      expect(app.player.runFiles, hasLength(2));
      final stops = app.player.stops;
      app.renderer.onDrawFailed!();
      await tester.pump();
      await tester.pump();
      expect(find.byType(GameOverScreen), findsOneWidget);
      expect(app.player.stops, stops + 1);
      await tester.pump(const Duration(seconds: 3));
      expect(app.player.runFiles, hasLength(2));
    });

    testWidgets('leaves replays after good runs as they are', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      await app.reachGameOver();
      await app.playAgain();
      expect(app.savedReplays, [1]);
      app.sendFailure();
      await tester.settle();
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
        findLabel('Player 1: 2 replays, 0 reopened, 1 broken'),
        findsOneWidget,
      );
    });

    testWidgets('does not make the next Play a reopening', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      app.sendFailure();
      await tester.settle();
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
      expect(findLabel(l10n.depthMetres(depth.floor())), findsOneWidget);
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
    await tester.settle();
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
    expect(findLabel(l10n.playerCounts(1, 2, 0, 0)), findsOneWidget);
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
    expect(findLabel(l10n.playerCounts(1, 1, 1, 0)), findsOneWidget);
    expect(
      findLabel('Player 1: 1 replay, 1 reopened, 0 broken'),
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
    await tester.tap(findLabel(l10n.play));
    await tester.tap(findLabel(l10n.play), warnIfMissed: false);
    await tester.settle();
    expect(app.sims, hasLength(1));

    await app.reachGameOver();
    final button = findLabel(l10n.playAgain);
    await tester.tap(button);
    await tester.tap(button);
    await tester.settle();
    expect(app.sims, hasLength(2));
    expect(app.savedReplays, [1]);
  });

  testWidgets('two fingers on Play again count once', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.reachGameOver();
    final centre = tester.getCenter(findLabel(l10n.playAgain));
    final first = await tester.startGesture(centre, pointer: 11);
    final second = await tester.startGesture(centre, pointer: 12);
    await first.up();
    await second.up();
    await tester.settle();
    expect(app.savedReplays, [1]);
  });

  testWidgets('a player still tapping to throw does not press Play again', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.endRun();
    final centre = tester.getCenter(findLabel(l10n.playAgain));

    await tester.tapAt(centre);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tapAt(centre);
    // A finger put down too early does not count when it lifts later.
    final early = await tester.startGesture(centre);
    await tester.pump(GameOverScreen.tapGuard);
    await early.up();
    await tester.settle();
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

  testWidgets('Play again reacts 0.8 s after the run ended, not before', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.endRun();
    bool ready() =>
        tester.widget<FilledButton>(find.byType(FilledButton)).enabled;
    // The number of docs/decisions.md, not the constant.
    await tester.pump(const Duration(milliseconds: 790));
    expect(ready(), isFalse);
    await tester.pump(const Duration(milliseconds: 10));
    expect(ready(), isTrue);
  });

  testWidgets('tapping on and on after the end is never a replay', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.endRun();
    final centre = tester.getCenter(findLabel(l10n.playAgain));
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
    await tester.settle();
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
      tester.getCenter(findLabel(l10n.gameOver)),
      const Offset(5, 5),
    ]) {
      final resting = await tester.startGesture(other, pointer: 21);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(findLabel(l10n.playAgain));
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
      await tester.tap(findLabel(l10n.playAgain), pointer: 22);
      await tester.settle();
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
    await tester.tap(findLabel(l10n.playAgain));
    await tester.settle();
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
    await tester.settle();
    expect(find.byType(GameOverScreen), findsOneWidget);
    expect(findLabel(l10n.depthMetres(110)), findsOneWidget);

    await tester.pump(GameOverScreen.tapGuard);
    await app.playAgain();
    app.sendEvents.first([runEnded(70)]);
    await tester.pump(GameFlow.endHold);
    await tester.settle();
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
    await tester.settle();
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
      await tester.settle();
      expect(find.byType(Placeholder), findsOneWidget);
      expect(app.sims, hasLength(1));
      expect(platformCalls, isNot(contains('SystemNavigator.pop')));
    });

    testWidgets('goes Home from game over, and then leaves, counting nothing', (
      tester,
    ) async {
      final app = await start(tester);
      await app.endRun();
      // Meant for the run.
      await tester.binding.handlePopRoute();
      await tester.settle();
      expect(find.byType(GameOverScreen), findsOneWidget);
      await tester.pump(GameOverScreen.tapGuard);
      await tester.binding.handlePopRoute();
      await tester.settle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(platformCalls, isNot(contains('SystemNavigator.pop')));
      await tester.binding.handlePopRoute();
      await tester.settle();
      expect(platformCalls, contains('SystemNavigator.pop'));
      expect(app.savedReplays, [0]);
      expect(app.savedReopened, [0]);
      expect(app.sims, hasLength(1));
    });

    testWidgets('closes the replay counts first', (tester) async {
      final app = await start(tester);
      await app.reachGameOver();
      await app.openReplayCounts(l10n.gameOver);
      await tester.binding.handlePopRoute();
      await tester.settle();
      expect(findLabel(l10n.replayCountsTitle), findsNothing);
      expect(find.byType(GameOverScreen), findsOneWidget);
      expect(platformCalls, isNot(contains('SystemNavigator.pop')));
    });
  });

  testWidgets('the run stands still while another app is in front, and goes on '
      'after Resume and 3 seconds', (tester) async {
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
    await frames(300);
    expect(state.step, step);
    await tester.tap(findLabel(l10n.resume));
    // A little less than 3 s.
    await frames(178);
    expect(state.step, step);
    await frames(2);
    // The first two frames only start the clock again. The third would see all
    // the time that has passed.
    await frames(3);
    expect(state.step, inInclusiveRange(step + 1, step + 5));
    await frames(60);
    expect(state.step, inInclusiveRange(step + 55, step + 66));
  });
}

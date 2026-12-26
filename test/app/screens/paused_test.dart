import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/game_flow.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/home_screen.dart';
import 'package:smashwell/app/screens/page_guard.dart';
import 'package:smashwell/app/screens/paused_panel.dart';
import 'package:smashwell/app/screens/playing_screen.dart';
import 'package:smashwell/app/screens/run_counters.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/settings_screen.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_renderer.dart';
import '../../render/well/fake_sim.dart';
import 'harness.dart';
import 'world_screens.dart';

void main() {
  setUpAll(() => WidgetController.hitTestWarningShouldBeFatal = true);
  tearDownAll(() => WidgetController.hitTestWarningShouldBeFatal = false);

  final panel = find.byType(PausedPanel);
  final countdown = find.byType(ResumeCountdown);
  const second = Duration(seconds: 1);

  /// The game with [sim], which runs since [frames] frames.
  Future<TestApp> start(
    WidgetTester tester, {
    GameSim Function()? sim,
    int frames = 40,
    Map<Sfx, int> soundFiles = shippedFiles,
  }) async {
    final app = TestApp(tester)..makeSim = sim ?? FakeSim.new;
    await app.launchGame(soundFiles: soundFiles);
    await app.startGame(l10n.play);
    await app.frames(frames);
    return app;
  }

  FakeSim simOf(TestApp app) => app.sims.last as FakeSim;

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pump();
  }

  testWidgets('the pause button stops the run without a throw, and Resume goes '
      'on after 3, 2, 1', (tester) async {
    final app = await start(tester);
    final sim = simOf(app);
    await tester.tap(pauseButton);
    await app.frames(1);
    expect(panel, findsOneWidget);
    expect(pauseButton, findsNothing);
    final step = sim.state.step;
    await app.frames(120);
    expect(sim.state.step, step);
    expect(app.renderer.paused, isTrue);

    await tester.tap(findLabel(l10n.resume));
    await tester.pump();
    expect(panel, findsNothing);
    for (final left in [3, 2, 1]) {
      expect(findLabel(l10n.countdown(left)), findsOneWidget);
      // A tap in the countdown is not kept for later.
      await tester.tapAt(const Offset(400, 450));
      await tester.pump(second);
    }
    expect(countdown, findsNothing);
    await app.frames(30);
    expect(sim.state.step, greaterThan(step + 20));
    expect(sim.aims, isEmpty);
    await tester.tapAt(const Offset(400, 450));
    expect(sim.aims, hasLength(1), reason: 'at once');
  });

  testWidgets('a tap beside the pause button throws no ball', (tester) async {
    final app = await start(tester);
    final rect = tester.getRect(find.byType(RoundButton));
    expect(rect.size, const Size(48, 48));
    for (final place in [
      rect.topRight + const Offset(4, -4),
      rect.bottomLeft + const Offset(1, -1),
      rect.bottomLeft + const Offset(-4, 4),
    ]) {
      await tester.tapAt(place);
    }
    await app.frames(2);
    expect(simOf(app).aims, isEmpty);
  });

  testWidgets('back pauses, and later goes on. Pressed again and again, it '
      'stays paused', (tester) async {
    final app = await start(tester);
    for (var i = 0; i < 12; i++) {
      await back(tester);
      expect(panel, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pump(PageGuard.time);
    await back(tester);
    expect(countdown, findsOneWidget);
    // And back out of the countdown.
    await tester.pump(second);
    await back(tester);
    expect(countdown, findsNothing);
    expect(panel, findsOneWidget);
    final step = app.sims.single.state.step;
    await tester.pump(second * 5);
    await app.frames(5);
    expect(app.sims.single.state.step, step, reason: 'no old countdown');
    expect(panel, findsOneWidget);
  });

  testWidgets('leaving the app pauses, also in the countdown', (tester) async {
    final app = await start(tester);
    app.leaveApp();
    await tester.pump(second);
    app.returnToApp();
    await tester.pump();
    expect(panel, findsOneWidget);
    final step = app.sims.single.state.step;
    await tester.pump(PageGuard.time);
    await tester.pump();
    await tester.tap(findLabel(l10n.resume));
    await tester.pump(second * 2);
    expect(countdown, findsOneWidget);
    app.leaveApp();
    await tester.pump(second * 10);
    app.returnToApp();
    await tester.pump();
    expect(panel, findsOneWidget);
    expect(countdown, findsNothing);
    await app.frames(60);
    expect(app.sims.single.state.step, step);
    await tester.tap(findLabel(l10n.resume));
    await tester.pump();
    expect(findLabel(l10n.countdown(3)), findsOneWidget, reason: 'all of it');
  });

  testWidgets('the pause button works in the countdown', (tester) async {
    final app = await start(tester);
    await app.pause();
    await tester.tap(findLabel(l10n.resume));
    await tester.pump(second);
    await tester.tap(pauseButton);
    await tester.pump();
    expect(panel, findsOneWidget);
  });

  testWidgets('a player who is still tapping presses nothing on the panel', (
    tester,
  ) async {
    final app = await start(tester);
    await back(tester);
    for (final label in [l10n.home, l10n.restart, l10n.resume, l10n.sound]) {
      final place = tester.getCenter(findLabel(label));
      for (var i = 0; i < 4; i++) {
        await tester.tapAt(place);
        await tester.pump(const Duration(milliseconds: 250));
      }
    }
    expect(panel, findsOneWidget);
    expect(app.sims, hasLength(1));
    expect(simOf(app).aims, isEmpty);
    expect(SaveStore.open(app.folder).settings.sound, isTrue);
  });

  testWidgets('a finger that was down before the pause does nothing when it '
      'lifts', (tester) async {
    tester.view.systemGestureInsets = const FakeViewPadding(left: 90);
    addTearDown(tester.view.reset);
    final app = await start(tester);
    // On the edge, where a throw comes when the finger lifts.
    final edge = await tester.startGesture(const Offset(8, 300), pointer: 31);
    final button = await tester.startGesture(
      tester.getCenter(pauseButton),
      pointer: 32,
    );
    await back(tester);
    expect(panel, findsOneWidget);
    await edge.up();
    await button.up();
    await tester.pump(PageGuard.time);
    await tester.pump();
    expect(panel, findsOneWidget);
    await tester.tap(findLabel(l10n.resume));
    await tester.pump(second * 3);
    await app.frames(5);
    expect(simOf(app).aims, isEmpty);
  });

  group('double taps', () {
    for (final gap in [0, 40, 150, 250]) {
      testWidgets('$gap ms apart do one thing', (tester) async {
        final app = await start(tester);
        Future<void> twice(Finder target) async {
          final place = tester.getCenter(target);
          await tester.tapAt(place);
          if (gap > 0) {
            await tester.pump();
            await tester.pump(Duration(milliseconds: gap));
          }
          await tester.tapAt(place);
          await tester.pump();
          await tester.pump(PageGuard.time);
          await tester.pump();
        }

        await twice(pauseButton);
        expect(panel, findsOneWidget);
        await twice(findLabel(l10n.resume));
        expect(countdown, findsOneWidget);
        await app.pause();
        app.renderer = FakeRenderer();
        await twice(findLabel(l10n.restart));
        expect(app.sims, hasLength(2));
        expect(panel, findsNothing);
        await app.pause();
        await twice(findLabel(l10n.home));
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(app.sims, hasLength(2));

        app.renderer = FakeRenderer();
        await twice(findLabel(l10n.play));
        expect(app.sims, hasLength(3));
        for (final sim in app.sims) {
          expect((sim as FakeSim).aims, isEmpty, reason: 'no throw');
        }
      });
    }
  });

  testWidgets('two buttons in the same frame do one thing', (tester) async {
    final app = await start(tester);
    await app.pause();
    final restart = tester.getCenter(findLabel(l10n.restart));
    final home = tester.getCenter(findLabel(l10n.home));
    await tester.tap(findLabel(l10n.resume));
    await tester.tapAt(restart);
    await tester.tapAt(home);
    await tester.pump();
    expect(countdown, findsOneWidget);
    expect(app.sims, hasLength(1));
    await app.pause();
    app.renderer = FakeRenderer();
    await tester.tapAt(restart);
    await tester.tapAt(home);
    await tester.pump();
    expect(app.sims, hasLength(2));
    expect(find.byType(PlayingScreen), findsOneWidget);
  });

  testWidgets('a new run takes taps 0.4 s after it appears, also from a player '
      'who never stops tapping', (tester) async {
    final app = await start(tester, frames: 0);
    for (var i = 0; i < 6; i++) {
      await tester.tapAt(const Offset(400, 450));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(simOf(app).aims.length, inInclusiveRange(1, 3));
  });

  group('a run given up while paused', () {
    /// Counts everything that is saved but the settings.
    Object counts(TestApp app) {
      final save = SaveStore.open(app.folder);
      return (save.players.toString(), save.bestDepth, save.worldReached);
    }

    for (final label in [l10n.restart, l10n.home]) {
      testWidgets('with $label counts for nothing', (tester) async {
        final app = await start(
          tester,
          sim: () => FakeSim()
            ..state.cameraDepth = 900
            ..state.world = 3,
        );
        final before = counts(app);
        await app.pause();
        app.renderer = FakeRenderer();
        await tester.tap(findLabel(label));
        await tester.pump();
        expect(counts(app), before);
        await tester.pump(const Duration(seconds: 2));
        expect(
          app.logLines.where((line) => line.contains('left at 900.0 m')),
          hasLength(1),
        );
        expect(app.logLines.join(), isNot(contains('FAILED')));
      });
    }

    testWidgets('after a finished one, Restart is no replay', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      await app.reachGameOver(110);
      await app.playAgain();
      expect(app.savedReplays, [1]);
      await app.pause();
      await tester.tap(findLabel(l10n.restart));
      await tester.settle();
      expect(app.sims, hasLength(3));
      expect(app.savedReplays, [1]);
      expect(app.savedReopened, [0]);
      expect(app.savedBroken, [0]);
      expect(SaveStore.open(app.folder).bestDepth, 110);
      // An old event does not end the new run.
      app.sendEvents[1]([runEnded(500)]);
      await tester.pump(GameFlow.endHold);
      expect(find.byType(GameOverScreen), findsNothing);
      expect(SaveStore.open(app.folder).bestDepth, 110);
    });

    testWidgets('leaves a clean new one', (tester) async {
      final app = await start(
        tester,
        sim: () => FakeSim((state) {
          if (state.step == 5) {
            state
              ..ballCount = 9
              ..streak = 4
              ..heldPowerUp = PowerUpKind.feather;
          }
          return const [];
        }),
      );
      expect(findLabel(l10n.ballCount(9)), findsOneWidget);
      await app.pause();
      app.renderer = FakeRenderer();
      await app.startGame(l10n.restart);
      expect(panel, findsNothing);
      expect(findLabel(l10n.ballCount(30)), findsOneWidget);
      expect(find.byType(RoundButton), findsOneWidget, reason: 'only pause');
      await app.frames(30);
      expect(app.sims.last.state.step, greaterThan(20), reason: 'no countdown');
    });

    for (final label in [l10n.restart, l10n.home]) {
      testWidgets('with $label and few balls leaves no heartbeat', (
        tester,
      ) async {
        var low = true;
        final app = await start(
          tester,
          soundFiles: {Sfx.low: 1, Sfx.throwBall: 1},
          sim: () => FakeSim((state) {
            if (!low) return const [];
            state.ballCount = 3;
            return const [BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 3)];
          }),
        );
        int beats() =>
            app.player.runFiles.where((file) => file == 'sfx_low_01').length;
        expect(beats(), 1);
        final stops = app.player.stops;
        await app.pause();
        expect(app.player.stops, stops + 1, reason: 'all sounds end');
        await tester.pump(second * 3);
        final before = beats();
        low = false;
        app.renderer = FakeRenderer();
        await app.startGame(label);
        await tester.pump(second * 3);
        await app.frames(60);
        expect(beats(), before);
        expect(app.player.started, isTrue, reason: 'awake for the next run');
      });
    }

    testWidgets('stays paused if no new run can be made', (tester) async {
      final app = await start(tester);
      await app.pause();
      app.makeSim = () => throw ArgumentError('bad room');
      await tester.tap(findLabel(l10n.restart));
      await tester.pump();
      expect(tester.takeException(), isArgumentError);
      expect(panel, findsOneWidget);
    });
  });

  testWidgets('sounds are silent until the countdown is over, and the '
      'heartbeat goes on', (tester) async {
    final app = await start(
      tester,
      soundFiles: {Sfx.low: 1},
      sim: () => FakeSim((state) {
        state.ballCount = 3;
        return state.step == 5
            ? const [BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 3)]
            : const [];
      }),
    );
    expect(app.player.runFiles, hasLength(1));
    await app.pause();
    final beats = app.player.runFiles.length;
    await tester.tap(findLabel(l10n.resume));
    await tester.pump(second);
    await tester.pump(second);
    expect(app.player.runFiles, hasLength(beats));
    await tester.pump(second);
    await tester.pump();
    expect(app.player.started, isTrue);
    expect(app.player.runFiles, hasLength(beats + 1));
  });

  testWidgets(
    'leaving the app and coming back before a frame is drawn starts no '
    'sound and no music',
    (tester) async {
      final app = await start(
        tester,
        soundFiles: {Sfx.low: 1},
        sim: () => FakeSim((state) {
          state.ballCount = 3;
          return state.step == 5
              ? const [BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 3)]
              : const [];
        }),
      );
      expect(app.player.runFiles, hasLength(1));
      expect(app.musicPlayer.playing, 'music_w01');
      app.musicPlayer.take();
      final stops = app.player.stops;
      app
        ..leaveApp()
        ..returnToApp();
      expect(app.player.stops, greaterThan(stops));
      await app.frames(3);
      expect(panel, findsOneWidget);
      expect(app.player.runFiles, hasLength(1), reason: 'no heartbeat');
      expect(app.musicPlayer.take(), ['stop in 0']);
      // And both go on with the run.
      await tester.pump(PageGuard.time);
      await tester.pump();
      await tester.tap(findLabel(l10n.resume));
      await tester.pump(second * 3);
      await app.frames(3);
      expect(app.player.started, isTrue);
      expect(app.musicPlayer.playing, 'music_w01');
    },
  );

  group('the end of a run', () {
    /// Ends in step 45.
    GameSim shortSim() => FakeSim((state) {
      if (state.step != 45) return const [];
      state.phase = RunPhase.ended;
      return [runEnded(20)];
    });

    testWidgets('cannot be paused while it is in view', (tester) async {
      final app = await start(tester, sim: shortSim);
      while (app.sims.single.state.phase == RunPhase.playing) {
        await app.frames(1);
      }
      await app.frames(1);
      expect(pauseButton, findsNothing);
      await back(tester);
      app.leaveApp();
      await tester.pump(const Duration(milliseconds: 100));
      app.returnToApp();
      await tester.pump();
      expect(panel, findsNothing);
      await tester.pump(GameFlow.endHold);
      await tester.pump();
      expect(find.byType(GameOverScreen), findsOneWidget);
      expect(SaveStore.open(app.folder).bestDepth, 20);
      await tester.pump(GameOverScreen.tapGuard);
    });

    testWidgets('in the frame of the pause wins', (tester) async {
      final app = await start(tester, sim: shortSim, frames: 0);
      while (app.sims.single.state.step < 44) {
        await app.frames(1);
      }
      await tester.tap(pauseButton);
      await app.frames(1);
      expect(app.sims.single.state.phase, RunPhase.ended);
      expect(panel, findsNothing);
      await tester.pump(GameFlow.endHold);
      await tester.pump();
      expect(find.byType(GameOverScreen), findsOneWidget);
      expect(SaveStore.open(app.folder).bestDepth, 20);
      await tester.pump(GameOverScreen.tapGuard);
    });
  });

  testWidgets('a run that breaks down while paused goes to game over', (
    tester,
  ) async {
    final app = await start(tester);
    await app.pause();
    app.renderer.onDrawFailed!();
    await tester.pump();
    await tester.pump();
    expect(find.byType(GameOverScreen), findsOneWidget);
    expect(app.savedBroken, [1]);
    await tester.pump(GameOverScreen.tapGuard);
  });

  testWidgets('the switches work at once and are saved', (tester) async {
    final app = await start(tester);
    await app.pause();
    for (final label in [l10n.music, l10n.sound]) {
      await tester.tap(findLabel(label));
      await tester.pump(PageGuard.time);
    }
    await tester.tap(findLabel(l10n.vibration));
    await tester.pump(PageGuard.time);
    expect(SaveStore.open(app.folder).settings, (
      music: false,
      sound: false,
      vibration: false,
      reducedMotion: false,
    ));
    expect(app.music.on, isFalse);
    expect(app.feedback.soundOn, isFalse);
    expect(app.feedback.vibrationOn, isFalse);
    expect(panel, findsOneWidget);
    await tester.tap(findLabel(l10n.sound));
    await tester.pump();
    await tester.tap(findLabel(l10n.music));
    await tester.pump();
    expect(app.musicPlayer.playing, isNull);
    await tester.tap(findLabel(l10n.resume));
    await tester.pump(second * 3);
    await app.frames(2);
    expect(app.player.started, isTrue);
    expect(app.musicPlayer.playing, 'music_w01');
  });

  testWidgets('switches tapped in the same frame all count', (tester) async {
    final app = await start(tester);
    await app.pause();
    for (final label in [l10n.music, l10n.sound, l10n.vibration]) {
      await tester.tap(findLabel(label));
    }
    await tester.pump();
    final (:music, :sound, :vibration, reducedMotion: _) = SaveStore.open(
      app.folder,
    ).settings;
    expect([music, sound, vibration], [false, false, false]);
    expect(app.music.on, isFalse);
    expect(app.feedback.soundOn, isFalse);
    expect(app.feedback.vibrationOn, isFalse);
  });

  testWidgets('a screen reader finds the panel and not the run behind it, and '
      'can tap at once', (tester) async {
    final app = await start(tester);
    expect(find.bySemanticsLabel(l10n.pause), findsOneWidget);
    // As it is in the tree that a screen reader gets.
    final balls = find.semantics.byLabel(RegExp('30 balls'));
    expect(balls, findsOne);
    await tester.tap(pauseButton);
    await tester.pump();
    await tester.pump();
    expect(balls, findsNothing);
    expect(find.bySemanticsLabel(l10n.paused), findsOneWidget);
    expect(
      tester.getSemantics(findLabel(l10n.vibration)),
      matchesSemantics(
        label: l10n.vibration,
        hasToggledState: true,
        isToggled: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    tester.semantics.tap(find.semantics.byLabel(l10n.resume));
    await tester.pump();
    expect(find.bySemanticsLabel(l10n.goesOnIn(3)), findsOneWidget);
    expect(app.sims, hasLength(1));
  });

  testWidgets('with reduced motion nothing on the panel moves', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final app = await start(tester);
    await app.pause();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.tap(findLabel(l10n.sound));
    await tester.pump();
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('the pause button and the panel have the look of the running '
      'world', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    app.sendEvents.last(const [
      WorldEntered(world: 2),
      RoomEntered(world: 2, room: 1),
    ]);
    await tester.settle();
    // World 2 has the only round main button of the first worlds.
    await app.pause();
    final button = tester.getSize(find.byType(FilledButton));
    expect(button.height, greaterThanOrEqualTo(136));
  });

  testWidgets(
    'music stops with the run and goes on after the countdown, at the '
    'place of the run',
    (tester) async {
      final app = await start(tester);
      final music = app.musicPlayer;
      expect(music.take(), ['load music_w01', 'start music_w01 at 0']);
      for (var i = 0; i < 2; i++) {
        await app.pause();
        expect(music.take(), ['stop in 0']);
        await tester.tap(findLabel(l10n.resume));
        await tester.pump(second * 2);
        expect(music.take(), isEmpty, reason: 'silent in the countdown');
        final step = app.sims.single.state.step;
        await tester.pump(second);
        await app.frames(30);
        final from = int.parse(music.take().single.split(' ').last);
        expect(from - step, inInclusiveRange(0, 1));
      }
      await app.pause();
      app.renderer = FakeRenderer();
      music.take();
      await app.startGame(l10n.restart);
      await app.frames(5);
      expect(music.take().single, matches(r'^start music_w01 at [01]$'));
      await app.pause();
      await tester.tap(findLabel(l10n.home));
      await tester.pump(second);
      expect(music.take(), ['stop in 0']);
      expect(music.playing, isNull);
    },
  );

  group('the music of a run', () {
    /// A crash in step 20 and the end in step 45.
    GameSim shortSim() => FakeSim((state) {
      if (state.step == 20) {
        return const [
          Crashed(paneId: 1, type: PaneType.flat, ballsLost: 8, ballsLeft: 9),
        ];
      }
      if (state.step != 45) return const [];
      state.phase = RunPhase.ended;
      return [runEnded(20)];
    });

    testWidgets('dips at a crash, and at the end fades out over game '
        'over', (tester) async {
      final app = await start(tester, sim: shortSim, frames: 25);
      final music = app.musicPlayer;
      expect(music.take().last, 'dip -6.0 for 500');
      await app.frames(30);
      expect(music.take(), ['stop in 2000']);
      await tester.pump(GameFlow.endHold);
      await tester.pump();
      expect(find.byType(GameOverScreen), findsOneWidget);
      expect(music.take(), isEmpty, reason: 'fades on');
      app.leaveApp();
      expect(music.take(), ['stop in 0']);
      app.returnToApp();
      await tester.pump(GameOverScreen.tapGuard);
    });

    testWidgets('is silent at once when the run breaks down', (tester) async {
      final app = await start(tester);
      app.musicPlayer.take();
      app.renderer.onDrawFailed!();
      await tester.pump();
      await tester.pump();
      expect(find.byType(GameOverScreen), findsOneWidget);
      expect(app.musicPlayer.take(), ['stop in 0']);
      await tester.pump(GameOverScreen.tapGuard);
    });
  });

  testWidgets('an error in the music does not stop the run', (tester) async {
    final app = TestApp(tester)..makeSim = FakeSim.new;
    await app.launchGame();
    app.musicPlayer.fails = true;
    await app.startGame(l10n.play);
    expect(tester.takeException(), isStateError);
    app.musicPlayer.fails = false;
    await app.frames(20);
    expect(app.sims.single.state.step, greaterThan(10));
    expect(find.byType(PlayingScreen), findsOneWidget);
  });

  testWidgets('the panel fits without scrolling at 320 x 640 and font scale '
      '1.3 in every world', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 640)
      ..padding = const FakeViewPadding(top: 28, bottom: 24);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    for (var world = 1; world <= ScreenLook.worldCount; world++) {
      await showWorldScreen(tester, WorldScreen.paused, ScreenLook.of(world));
      expect(tester.takeException(), isNull);
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
      expect(scroll.position.maxScrollExtent, 0, reason: 'world $world');
    }
  });

  group('from game over', () {
    testWidgets('Settings goes back to the same result', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      await app.reachGameOver(210, 3);
      void expectResult() {
        expect(findLabel(l10n.depthMetres(210)), findsOneWidget);
        expect(findLabel(l10n.newBestDepth), findsOneWidget);
        expect(findLabel(l10n.worldName('w3')), findsOneWidget);
      }

      expectResult();
      for (final byBack in [false, true]) {
        await tester.tap(findLabel(l10n.settings));
        await tester.pump();
        await tester.pump(PageGuard.time);
        expect(find.byType(SettingsScreen), findsOneWidget);
        if (byBack) {
          await back(tester);
        } else {
          await tester.tap(find.byType(BackArrowButton));
        }
        await tester.pump();
        await tester.pump(GameOverScreen.tapGuard);
        await tester.settle();
        expectResult();
      }
      await app.playAgain();
      expect(app.savedReplays, [1]);
      expect(app.sims, hasLength(2));
    });

    testWidgets('Home goes Home, and the best depth survives a restart', (
      tester,
    ) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      await app.reachGameOver(210);
      await tester.tap(findLabel(l10n.home));
      await tester.settle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(findLabel(l10n.depthMetres(210)), findsOneWidget);
      await app.launch();
      expect(findLabel(l10n.depthMetres(210)), findsOneWidget);
      expect(app.savedReplays, [0]);
    });

    testWidgets('Home and Settings wait like Play again', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      await app.endRun();
      for (var i = 0; i < 12; i++) {
        await tester.tapAt(
          tester.getCenter(findLabel(i.isEven ? l10n.home : l10n.settings)),
        );
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(GameOverScreen), findsOneWidget);
      }
      // A double tap on Settings changes nothing in it.
      await tester.pump(GameOverScreen.quietTime);
      final place = tester.getCenter(findLabel(l10n.settings));
      await tester.tapAt(place);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tapAt(place);
      await tester.settle();
      expect(find.byType(SettingsScreen), findsOneWidget);
    });
  });

  for (final size in const [Size(320, 480), Size(320, 640), Size(360, 780)]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('all can be reached at $size and font scale $scale', (
        tester,
      ) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = size
          ..padding = const FakeViewPadding(top: 28, bottom: 24)
          ..viewPadding = const FakeViewPadding(top: 28, bottom: 24);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final safe = Rect.fromLTRB(0, 28, size.width, size.height - 24);
        // World 2 has the highest main button.
        final app = await start(
          tester,
          sim: () => FakeSim()
            ..state.world = 2
            ..state.streak = 9
            ..state.ballCount = 120
            ..state.cameraDepth = 123456,
        );
        final count = tester.getRect(findLabel(l10n.ballCount(120)));
        final pause = tester.getRect(find.byType(RoundButton));
        expect(count.overlaps(pause), isFalse);
        expect(count.right, lessThan(pause.left));
        await app.pause();
        expect(tester.takeException(), isNull);
        for (final label in [
          l10n.resume,
          l10n.restart,
          l10n.home,
          l10n.music,
          l10n.sound,
          l10n.vibration,
        ]) {
          await tester.ensureVisible(findLabel(label));
          await tester.pump();
          final rect = tester.getRect(findLabel(label));
          expect(safe.expandToInclude(rect), safe, reason: label);
          expect(findLabel(label).hitTestable(), findsOneWidget);
        }
        for (final type in [FilledButton, TextButton, InkWell]) {
          for (final target
              in find
                  .descendant(of: panel, matching: find.byType(type))
                  .evaluate()) {
            expect(target.size!.height, greaterThanOrEqualTo(48));
            expect(target.size!.width, greaterThanOrEqualTo(48));
          }
        }
        await tester.ensureVisible(findLabel(l10n.resume));
        await tester.pump();
        await tester.tap(findLabel(l10n.resume));
        await tester.pump();
        expect(tester.takeException(), isNull);
        if (size.height >= 640 && scale <= 1.3) {
          expect(
            tester.getRect(findLabel(l10n.countdown(3))).top,
            greaterThan(
              tester
                  .getRect(
                    find.descendant(
                      of: find.byType(RunCounters),
                      matching: find.byType(FittedBox),
                    ),
                  )
                  .bottom,
            ),
          );
        }
      });
    }
  }
}

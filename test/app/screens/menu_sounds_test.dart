import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/audio/sound_player.dart';
import 'package:smashwell/app/screens/credits_screen.dart';
import 'package:smashwell/app/screens/game_flow.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/home_screen.dart';
import 'package:smashwell/app/screens/page_guard.dart';
import 'package:smashwell/app/screens/paused_panel.dart';
import 'package:smashwell/app/screens/playing_screen.dart';
import 'package:smashwell/app/screens/power_up_button.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/settings_screen.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_renderer.dart';
import '../../render/well/fake_sim.dart';
import '../audio/fakes.dart' show FakePlayer;
import 'harness.dart';

const _tap = 'sfx_menu_01';
const _back = 'sfx_menu_02';
const _record = 'sfx_menu_03';

void main() {
  setUpAll(() => WidgetController.hitTestWarningShouldBeFatal = true);
  tearDownAll(() => WidgetController.hitTestWarningShouldBeFatal = false);

  final arrow = find.byType(BackArrowButton);
  final panel = find.byType(PausedPanel);

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(findLabel(label));
    await tester.settle();
    // The page that may have opened takes taps from now on.
    await tester.pump(PageGuard.time);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.settle();
    await tester.pump(PageGuard.time);
  }

  Future<void> tapArrow(WidgetTester tester) async {
    await tester.tap(arrow);
    await tester.settle();
    await tester.pump(PageGuard.time);
  }

  /// The menu sounds since the last time this was asked.
  List<String> take(TestApp app) {
    final files = app.player.menuFiles;
    app.player.played.clear();
    return files;
  }

  /// The game itself, in a run that is past its first 0.4 s.
  Future<TestApp> startRun(
    WidgetTester tester, [
    GameSim Function()? sim,
  ]) async {
    final app = TestApp(tester)..makeSim = sim ?? FakeSim.new;
    await app.launchGame();
    await app.startGame(l10n.play);
    await app.frames(40);
    app.player.played.clear();
    return app;
  }

  group('each control sounds once', () {
    testWidgets('on Home, Settings and its pages', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      expect(take(app), isEmpty, reason: 'a screen that opens is silent');
      await tap(tester, l10n.settings);
      expect(take(app), [_tap]);
      for (final label in [l10n.music, l10n.vibration, l10n.reducedMotion]) {
        await tap(tester, label);
        expect(take(app), [_tap], reason: label);
      }
      await tap(tester, l10n.privacy);
      expect(take(app), [_tap]);
      await tapArrow(tester);
      expect(find.byType(PrivacyScreen), findsNothing);
      expect(take(app), [_back]);
      await tap(tester, l10n.credits);
      expect(take(app), [_tap]);
      await back(tester);
      expect(find.byType(CreditsScreen), findsNothing);
      expect(take(app), [_back], reason: "Android's back too");
      await tapArrow(tester);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(take(app), [_back]);
      await tap(tester, l10n.settings);
      take(app);
      await back(tester);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(take(app), [_back]);
      expect(app.vibrator.felt, isEmpty);
    });

    testWidgets('on Game over', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      expect(take(app), [_tap]);
      await app.reachGameOver(0.5);
      expect(take(app), isEmpty);
      await tap(tester, l10n.settings);
      expect(take(app), [_tap]);
      await back(tester);
      expect(take(app), [_back]);
      await tester.pump(GameOverScreen.tapGuard);
      await app.playAgain();
      expect(take(app), [_tap]);
      await app.reachGameOver(0.5);
      await back(tester);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(take(app), [_back]);
      await app.play();
      await app.reachGameOver(0.5);
      take(app);
      await tap(tester, l10n.home);
      expect(take(app), [_tap]);
    });

    testWidgets("in the owner's dialogs", (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.openReplayCounts(l10n.appTitle);
      expect(take(app), isEmpty, reason: 'nothing gives it away');
      await tap(tester, l10n.nextPlayer);
      expect(take(app), [_tap]);
      await tap(tester, l10n.cancel);
      expect(take(app), [_tap]);
      await back(tester);
      expect(findLabel(l10n.replayCountsTitle), findsNothing);
      expect(take(app), [_back]);
    });

    testWidgets('on Paused', (tester) async {
      final app = await startRun(tester);
      await app.pause();
      expect(app.player.started, isTrue, reason: 'awake for the panel');
      for (final label in [l10n.music, l10n.vibration]) {
        await tester.tap(findLabel(label));
        await tester.pump();
        expect(take(app), [_tap], reason: label);
      }
      await tester.tap(findLabel(l10n.resume));
      await tester.pump();
      expect(take(app), [_tap]);
      await back(tester);
      expect(panel, findsOneWidget);
      expect(take(app), isEmpty, reason: 'pausing is silent');
      await back(tester);
      expect(find.byType(ResumeCountdown), findsOneWidget);
      expect(take(app), [_back]);
      await tester.pump(const Duration(seconds: 3));
    });

    for (final label in [l10n.restart, l10n.home]) {
      testWidgets('$label on Paused is not cut off', (tester) async {
        final app = await startRun(tester);
        await app.pause();
        final stops = app.player.stops;
        app.renderer = FakeRenderer();
        await app.startGame(label);
        await app.frames(5);
        expect(panel, findsNothing);
        expect(take(app), [_tap]);
        expect(app.player.stops, stops);
        expect(app.player.started, isTrue);
      });
    }

    testWidgets('for a screen reader', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      tester.semantics.tap(find.semantics.byLabel(l10n.settings));
      await tester.settle();
      expect(take(app), [_tap]);
    });
  });

  group('what does nothing is silent', () {
    testWidgets('a switch that is fixed', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final app = TestApp(tester);
      await app.launch();
      await tap(tester, l10n.settings);
      take(app);
      await tap(tester, l10n.reducedMotion);
      expect(take(app), isEmpty);
    });

    testWidgets('the second tap of a double tap', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      final place = tester.getCenter(findLabel(l10n.settings));
      await tester.tapAt(place);
      await tester.pump();
      await tester.tapAt(place);
      await tester.settle();
      expect(take(app), [_tap]);
    });

    testWidgets('a second press before the screen has changed', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await tester.tap(findLabel(l10n.play));
      await tester.tap(findLabel(l10n.play));
      await tester.settle();
      expect(app.sims, hasLength(1));
      expect(take(app), [_tap]);
    });

    testWidgets('Restart or Resume after Resume in one frame', (tester) async {
      final app = await startRun(tester);
      await app.pause();
      for (final label in [l10n.resume, l10n.restart, l10n.resume]) {
        await tester.tap(findLabel(label));
      }
      await tester.pump();
      expect(app.sims, hasLength(1));
      expect(take(app), [_tap]);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('a second Restart in one frame', (tester) async {
      final app = await startRun(tester);
      await app.pause();
      app.renderer = FakeRenderer();
      await tester.tap(findLabel(l10n.restart));
      await app.startGame(l10n.restart);
      expect(app.sims, hasLength(2));
      expect(take(app), [_tap]);
    });

    testWidgets('Game over in its first moments', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      await app.endRun(0.5);
      take(app);
      await tester.tap(findLabel(l10n.playAgain));
      await back(tester);
      expect(find.byType(GameOverScreen), findsOneWidget);
      expect(take(app), isEmpty);
      await tester.pump(GameOverScreen.tapGuard);
    });

    testWidgets('back on Paused in its first 0.4 s', (tester) async {
      final app = await startRun(tester);
      await tester.tap(pauseButton);
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(panel, findsOneWidget);
      expect(take(app), isEmpty);
    });
  });

  testWidgets('nothing in a run sounds like a menu', (tester) async {
    final app = TestApp(tester)
      ..makeSim = () => FakeSim()..state.heldPowerUp = PowerUpKind.feather;
    await app.launchGame();
    await app.startGame(l10n.play);
    expect(take(app), [_tap]);
    // In the first 0.4 s nothing takes touches but the pause button.
    await tester.tapAt(const Offset(200, 300));
    await tester.pump();
    await tester.pump(PlayingScreen.tapGuard);
    expect(app.player.played, isEmpty);
    await tester.pump(PowerUpButton.guard);
    await tester.tapAt(const Offset(200, 300));
    await app.frames(3);
    await tester.tap(find.byType(PowerUpMark));
    await app.frames(3);
    await tester.tap(pauseButton);
    await app.frames(3);
    expect(panel, findsOneWidget);
    expect(app.player.played, isEmpty);
  });

  testWidgets("Android's own click never sounds", (tester) async {
    final clicks = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemSound.play') clicks.add(call.arguments);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final app = TestApp(tester)
      ..makeSim = () => FakeSim()..state.heldPowerUp = PowerUpKind.feather;
    await app.launchGame();
    await tap(tester, l10n.settings);
    await tap(tester, l10n.sound);
    await tap(tester, l10n.privacy);
    await tapArrow(tester);
    await tapArrow(tester);
    await app.startGame(l10n.play);
    await app.frames(40);
    await tester.tap(find.byType(PowerUpMark));
    await app.frames(3);
    await app.pause();
    await tester.tap(findLabel(l10n.sound));
    await tester.pump();
    await tester.tap(findLabel(l10n.resume));
    await tester.pump(const Duration(seconds: 3));
    expect(clicks, isEmpty);
  });

  group('TalkBack hears of each press that counts', () {
    /// The nodes that were pressed since the last time this was asked.
    List<Object?> Function() listen(WidgetTester tester) {
      final nodes = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, (
          message,
        ) async {
          final event = message! as Map<Object?, Object?>;
          if (event['type'] == 'tap') nodes.add(event['nodeId']);
          return null;
        });
      addTearDown(
        () => messenger.setMockDecodedMessageHandler<Object?>(
          SystemChannels.accessibility,
          null,
        ),
      );
      return () {
        final taken = [...nodes];
        nodes.clear();
        return taken;
      };
    }

    testWidgets('on the screens', (tester) async {
      final pressed = listen(tester);
      final app = TestApp(tester);
      await app.launch();
      Future<void> press(Finder button) async {
        final node = tester.getSemantics(button).id;
        await tester.tap(button);
        await tester.settle();
        await tester.pump(PageGuard.time);
        expect(pressed(), [node], reason: '$button');
      }

      await press(findLabel(l10n.settings));
      await press(findLabel(l10n.sound));
      await press(findLabel(l10n.privacy));
      await press(arrow);
      await press(arrow);
      final play = findLabel(l10n.play);
      final node = tester.getSemantics(play).id;
      await tester.tap(play);
      await tester.tap(play);
      await tester.settle();
      expect(pressed(), [node], reason: 'the second does nothing');
    });

    testWidgets('in a run and on Paused', (tester) async {
      final pressed = listen(tester);
      final app = await startRun(
        tester,
        () => FakeSim()..state.heldPowerUp = PowerUpKind.feather,
      );
      expect(pressed(), hasLength(1));
      await tester.tapAt(const Offset(200, 300));
      await app.frames(3);
      expect(pressed(), isEmpty, reason: 'a throw is no button');
      final power = find.byType(PowerUpMark);
      var node = tester.getSemantics(power).id;
      await tester.tap(power);
      await app.frames(3);
      expect(pressed(), [node]);
      node = tester.getSemantics(pauseButton).id;
      await tester.tap(pauseButton);
      await tester.tap(pauseButton);
      await tester.pump();
      expect(pressed(), [node]);
      await tester.pump(PageGuard.time);
      await tester.pump();
      for (final label in [l10n.vibration, l10n.resume]) {
        node = tester.getSemantics(findLabel(label)).id;
        await tester.tap(findLabel(label));
        await tester.pump();
        expect(pressed(), [node], reason: label);
      }
      await tester.pump(const Duration(seconds: 3));
      expect(app.player.menuFiles, [_tap, _tap]);
    });
  });

  group('the Sound switch', () {
    testWidgets('of Settings is heard when it goes on, not off', (
      tester,
    ) async {
      final app = TestApp(tester);
      await app.launch();
      await tap(tester, l10n.settings);
      for (var i = 0; i < 2; i++) {
        take(app);
        await tap(tester, l10n.sound);
        await tap(tester, l10n.music);
        expect(take(app), isEmpty);
        expect(app.player.started, isFalse);
        await tap(tester, l10n.sound);
        expect(take(app), [_tap]);
        expect(app.player.started, isTrue);
      }
    });

    testWidgets('of Paused does the same', (tester) async {
      final app = await startRun(tester);
      await app.pause();
      await tester.tap(findLabel(l10n.sound));
      await tester.pump();
      await tester.tap(findLabel(l10n.music));
      await tester.pump();
      expect(take(app), isEmpty);
      await tester.tap(findLabel(l10n.sound));
      await tester.pump();
      expect(take(app), [_tap]);
    });

    testWidgets('also keeps a new record silent', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await tap(tester, l10n.settings);
      await tap(tester, l10n.sound);
      await back(tester);
      take(app);
      await app.play();
      await app.reachGameOver(50);
      expect(findLabel(l10n.newBestDepth), findsOneWidget);
      expect(app.player.played, isEmpty);
    });
  });

  group('a new record', () {
    testWidgets('sounds once, when Game over appears', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      take(app);
      app.sendEvents.last([runEnded(50)]);
      await tester.pump(GameFlow.endHold - const Duration(milliseconds: 1));
      expect(take(app), isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(findLabel(l10n.newBestDepth), findsOneWidget);
      expect(take(app), [_record]);
      await tester.pump(GameOverScreen.tapGuard);
      await tap(tester, l10n.settings);
      await back(tester);
      expect(findLabel(l10n.newBestDepth), findsOneWidget);
      expect(take(app), [_tap, _back]);
      await tester.pump(GameOverScreen.tapGuard);
    });

    testWidgets('needs a whole metre more than the best', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      await app.reachGameOver(50.2);
      expect(take(app), [_tap, _record]);
      for (final depth in [50.9, 20.0]) {
        await app.playAgain();
        await app.reachGameOver(depth);
        expect(take(app), [_tap], reason: '$depth');
      }
      await app.playAgain();
      await app.reachGameOver(51);
      expect(take(app), [_tap, _record]);
    });

    testWidgets('is not one if the run broke down', (tester) async {
      final app = await startRun(
        tester,
        () => FakeSim()..state.cameraDepth = 90,
      );
      app.renderer.onDrawFailed!();
      await tester.pump();
      await tester.pump();
      expect(find.byType(GameOverScreen), findsOneWidget);
      expect(take(app), isEmpty);
      await tester.pump(GameOverScreen.tapGuard);
    });

    testWidgets('sounds over the last crash, which plays out', (tester) async {
      final app = await startRun(
        tester,
        () => FakeSim((state) {
          if (state.step != 45) return const [];
          state.phase = RunPhase.ended;
          return [
            const Crashed(
              paneId: 1,
              type: PaneType.flat,
              ballsLost: 8,
              ballsLeft: 0,
            ),
            runEnded(20),
          ];
        }),
      );
      await app.frames(10);
      final stops = app.player.stops;
      app.musicPlayer.take();
      await tester.pump(GameFlow.endHold);
      await tester.pump();
      await tester.pump(GameOverScreen.tapGuard);
      expect(app.player.files, [startsWith('sfx_crash_'), _record]);
      expect(app.player.stops, stops, reason: 'neither is cut off');
      expect(
        app.musicPlayer.take().where((call) => call.startsWith('stop')),
        isEmpty,
        reason: 'the music goes on fading out',
      );
      expect(app.vibrator.felt, [Vibration.strong]);
    });

    testWidgets('ends when the next run starts, and the last crash does not', (
      tester,
    ) async {
      final app = await startRun(
        tester,
        () => FakeSim((state) {
          if (state.step != 45) return const [];
          state.phase = RunPhase.ended;
          return [runEnded(20)];
        }),
      );
      await app.frames(10);
      await tester.pump(GameFlow.endHold);
      await tester.pump();
      await tester.pump(GameOverScreen.tapGuard);
      expect(app.player.ended, isEmpty);
      final stops = app.player.stops;
      app.renderer = FakeRenderer();
      await app.startGame(l10n.playAgain);
      expect(app.sims, hasLength(2));
      expect(app.player.menuFiles, [_record, _tap]);
      expect(app.player.ended, [_record]);
      expect(app.player.stops, stops);
    });

    testWidgets('behind another app is not heard, also not later', (
      tester,
    ) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      take(app);
      app.sendEvents.last([runEnded(50)]);
      await tester.pump();
      app.leaveApp();
      await tester.pump(GameFlow.endHold);
      app.returnToApp();
      await tester.pump();
      await tester.pump(GameOverScreen.tapGuard);
      expect(findLabel(l10n.newBestDepth), findsOneWidget);
      expect(app.player.played, isEmpty);
    });
  });

  testWidgets('leaving the app ends a sound for good', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await tester.tap(findLabel(l10n.settings));
    expect(take(app), [_tap]);
    app.leaveApp();
    expect(app.player.started, isFalse);
    app.returnToApp();
    await tester.settle();
    expect(app.player.started, isTrue);
    expect(app.player.played, isEmpty);
  });

  testWidgets('without the files everything works', (tester) async {
    final app = TestApp(tester)
      ..player = FakePlayer(missing: {_tap, _back, _record});
    await app.launch();
    await tap(tester, l10n.settings);
    await back(tester);
    await app.play();
    await app.reachGameOver(50);
    expect(findLabel(l10n.newBestDepth), findsOneWidget);
    expect(app.player.played, isEmpty);
  });

  testWidgets('an error in a sound costs no press', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    app.player.fails = true;
    await tester.tap(findLabel(l10n.play));
    expect(tester.takeException(), isStateError);
    await tester.settle();
    app.player.fails = false;
    expect(app.sims, hasLength(1));
    expect(find.byType(PageGuard), findsNothing);
  });
}

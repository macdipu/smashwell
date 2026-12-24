import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/audio/sound_player.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/credits_screen.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/home_screen.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/settings_screen.dart';
import 'package:smashwell/app/screens/well_screen.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_sim.dart';
import 'harness.dart';

void main() {
  Settings saved(TestApp app) => SaveStore.open(app.folder).settings;

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.settle();
    await tester.tap(find.text(label));
    await tester.settle();
  }

  bool isOn(WidgetTester tester, String label) =>
      tester
          .getSemantics(find.text(label))
          .getSemanticsData()
          .flagsCollection
          .isToggled ==
      Tristate.isTrue;

  /// Loses balls to a crash in step 5, after a throw in step 2.
  GameSim crashSim() => FakeSim(
    (state) => switch (state.step) {
      2 => const [BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 29)],
      5 => const [
        Crashed(paneId: 1, type: PaneType.flat, ballsLost: 8, ballsLeft: 21),
      ],
      _ => const [],
    },
  );

  group('best depth', () {
    testWidgets('is not shown before the first run', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      expect(find.text(l10n.bestDepth), findsNothing);
      expect(find.text(l10n.play), findsOneWidget);
    });

    testWidgets('is the deepest run, and survives a restart', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      await app.reachGameOver(212.7);
      await app.playAgain();
      await app.reachGameOver(90);

      await app.launch();
      expect(find.text(l10n.bestDepth), findsOneWidget);
      expect(find.text(l10n.depthMetres(212)), findsOneWidget);
      await app.play();
      await app.reachGameOver(300);
      await app.launch();
      expect(find.text(l10n.depthMetres(300)), findsOneWidget);
    });

    testWidgets('does not come from a run that broke down', (tester) async {
      final app = TestApp(tester)
        ..makeSim = () => FakeSim()..state.cameraDepth = 500;
      await app.launch();
      await app.play();
      app.sendFailure();
      await tester.settle();
      await tester.pump(GameOverScreen.tapGuard);
      await app.launch();
      expect(find.text(l10n.bestDepth), findsNothing);
    });
  });

  testWidgets('every setting survives a restart', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await tap(tester, l10n.settings);
    expect(isOn(tester, l10n.sound), isTrue);
    expect(isOn(tester, l10n.vibration), isTrue);
    expect(isOn(tester, l10n.reducedMotion), isFalse);
    for (final label in [l10n.sound, l10n.vibration, l10n.reducedMotion]) {
      await tap(tester, label);
    }

    await app.launch();
    expect(app.feedback.soundOn, isFalse);
    expect(app.feedback.vibrationOn, isFalse);
    await tap(tester, l10n.settings);
    expect(isOn(tester, l10n.sound), isFalse);
    expect(isOn(tester, l10n.vibration), isFalse);
    expect(isOn(tester, l10n.reducedMotion), isTrue);

    await tap(tester, l10n.sound);
    expect(isOn(tester, l10n.sound), isTrue);
    expect(saved(app), (sound: true, vibration: false, reducedMotion: true));
  });

  for (final (label, sound, vibration, motion) in [
    (null, true, true, true),
    (l10n.sound, false, true, true),
    (l10n.vibration, true, false, true),
    (l10n.reducedMotion, true, true, false),
  ]) {
    testWidgets('a run after a tap on $label: sound $sound, vibration '
        '$vibration, shake $motion', (tester) async {
      final app = TestApp(tester)..makeSim = crashSim;
      await app.launchGame();
      if (label != null) {
        await tap(tester, l10n.settings);
        await tap(tester, label);
        await tester.tap(find.byType(BackArrowButton));
        await tester.settle();
      }
      await app.startGame(l10n.play);
      await app.frames(20);
      expect(app.sims.single.state.step, greaterThan(10));
      expect(app.player.files, hasLength(sound ? 2 : 0));
      expect(app.player.started, sound);
      expect(app.vibrator.felt, [if (vibration) Vibration.strong]);
      expect(app.renderer.tilt, motion ? greaterThan(0) : 0);
    });
  }

  testWidgets('sound that is off stays off when the app comes back', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await tap(tester, l10n.settings);
    await tap(tester, l10n.sound);
    expect(app.player.started, isFalse);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(app.player.started, isFalse);
  });

  testWidgets('reduced motion of the phone cannot be turned off here', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final app = TestApp(tester)..makeSim = crashSim;
    await app.launchGame();
    await tap(tester, l10n.settings);
    expect(find.text(l10n.reducedMotionByPhone), findsOneWidget);
    expect(isOn(tester, l10n.reducedMotion), isTrue);
    await tap(tester, l10n.reducedMotion);
    expect(isOn(tester, l10n.reducedMotion), isTrue);
    expect(saved(app).reducedMotion, isFalse);

    // The phone changes its mind while the screen is open.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();
    await tester.settle();
    expect(find.text(l10n.reducedMotionDetails), findsOneWidget);
    expect(isOn(tester, l10n.reducedMotion), isFalse);
  });

  testWidgets('the well moves behind Home, and slower with reduced motion', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    double travel() {
      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(MovingShaft),
          matching: find.byType(CustomPaint),
        ),
      );
      return (paint.painter! as ShaftPainter).travel!.value;
    }

    Future<double> inOneSecond() async {
      final before = travel();
      await app.frames(60);
      return travel() - before;
    }

    expect(await inOneSecond(), closeTo(MovingShaft.speed, 0.01));
    // Nothing jumps after a long frame.
    final before = travel();
    await tester.pump(const Duration(seconds: 3));
    expect(travel() - before, lessThan(0.02));

    await tap(tester, l10n.settings);
    await tap(tester, l10n.reducedMotion);
    await tester.tap(find.byType(BackArrowButton));
    await tester.settle();
    expect(await inOneSecond(), closeTo(MovingShaft.reducedSpeed, 0.01));
  });

  testWidgets('settings that cannot be saved still work, with a warning', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await tap(tester, l10n.settings);
    expect(find.text(l10n.settingsNotSaved), findsNothing);
    app.blockWrites();
    await tap(tester, l10n.sound);
    expect(find.text(l10n.settingsNotSaved), findsOneWidget);
    expect(app.feedback.soundOn, isFalse);
    app.unblockWrites();
    await tap(tester, l10n.vibration);
    expect(find.text(l10n.settingsNotSaved), findsNothing);
    expect(saved(app), (sound: false, vibration: false, reducedMotion: false));
  });

  testWidgets('changing settings leaves the replay counts alone', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.reachGameOver();
    await app.playAgain();
    await app.reachGameOver();
    await app.launch();
    await tap(tester, l10n.settings);
    await tap(tester, l10n.sound);
    await tester.tap(find.byType(BackArrowButton));
    await tester.settle();
    await app.openReplayCounts(l10n.appTitle);
    expect(find.text(l10n.playerCounts(1, 1, 0, 0)), findsOneWidget);
  });

  testWidgets('Android back goes from page to page, and only Home leaves the '
      'app', (tester) async {
    final calls = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        calls.add(call.method);
        return null;
      });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await tester.settle();
    }

    final app = TestApp(tester);
    await app.launch();
    await tap(tester, l10n.settings);
    await tap(tester, l10n.privacy);
    expect(find.text(l10n.privacyText), findsOneWidget);
    await back();
    expect(find.byType(PrivacyScreen), findsNothing);
    expect(find.byType(SettingsScreen), findsOneWidget);
    await back();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(calls, isNot(contains('SystemNavigator.pop')));
    await back();
    expect(calls, contains('SystemNavigator.pop'));
    expect(app.sims, isEmpty);
  });

  testWidgets('quick double taps open one page and start no run', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    Future<void> doubleTap(Offset place) async {
      await tester.tapAt(place);
      await tester.tapAt(place);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(place);
      await tester.settle();
    }

    await doubleTap(tester.getCenter(find.text(l10n.settings)));
    expect(find.byType(SettingsScreen), findsOneWidget);
    await doubleTap(tester.getCenter(find.text(l10n.privacy)));
    expect(find.byType(PrivacyScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.settle();
    expect(find.byType(PrivacyScreen), findsNothing);

    await doubleTap(tester.getCenter(find.byType(BackArrowButton)));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(app.sims, isEmpty);
  });

  testWidgets('Play and Settings in the same frame do one thing', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    final settings = tester.getCenter(find.text(l10n.settings));
    await tester.tap(find.text(l10n.play));
    await tester.tapAt(settings);
    await tester.settle();
    expect(app.sims, hasLength(1));
    expect(find.byType(SettingsScreen), findsNothing);
  });

  group('credits', () {
    setUp(() {
      LicenseRegistry.reset();
      LicenseRegistry.addLicense(
        () => Stream.fromIterable(const [
          LicenseEntryWithLineBreaks(['zebra', 'Alpha'], 'Shared words'),
          LicenseEntryWithLineBreaks(['zebra'], 'More words'),
        ]),
      );
    });
    tearDown(LicenseRegistry.reset);

    testWidgets('list each package once, with all its licences', (
      tester,
    ) async {
      final app = TestApp(tester);
      await app.launch();
      await tap(tester, l10n.settings);
      await tap(tester, l10n.credits);
      expect(find.text(l10n.creditsText), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Alpha')).dy,
        lessThan(tester.getTopLeft(find.text('zebra')).dy),
      );
      await tap(tester, 'zebra');
      expect(find.text('Shared words'), findsOneWidget);
      expect(find.text('More words'), findsOneWidget);
      await tester.tap(find.byType(BackArrowButton));
      await tester.settle();
      expect(find.byType(CreditsScreen), findsOneWidget);
    });

    testWidgets('show what was read if a licence fails', (tester) async {
      LicenseRegistry.addLicense(() => Stream.error(StateError('no licences')));
      final app = TestApp(tester);
      await app.launch();
      await tap(tester, l10n.settings);
      await tap(tester, l10n.credits);
      expect(tester.takeException(), isStateError);
      expect(find.text('Alpha'), findsOneWidget);
    });
  });

  for (final size in [const Size(320, 480), const Size(360, 780)]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('all fits at $size and font scale $scale', (tester) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = size
          ..padding = const FakeViewPadding(top: 24, bottom: 24)
          ..viewPadding = const FakeViewPadding(top: 24, bottom: 24);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final safe = Rect.fromLTRB(0, 24, size.width, size.height - 24);
        void expectInside(Finder finder) {
          expect(tester.takeException(), isNull);
          final rect = tester.getRect(finder);
          expect(safe.expandToInclude(rect), safe, reason: '$finder');
        }

        void expectTargets(Type type) {
          for (final target in find.byType(type).evaluate()) {
            expect(target.size!.height, greaterThanOrEqualTo(48));
            expect(target.size!.width, greaterThanOrEqualTo(48));
          }
        }

        final app = TestApp(tester);
        SaveStore.open(app.folder).runFinished(1234567);
        await app.launch();
        final onHome = [
          for (final label in [
            l10n.appTitle,
            l10n.bestDepth,
            l10n.depthMetres(1234567),
            l10n.play,
            l10n.settings,
          ])
            find.text(label),
        ];
        for (var i = 0; i < onHome.length; i++) {
          expectInside(onHome[i]);
          // The depth is beside its label.
          if (i == 0 || i == 2) continue;
          expect(
            tester.getRect(onHome[i]).top,
            greaterThanOrEqualTo(tester.getRect(onHome[i - 1]).bottom),
          );
        }
        expectTargets(FilledButton);
        expectTargets(TextButton);

        await tap(tester, l10n.settings);
        expectInside(find.text(l10n.settings));
        expectTargets(TextButton);
        expectTargets(InkWell);
        for (final label in [
          l10n.sound,
          l10n.vibration,
          l10n.reducedMotion,
          l10n.reducedMotionDetails,
          l10n.privacy,
          l10n.credits,
        ]) {
          await tester.ensureVisible(find.text(label));
          await tester.settle();
          expectInside(find.text(label));
        }
        await tap(tester, l10n.privacy);
        expectInside(find.text(l10n.privacy).last);
        await tester.binding.handlePopRoute();
        await tester.settle();
        await tap(tester, l10n.credits);
        expectInside(find.text(l10n.credits).last);
      });
    }
  }

  testWidgets('a screen reader hears each switch and the back arrow', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await tap(tester, l10n.settings);
    expect(
      tester.getSemantics(find.text(l10n.sound)),
      matchesSemantics(
        label: l10n.sound,
        hasToggledState: true,
        isToggled: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    expect(find.bySemanticsLabel(l10n.back), findsOneWidget);
  });
}

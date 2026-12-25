import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/audio/sound_player.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/credits_screen.dart';
import 'package:smashwell/app/screens/game_name.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/home_screen.dart';
import 'package:smashwell/app/screens/page_guard.dart';
import 'package:smashwell/app/screens/prepared_picture.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/settings_screen.dart';
import 'package:smashwell/app/screens/world_backdrop.dart';
import 'package:smashwell/app/screens/world_page.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_sim.dart';
import 'harness.dart';

void main() {
  // Otherwise a tap on nothing only prints a warning.
  setUpAll(() => WidgetController.hitTestWarningShouldBeFatal = true);
  tearDownAll(() => WidgetController.hitTestWarningShouldBeFatal = false);

  Settings saved(TestApp app) => SaveStore.open(app.folder).settings;

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(findLabel(label));
    await tester.settle();
    await tester.tap(findLabel(label));
    await tester.settle();
    // The page that may have opened takes taps from now on.
    await tester.pump(PageGuard.time);
  }

  bool isOn(WidgetTester tester, String label) =>
      tester
          .getSemantics(findLabel(label))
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

  testWidgets('a screen reader reads the title of a page as a header', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final app = TestApp(tester);
    await app.launch();
    for (final title in [l10n.settings, l10n.credits]) {
      await tap(tester, title);
      final page = find.byType(WorldPage).last;
      final node = tester.getSemantics(
        find.descendant(of: page, matching: findLabel(title)).first,
      );
      expect(node.label, title);
      expect(node.getSemanticsData().flagsCollection.isHeader, isTrue);
    }
    handle.dispose();
  });

  group('best depth', () {
    testWidgets('is not shown before the first run', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      expect(findLabel(l10n.bestDepth), findsNothing);
      expect(findLabel(l10n.play), findsOneWidget);
    });

    testWidgets('is the deepest run, and survives a restart', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      await app.reachGameOver(212.7);
      await app.playAgain();
      await app.reachGameOver(90);

      await app.launch();
      expect(findLabel(l10n.bestDepth), findsOneWidget);
      expect(findLabel(l10n.depthMetres(212)), findsOneWidget);
      await app.play();
      await app.reachGameOver(300);
      await app.launch();
      expect(findLabel(l10n.depthMetres(300)), findsOneWidget);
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
      expect(findLabel(l10n.bestDepth), findsNothing);
    });
  });

  testWidgets('switches tapped in the same frame all count', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await tap(tester, l10n.settings);
    for (final label in [
      l10n.music,
      l10n.sound,
      l10n.vibration,
      l10n.reducedMotion,
    ]) {
      await tester.tap(findLabel(label));
    }
    await tester.pump();
    expect(saved(app), (
      music: false,
      sound: false,
      vibration: false,
      reducedMotion: true,
    ));
  });

  testWidgets('music loads on Home, after the well is prepared', (
    tester,
  ) async {
    final app = TestApp(tester)..preparing = Completer();
    await app.launch();
    expect(app.musicPlayer.take(), isEmpty);
    app.preparing!.complete();
    await tester.pump();
    expect(app.musicPlayer.take(), ['load music_w01']);
  });

  testWidgets('every setting survives a restart', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await tap(tester, l10n.settings);
    expect(isOn(tester, l10n.music), isTrue);
    expect(isOn(tester, l10n.sound), isTrue);
    expect(isOn(tester, l10n.vibration), isTrue);
    expect(isOn(tester, l10n.reducedMotion), isFalse);
    for (final label in [
      l10n.music,
      l10n.sound,
      l10n.vibration,
      l10n.reducedMotion,
    ]) {
      await tap(tester, label);
    }

    await app.launch();
    expect(app.music.on, isFalse);
    expect(app.feedback.soundOn, isFalse);
    expect(app.feedback.vibrationOn, isFalse);
    await tap(tester, l10n.settings);
    expect(isOn(tester, l10n.music), isFalse);
    expect(isOn(tester, l10n.sound), isFalse);
    expect(isOn(tester, l10n.vibration), isFalse);
    expect(isOn(tester, l10n.reducedMotion), isTrue);

    await tap(tester, l10n.sound);
    expect(isOn(tester, l10n.sound), isTrue);
    expect(saved(app), (
      music: false,
      sound: true,
      vibration: false,
      reducedMotion: true,
    ));
  });

  for (final (label, music, sound, vibration, motion) in [
    (null, true, true, true, true),
    (l10n.music, false, true, true, true),
    (l10n.sound, true, false, true, true),
    (l10n.vibration, true, true, false, true),
    (l10n.reducedMotion, true, true, true, false),
  ]) {
    testWidgets(
      'a run after a tap on $label: music $music, sound $sound, vibration '
      '$vibration, shake $motion',
      (tester) async {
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
        expect(app.musicPlayer.playing, music ? 'music_w01' : isNull);
        expect(app.player.runFiles, hasLength(sound ? 2 : 0));
        expect(app.player.started, sound);
        expect(app.vibrator.felt, [if (vibration) Vibration.strong]);
        expect(app.renderer.tilt, motion ? greaterThan(0) : 0);
      },
    );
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

  group('reduced motion of the phone', () {
    void phoneAsks(WidgetTester tester, {required bool still}) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: still);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
    }

    for (final still in [true, false]) {
      testWidgets('$still: a crash shakes the well: ${!still}', (tester) async {
        phoneAsks(tester, still: still);
        final app = TestApp(tester)..makeSim = crashSim;
        await app.launchGame();
        expect(saved(app).reducedMotion, isFalse);
        await app.startGame(l10n.play);
        await app.frames(20);
        expect(app.sims.single.state.step, greaterThan(10));
        expect(app.renderer.tilt, still ? 0 : greaterThan(0));
      });
    }

    for (final chosen in [true, false]) {
      testWidgets('fixes the switch when the player chose $chosen', (
        tester,
      ) async {
        phoneAsks(tester, still: true);
        final app = TestApp(tester);
        SaveStore.open(app.folder)
            .changeSettings((now) => now.copyWith(reducedMotion: chosen));
        await app.launch();
        await tap(tester, l10n.settings);
        expect(findLabel(l10n.reducedMotionByPhone), findsOneWidget);
        await tap(tester, l10n.reducedMotion);
        expect(saved(app).reducedMotion, chosen);
        final heard = tester
            .getSemantics(findLabel(l10n.reducedMotion))
            .getSemanticsData();
        expect(heard.flagsCollection.isToggled, Tristate.isTrue);
        expect(heard.flagsCollection.isEnabled, Tristate.isFalse);
        expect(heard.hasAction(SemanticsAction.tap), isFalse);

        // The phone changes its mind while the screen is open.
        phoneAsks(tester, still: false);
        await tester.settle();
        expect(findLabel(l10n.reducedMotionDetails), findsOneWidget);
        expect(isOn(tester, l10n.reducedMotion), chosen);
        await tap(tester, l10n.reducedMotion);
        expect(saved(app).reducedMotion, !chosen);
      });
    }
  });

  testWidgets('the world moves slowly behind Home, and not with reduced '
      'motion', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    double moved() =>
        tester.state<WorldBackdropState>(findMovingWorld()).time.value;
    Future<double> inOneSecond() async {
      final before = moved();
      await app.frames(60);
      return moved() - before;
    }

    expect(await inOneSecond(), closeTo(1, 0.05));
    // Nothing jumps after a long frame.
    final before = moved();
    await tester.pump(const Duration(seconds: 3));
    expect(moved() - before, lessThan(0.1));

    await tap(tester, l10n.settings);
    await tap(tester, l10n.reducedMotion);
    await tester.tap(find.byType(BackArrowButton));
    await tester.settle();
    expect(await inOneSecond(), 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('the picture of the world moves by at most 12 dp', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    final places = [
      find.byWidgetPredicate(
        (widget) =>
            widget is PreparedPicture && widget.painter is SketchPainter,
      ),
      find
          .descendant(
            of: findMovingWorld(),
            matching: find.byType(PreparedPicture),
          )
          .last,
    ];
    for (final place in places) {
      final seen = <Offset>[];
      for (var i = 0; i < WorldBackdrop.period * 25; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        seen.add(tester.getTopLeft(place));
      }
      final middle = tester.getTopLeft(findMovingWorld());
      expect(middle, Offset.zero);
      final xs = seen.map((it) => it.dx);
      final most = xs.reduce(math.max) - xs.reduce(math.min);
      expect(most, inInclusiveRange(4, 24));
    }
  });

  testWidgets(
    'nothing but the points and the light on the name is painted again '
    'on Home',
    (tester) async {
      final app = TestApp(tester);
      SaveStore.open(app.folder).runFinished(247, world: 1);
      await app.launch();
      Set<RenderObject> inside(Finder finder) {
        final found = <RenderObject>{};
        void add(RenderObject object) {
          found.add(object);
          object.visitChildren(add);
        }

        add(tester.renderObject(finder));
        return found;
      }

      final still = {
        ...inside(find.byType(MainButton)),
        ...inside(find.byType(QuietButton)),
        ...inside(findLabel(l10n.bestDepth)),
        // Pictures only move.
        for (final picture
            in find
                .descendant(
                  of: findMovingWorld(),
                  matching: find.byType(PreparedPicture),
                )
                .evaluate())
          ...inside(find.byWidget(picture.widget)),
      };
      final name = inside(find.byType(GameName));
      final painted = <RenderObject>[];
      var frames = 0;
      var lit = 0;
      debugOnProfilePaint = painted.add;
      try {
        // One whole round of the light.
        const frame = Duration(milliseconds: 16);
        for (var t = Duration.zero; t < GameName.shineEvery; t += frame) {
          painted.clear();
          await tester.pump(frame);
          expect(painted, isNotEmpty);
          expect(painted.where(still.contains), isEmpty);
          frames++;
          if (painted.any(name.contains)) lit++;
        }
        // It is seen, but only for a short part of the round.
        expect(lit, inInclusiveRange(20, frames ~/ 4));
      } finally {
        debugOnProfilePaint = null;
      }
    },
  );

  for (final size in const [Size(360, 640), Size(360, 780), Size(320, 480)]) {
    testWidgets('the best depth is large enough to read at $size', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = size
        ..padding = const FakeViewPadding(top: 24, bottom: 24);
      addTearDown(tester.view.reset);
      final app = TestApp(tester);
      SaveStore.open(app.folder).runFinished(247, world: 1);
      await app.launch();
      final label = findLabel(l10n.bestDepth);
      // How much smaller it is drawn than its style says.
      final scale = tester.getRect(label).height / tester.getSize(label).height;
      final written = tester.widget<Text>(label).style!.fontSize!;
      expect(written * scale, greaterThanOrEqualTo(16));
      // The name keeps its width all the same.
      expect(
        tester.getSize(find.byType(GameName)).width,
        closeTo(size.width * 0.8, 0.01),
      );
    });
  }

  testWidgets('settings that cannot be saved still work, with a warning', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await tap(tester, l10n.settings);
    expect(findLabel(l10n.settingsNotSaved), findsNothing);
    app.blockWrites();
    await tap(tester, l10n.sound);
    expect(findLabel(l10n.settingsNotSaved), findsOneWidget);
    expect(app.feedback.soundOn, isFalse);
    app.unblockWrites();
    await tap(tester, l10n.vibration);
    expect(findLabel(l10n.settingsNotSaved), findsNothing);
    expect(saved(app), (
      music: true,
      sound: false,
      vibration: false,
      reducedMotion: false,
    ));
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
    expect(findLabel(l10n.playerCounts(1, 1, 0, 0)), findsOneWidget);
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
    expect(findLabel(l10n.privacyText), findsOneWidget);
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

  /// Taps [place] [times] times, with [gap] milliseconds between two taps. The
  /// new page is drawn right after the first tap, unless the gap is 0.
  Future<void> tapQuickly(
    WidgetTester tester,
    Offset place,
    int gap, {
    int times = 2,
  }) async {
    for (var i = 0; i < times; i++) {
      if (i > 0 && gap > 0) {
        await tester.pump();
        await tester.pump(Duration(milliseconds: gap));
      }
      await tester.tapAt(place);
    }
    await tester.settle();
  }

  for (final size in const [
    Size(320, 480),
    Size(320, 568),
    Size(360, 640),
    Size(360, 780),
  ]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('quick taps do one thing at $size and font scale $scale', (
        tester,
      ) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = size;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final app = TestApp(tester);
        await app.launch();
        final before = saved(app);
        // Those behind another page too.
        Finder anywhere(Type page) => find.byType(page, skipOffstage: false);
        for (final (gap, times) in [
          (0, 2),
          (40, 2),
          (100, 2),
          (150, 2),
          (200, 2),
          (250, 2),
          (250, 4),
        ]) {
          final reason = '$times taps, $gap ms apart';
          Future<void> quickly(Finder target) async {
            await tapQuickly(
              tester,
              tester.getCenter(target),
              gap,
              times: times,
            );
          }

          await quickly(findLabel(l10n.settings));
          expect(anywhere(SettingsScreen), findsOneWidget, reason: reason);
          expect(anywhere(PrivacyScreen), findsNothing, reason: reason);
          expect(anywhere(CreditsScreen), findsNothing, reason: reason);
          expect(saved(app), before, reason: reason);
          await tester.pump(PageGuard.time);

          for (final (label, page) in [
            (l10n.privacy, PrivacyScreen),
            (l10n.credits, CreditsScreen),
          ]) {
            await tester.ensureVisible(findLabel(label));
            await tester.settle();
            await quickly(findLabel(label));
            expect(anywhere(page), findsOneWidget, reason: reason);
            await tester.pump(PageGuard.time);
            await quickly(find.byType(BackArrowButton));
            expect(anywhere(page), findsNothing, reason: reason);
            expect(find.byType(SettingsScreen), findsOneWidget, reason: reason);
            await tester.pump(PageGuard.time);
          }

          await quickly(find.byType(BackArrowButton));
          expect(find.byType(HomeScreen), findsOneWidget, reason: reason);
          expect(saved(app), before, reason: reason);
          await tester.pump(PageGuard.time);
        }
        expect(app.sims, isEmpty);

        // Nor does a second tap where the buttons of Home are.
        for (final label in [l10n.play, l10n.settings]) {
          final place = tester.getCenter(findLabel(label));
          await tap(tester, l10n.settings);
          await tester.tap(find.byType(BackArrowButton));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tapAt(place);
          await tester.settle();
          expect(find.byType(HomeScreen), findsOneWidget, reason: label);
          await tester.pump(PageGuard.time);
        }
        expect(app.sims, isEmpty);
        await app.play();
        expect(app.sims, hasLength(1));
      });
    }
  }

  testWidgets('a tap a moment after a page opens works, and then quick taps '
      'do too', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await tester.tap(findLabel(l10n.settings));
    await tester.pump();
    await tester.pump(PageGuard.time);
    for (var taps = 1; taps <= 5; taps++) {
      await tester.tap(findLabel(l10n.sound));
      await tester.pump(const Duration(milliseconds: 60));
      expect(saved(app).sound, taps.isEven);
    }
    await tester.settle();
  });

  testWidgets('a screen reader can tap at once', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await tester.tap(findLabel(l10n.settings));
    await tester.pump();
    tester.semantics.tap(find.semantics.byLabel(l10n.sound));
    await tester.settle();
    expect(saved(app).sound, isFalse);
  });

  testWidgets('a quick tap after the replay counts close starts no run', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    final play = tester.getCenter(findLabel(l10n.play));
    await app.openReplayCounts(l10n.appTitle);
    await tester.tap(findLabel(l10n.close));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tapAt(play);
    await tester.settle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(app.sims, isEmpty);
    await tester.pump(PageGuard.time);
    await app.play();
    expect(app.sims, hasLength(1));
  });

  testWidgets('the world moves on Home only', (tester) async {
    final app = TestApp(tester);
    final moving = findMovingWorld(skipOffstage: false);
    void expectStill() {
      expect(moving, findsNothing);
      expect(tester.binding.hasScheduledFrame, isFalse);
    }

    await app.launch();
    expect(moving, findsOneWidget);
    await tap(tester, l10n.settings);
    expectStill();
    await tap(tester, l10n.privacy);
    expectStill();
    await tester.tap(find.byType(BackArrowButton));
    await tester.settle();
    await tester.pump(PageGuard.time);
    await tap(tester, l10n.credits);
    expectStill();
    await tester.tap(find.byType(BackArrowButton));
    await tester.settle();
    await tester.pump(PageGuard.time);
    await tester.tap(find.byType(BackArrowButton));
    await tester.settle();
    expect(moving, findsOneWidget);

    await app.play();
    expectStill();
    await app.reachGameOver();
    expectStill();
  });

  testWidgets('Play and Settings in the same frame do one thing', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    final settings = tester.getCenter(findLabel(l10n.settings));
    await tester.tap(findLabel(l10n.play));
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
      expect(findLabel(l10n.creditsText), findsOneWidget);
      expect(
        tester.getTopLeft(findLabel('Alpha')).dy,
        lessThan(tester.getTopLeft(findLabel('zebra')).dy),
      );
      await tap(tester, 'zebra');
      expect(findLabel('Shared words'), findsOneWidget);
      expect(findLabel('More words'), findsOneWidget);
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
      expect(findLabel('Alpha'), findsOneWidget);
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
        SaveStore.open(app.folder).runFinished(1234567, world: 1);
        await app.launch();
        final onHome = [
          for (final label in [
            l10n.appTitle,
            l10n.bestDepth,
            l10n.depthMetres(1234567),
            l10n.play,
            l10n.settings,
          ])
            findLabel(label),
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
        expectInside(findLabel(l10n.settings));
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
          await tester.ensureVisible(findLabel(label));
          await tester.settle();
          expectInside(findLabel(label));
        }
        await tap(tester, l10n.privacy);
        expect(find.byType(PrivacyScreen), findsOneWidget);
        expectInside(findLabel(l10n.privacy));
        await tester.binding.handlePopRoute();
        await tester.settle();
        await tester.pump(PageGuard.time);
        await tap(tester, l10n.credits);
        expect(find.byType(CreditsScreen), findsOneWidget);
        expectInside(findLabel(l10n.credits));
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
      tester.getSemantics(findLabel(l10n.sound)),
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

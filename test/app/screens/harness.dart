import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/analytics/analytics_sink.dart';
import 'package:smashwell/app/analytics/run_analytics.dart';
import 'package:smashwell/app/app.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/audio/music_service.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/game_flow.dart';
import 'package:smashwell/app/screens/game_name.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/owner_hold.dart';
import 'package:smashwell/app/screens/page_guard.dart';
import 'package:smashwell/app/screens/playing_screen.dart';
import 'package:smashwell/app/screens/playing_view.dart';
import 'package:smashwell/app/screens/run_counters.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/world_backdrop.dart';
import 'package:smashwell/l10n/app_localizations_en.dart';
import 'package:smashwell/render/well/well_view.dart';
import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_renderer.dart';
import '../audio/fakes.dart' show FakeMusic, FakePlayer, FakeVibrator;

final l10n = AppLocalizationsEn();

Balance loadBalance() =>
    Balance.parse(File('assets/config/balance.json').readAsStringSync());

RunEnded runEnded([double depth = 110, int world = 1, int room = 1]) =>
    RunEnded(depth: depth, world: world, room: room, steps: 1800);

/// The text [label] as it is written or, for a title in capitals, as it is
/// read aloud. Also a prepared number, or the drawn name of the game.
Finder findLabel(String label) => find.byWidgetPredicate(
  (widget) => switch (widget) {
    Text(:final data, :final semanticsLabel) =>
      data == label || semanticsLabel == label,
    PreparedText(:final text) => text == label,
    GameName() => label == l10n.appTitle,
    _ => false,
  },
  description: 'label "$label"',
);

/// The part of the pause button that is seen.
final Finder pauseButton = find.descendant(
  of: find.byType(PauseButton),
  matching: find.byType(RoundButton),
);

/// The world of Home, which moves.
Finder findMovingWorld({bool skipOffstage = true}) => find.byWidgetPredicate(
  (widget) => widget is WorldBackdrop && widget.moving,
  description: 'moving world',
  skipOffstage: skipOffstage,
);

extension Settle on WidgetTester {
  /// Waits for short animations. Not `pumpAndSettle`, which never comes back
  /// while the world moves on the Home screen. Fails if anything else goes on
  /// moving.
  Future<void> settle() async {
    // Home takes no touches for its first 0.4 s, also while nothing moves.
    bool goOn() =>
        binding.hasScheduledFrame || findMovingWorld().evaluate().isNotEmpty;
    for (var i = 0; i == 0 || i < 5 && goOn(); i++) {
      await pump(const Duration(milliseconds: 100));
    }
    final mayMove =
        findMovingWorld().evaluate().isNotEmpty ||
        find.byType(WellView).evaluate().isNotEmpty;
    if (!mayMove) {
      expect(binding.hasScheduledFrame, isFalse, reason: 'must stand still');
    }
  }
}

/// The app with a playing view that does nothing by itself. Tests send its
/// events.
class TestApp {
  TestApp(this.tester) {
    folder = Directory.systemTemp.createTempSync('smashwell_app');
    addTearDown(() => folder.deleteSync(recursive: true));
  }

  final WidgetTester tester;
  late final Directory folder;

  /// Every run made, oldest first, and the callback its view was given.
  final sims = <GameSim>[];
  final sendEvents = <void Function(List<GameEvent>)>[];

  /// Makes the runs, if set. The scripted run is used otherwise.
  GameSim Function()? makeSim;

  /// The seed of all runs.
  int? seed;

  /// Says that the current run broke down.
  late void Function() sendFailure;

  /// The renderer of [launchGame].
  FakeRenderer renderer = FakeRenderer();

  /// What [launchGame] plays its sounds and vibrations with.
  FakePlayer player = FakePlayer();
  final vibrator = FakeVibrator();
  FakeMusic musicPlayer = FakeMusic();

  /// Runs can start when this is complete, if set.
  Completer<void>? levels;

  /// The well is prepared when this is complete, if set.
  Completer<void>? preparing;

  /// What the running app has, from the last start.
  late FeedbackService feedback;
  late MusicService music;
  late RunAnalytics analytics;

  /// Takes the events of [launchGame].
  AnalyticsSink sink = const AnalyticsOff();

  File get saveFile => File('${folder.path}/save.json');

  /// Puts a folder where the new save file goes, so writing fails.
  void blockWrites() => Directory('${saveFile.path}.new').createSync();
  void unblockWrites() => Directory('${saveFile.path}.new').deleteSync();

  /// What the save file holds, read as a restarted app would.
  List<int> get savedReplays => [
    for (final player in SaveStore.open(folder).players) player.replays,
  ];
  List<int> get savedReopened => [
    for (final player in SaveStore.open(folder).players) player.reopened,
  ];

  List<int> get savedBroken => [
    for (final player in SaveStore.open(folder).players) player.broken,
  ];

  /// What [launchGame] writes to the phone's log.
  final logLines = <String>[];

  /// Starts the app as a new process would, from the saved file.
  Future<void> launch({
    PlayingViewBuilder? buildView,
    Map<Sfx, int> soundFiles = shippedFiles,
  }) async {
    await tester.pumpWidget(const SizedBox());
    feedback = FeedbackService(
      player: player,
      vibrator: vibrator,
      lowBalls: loadBalance().lowBalls,
      files: soundFiles,
    );
    addTearDown(feedback.dispose);
    await feedback.preload();
    // A new process has nothing loaded.
    musicPlayer = FakeMusic(missing: musicPlayer.missing)
      ..loading = musicPlayer.loading;
    final balance = loadBalance();
    music = MusicService(player: musicPlayer, worlds: balance.worldCount);
    addTearDown(music.dispose);
    final save = SaveStore.open(folder);
    analytics = RunAnalytics(sink: sink, countRun: save.addRun)
      ..phoneModel = 'Test 1';
    await tester.pumpWidget(
      App(
        save: save,
        feedback: feedback,
        music: music,
        newSim: () {
          GameSim make() {
            sims.add(makeSim?.call() ?? ScriptedGameSim(balance));
            return sims.last;
          }

          return levels == null ? make() : levels!.future.then((_) => make());
        },
        seedOf: (_) => seed,
        buildPlayingView:
            buildView ??
            (sim, onEvents, onFailed) {
              if (sendEvents.length < sims.length) sendEvents.add(onEvents);
              sendFailure = onFailed;
              return const Placeholder();
            },
        prepareWell: () => preparing?.future ?? Future.value(),
      ),
    );
    await tester.settle();
  }

  /// Starts the app with the game's own view. Only the drawing is not real.
  Future<void> launchGame({
    void Function(List<GameEvent>)? alsoOnEvents,
    Map<Sfx, int> soundFiles = shippedFiles,
  }) async {
    // A file cached in one test never arrives in the next one.
    rootBundle.clear();
    await launch(
      soundFiles: soundFiles,
      buildView: (sim, onEvents, onFailed) => PlayingView(
        sim: sim,
        seed: seed ?? 0,
        name: 'test',
        lowBalls: loadBalance().lowBalls,
        streakLevels: loadBalance().streakLevels,
        feedback: feedback,
        music: music,
        analytics: analytics,
        renderer: renderer,
        writeLog: logLines.add,
        onEvents: (events) {
          alsoOnEvents?.call(events);
          onEvents(events);
        },
        onFailed: onFailed,
      ),
    );
    // The log of a run writes its line some time after the run.
    addTearDown(() => tester.pump(const Duration(seconds: 2)));
  }

  /// Taps [button] and waits until the run is on the screen.
  Future<void> startGame(String button) async {
    await tester.tap(findLabel(button));
    await tester.pump();
    // Reads files.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }

  Future<void> frames(int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
  }

  Future<void> play() async {
    await tester.tap(findLabel(l10n.play));
    await tester.settle();
  }

  /// Ends the run and waits until game over is there.
  Future<void> endRun([double depth = 110, int world = 1, int room = 1]) async {
    sendEvents.last([runEnded(depth, world, room)]);
    await tester.pump(GameFlow.endHold);
    await tester.pump();
  }

  /// Ends the run and waits until Play again can be tapped.
  Future<void> reachGameOver([
    double depth = 110,
    int world = 1,
    int room = 1,
  ]) async {
    await endRun(depth, world, room);
    await tester.pump(GameOverScreen.tapGuard);
    await tester.settle();
  }

  Future<void> playAgain() async {
    await tester.pump(GameOverScreen.quietTime);
    await tester.tap(findLabel(l10n.playAgain));
    await tester.settle();
  }

  Future<void> openReplayCounts(String title) async {
    await tester.pump(GameOverScreen.quietTime);
    await hold(title, OwnerHold.time);
  }

  Future<void> hold(String label, Duration time) async {
    final finger = await tester.startGesture(
      tester.getCenter(findLabel(label)),
    );
    await tester.pump(time);
    await finger.up();
    await tester.settle();
  }

  /// Taps the pause button and waits until the panel takes touches.
  Future<void> pause() async {
    await tester.tap(pauseButton);
    await tester.pump();
    await tester.pump(PageGuard.time);
    await tester.pump();
  }

  /// The player leaves the app and comes back.
  void leaveApp() => tester.binding
    ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
    ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
    ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
  void returnToApp() => tester.binding
    ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
    ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
    ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

  /// In the open replay counts.
  Future<void> startNextPlayer(int player) async {
    await tester.tap(findLabel(l10n.nextPlayer));
    await tester.settle();
    await tester.tap(findLabel(l10n.startPlayer(player)));
    await tester.settle();
  }
}

/// A 320 x 568 phone with a cut-out and a gesture bar.
const phoneSafeArea = Rect.fromLTRB(0, 40, 320, 544);

void useSmallPhone(WidgetTester tester, double fontScale) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(320, 568)
    ..padding = const FakeViewPadding(top: 40, bottom: 24)
    ..viewPadding = const FakeViewPadding(top: 40, bottom: 24);
  tester.platformDispatcher.textScaleFactorTestValue = fontScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

void expectFits(WidgetTester tester, Iterable<String> labels) {
  expect(tester.takeException(), isNull);
  for (final label in labels) {
    final rect = tester.getRect(findLabel(label));
    expect(phoneSafeArea.expandToInclude(rect), phoneSafeArea, reason: label);
  }
}

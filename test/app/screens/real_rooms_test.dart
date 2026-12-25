// The app with the real rules and rooms. Only the drawing and the sound output
// are not real.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/home_screen.dart';
import 'package:smashwell/app/screens/run_counters.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/settings_screen.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_renderer.dart';
import '../../render/well/fake_sim.dart';
import '../analytics/recording_sink.dart';
import '../runs/game_levels.dart';
import 'harness.dart';

void main() {
  int lookOf(WidgetTester tester, Type screen) =>
      LookScope.of(tester.element(find.byType(screen))).world;

  testWidgets('a run falls from world 1 into world 2, ends there, and Play '
      'again starts at the top', (tester) async {
    const plenty = 1000000;

    /// Up to just above the border, without a throw.
    GameSim upToBorder(int startBalls) {
      final runs = gameRuns(gameBalance(startBalls: startBalls), firstSeed: 3);
      final sim = runs.start() as GameSim;
      while (sim.state.cameraDepth < 718) {
        sim.step();
      }
      return sim;
    }

    final lost = plenty - upToBorder(plenty).state.ballCount;
    final sink = RecordingSink();
    final app = TestApp(tester)
      ..sink = sink
      // The first crash in world 2 ends the run.
      ..makeSim = () => upToBorder(lost + 1);
    await app.launchGame();
    await app.startGame(l10n.play);
    expect(lookOf(tester, RunCounters), 1);
    await app.frames(5);
    expect(app.musicPlayer.playing, 'music_w01');

    await app.frames(60);
    expect(app.sims.single.state.world, 2);
    expect(lookOf(tester, RunCounters), 2);
    expect(app.musicPlayer.playing, 'music_w02');
    expect(
      [for (final event in sink.events) event['event']],
      ['run_start', 'room_end'],
    );
    expect(sink.events.last, containsPair('world', 1));
    expect(sink.events.last, containsPair('room', 6));

    var frames = 0;
    while (find.byType(GameOverScreen).evaluate().isEmpty) {
      await app.frames(1);
      expect(++frames, lessThan(1800));
    }
    final depth = app.sims.single.state.cameraDepth;
    expect(depth, inInclusiveRange(720, 858));
    expect(lookOf(tester, GameOverScreen), 2);
    expect(findLabel(l10n.worldName('w2')), findsOneWidget);
    expect(sink.events.last['event'], 'run_end');
    expect(sink.events.last, containsPair('world', 2));
    expect(sink.events.last, containsPair('room', 1));
    expect(sink.events.last, containsPair('depth', depth));
    final save = SaveStore.open(app.folder);
    expect(save.worldReached, 2);
    expect(save.bestDepth, depth);

    await tester.pump(GameOverScreen.tapGuard);
    final next = gameRuns(gameBalance(), firstSeed: 4);
    app
      ..renderer = FakeRenderer()
      ..makeSim = () => next.start() as GameSim;
    await app.startGame(l10n.playAgain);
    await app.frames(5);
    expect(app.sims.last.state.world, 1);
    expect(lookOf(tester, RunCounters), 1);
    expect(app.musicPlayer.playing, 'music_w01');

    await app.pause();
    await tester.tap(findLabel(l10n.home));
    await tester.settle();
    expect(lookOf(tester, HomeScreen), 2, reason: 'the world reached');
  });

  testWidgets('Play waits for the rooms, and starts one run', (tester) async {
    final app = TestApp(tester)..levels = Completer();
    await app.launchGame();
    for (var tap = 0; tap < 3; tap++) {
      await app.startGame(l10n.play);
    }
    expect(find.byType(HomeScreen), findsOneWidget);
    app.levels!.complete();
    await tester.pump();
    await tester.pump();
    expect(find.byType(RunCounters), findsOneWidget);
    expect(app.sims, hasLength(1));
  });

  testWidgets('a run that comes too late does not open over Settings', (
    tester,
  ) async {
    final app = TestApp(tester)..levels = Completer();
    await app.launchGame();
    await tester.tap(findLabel(l10n.play));
    await tester.tap(findLabel(l10n.settings));
    await tester.settle();
    app.levels!.complete();
    await tester.settle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    // And Play works again.
    await tester.binding.handlePopRoute();
    await tester.settle();
    await tester.tap(findLabel(l10n.play));
    await tester.pump();
    await tester.pump();
    expect(find.byType(RunCounters), findsOneWidget);
  });

  testWidgets('a run from a later world does not count for the best depth', (
    tester,
  ) async {
    final app = TestApp(tester)..makeSim = () => FakeSim()..state.world = 2;
    await app.launch();
    await app.play();
    await app.reachGameOver(300, 3);
    expect(findLabel(l10n.newBestDepth), findsNothing);
    final save = SaveStore.open(app.folder);
    expect(save.bestDepth, 0);
    expect(save.worldReached, 3);
  });
}

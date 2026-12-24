import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/run_counters.dart';

import '../../render/well/fake_sim.dart';
import 'harness.dart';

void main() {
  for (final scale in [1.0, 1.3]) {
    group('on a small phone at font scale $scale,', () {
      testWidgets('start fits', (tester) async {
        useSmallPhone(tester, scale);
        final app = TestApp(tester);
        await app.launch();
        expectFits(tester, [l10n.appTitle, l10n.play]);
        expect(
          tester.getSize(find.byType(FilledButton)).height,
          greaterThanOrEqualTo(48),
        );
      });

      testWidgets('the counters of a run fit at the top', (tester) async {
        useSmallPhone(tester, scale);
        final app = TestApp(tester);
        await app.launchGame();
        await app.startGame(l10n.play);
        final panel = tester.getRect(find.byType(RunCounters));
        expect(panel.center.dx, closeTo(160, 0.5));
        final count = tester.getRect(
          findLabel(l10n.ballCount(loadBalance().startBalls)),
        );
        expect(count.bottom, lessThan(568 / 4));
        expectFits(tester, [
          l10n.depthMetres(0),
          l10n.ballCount(loadBalance().startBalls),
        ]);
      });

      testWidgets('game over fits, even with a very deep run', (tester) async {
        useSmallPhone(tester, scale);
        final app = TestApp(tester);
        await app.launch();
        await app.play();
        await app.reachGameOver(1234567);
        expectFits(tester, [
          l10n.gameOver,
          l10n.newBestDepth,
          l10n.depthMetres(1234567),
          l10n.playAgain,
        ]);
        final button = tester.getSize(find.byType(FilledButton));
        expect(button.height, greaterThanOrEqualTo(48));
        expect(button.width, greaterThanOrEqualTo(200));
      });

      testWidgets('the replay counts fit and scroll', (tester) async {
        useSmallPhone(tester, scale);
        final app = TestApp(tester);
        await app.launch();
        for (var player = 2; player <= 20; player++) {
          await app.openReplayCounts(l10n.appTitle);
          await app.startNextPlayer(player);
        }
        await app.openReplayCounts(l10n.appTitle);
        // The current player is in view without scrolling.
        expectFits(tester, [
          l10n.replayCountsTitle,
          l10n.playerCounts(20, 0, 0, 0),
          l10n.nextPlayer,
          l10n.close,
        ]);
        await tester.scrollUntilVisible(
          findLabel(l10n.playerCounts(1, 0, 0, 0)),
          100,
          scrollable: find.byType(Scrollable).last,
        );
        expectFits(tester, [l10n.playerCounts(1, 0, 0, 0)]);
        for (final button in [
          ...find.byType(TextButton).evaluate(),
          ...find.byType(FilledButton).evaluate(),
        ]) {
          expect(button.size!.height, greaterThanOrEqualTo(48));
        }

        await tester.tap(findLabel(l10n.nextPlayer));
        await tester.settle();
        expectFits(tester, [
          l10n.startPlayerTitle(21),
          l10n.startPlayerDetails(20),
          l10n.startPlayer(21),
          l10n.cancel,
        ]);
      });
    });
  }

  for (final (depth, shown) in [
    (110.0, 110),
    (109.99999999999999, 110),
    (109.99, 109),
    (110.99, 110),
    (0.4, 0),
  ]) {
    testWidgets('a depth of $depth shows $shown', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      await app.reachGameOver(depth);
      expect(findLabel(l10n.depthMetres(shown)), findsOneWidget);
    });
  }

  testWidgets('game over says if the depth is a new best, in whole metres', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    for (final (depth, isNew, best) in [
      (0.6, false, null),
      (110.2, true, null),
      // Deeper, but the player would see the same number.
      (110.8, false, 110),
      (90.0, false, 110),
      (212.0, true, null),
    ]) {
      await app.reachGameOver(depth);
      final reason = 'after $depth m';
      expect(
        findLabel(l10n.newBestDepth),
        isNew ? findsOneWidget : findsNothing,
        reason: reason,
      );
      expect(
        find.textContaining(l10n.bestDepth),
        best == null ? findsNothing : findsOneWidget,
        reason: reason,
      );
      if (best != null) {
        expect(findLabel(l10n.bestDepthIs(best)), findsOneWidget);
      }
      await app.playAgain();
    }
  });

  testWidgets('no best depth is claimed when the save could not be read', (
    tester,
  ) async {
    final app = TestApp(tester);
    // A folder in its place exists, but cannot be read as a file.
    Directory(app.saveFile.path).createSync();
    await app.launch();
    await app.play();
    await app.reachGameOver(110);
    expect(findLabel(l10n.newBestDepth), findsNothing);
    expect(find.textContaining(l10n.bestDepth), findsNothing);
    await app.playAgain();
    await app.reachGameOver(90);
    expect(find.textContaining(l10n.bestDepth), findsNothing);
  });

  testWidgets('a run that broke down is never a new best', (tester) async {
    final app = TestApp(tester)
      ..makeSim = () => FakeSim()..state.cameraDepth = 500;
    await app.launch();
    await app.play();
    await app.reachGameOver(110);
    await app.playAgain();
    app.sendFailure();
    await tester.settle();
    expect(findLabel(l10n.depthMetres(500)), findsOneWidget);
    expect(findLabel(l10n.newBestDepth), findsNothing);
    expect(findLabel(l10n.bestDepthIs(110)), findsOneWidget);
    await tester.pump(GameOverScreen.tapGuard);
  });

  testWidgets('the next player starts from 0 with an uncounted first run', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.reachGameOver();
    await app.playAgain();
    await app.reachGameOver();

    await app.openReplayCounts(l10n.gameOver);
    expect(findLabel(l10n.playerCounts(1, 1, 0, 0)), findsOneWidget);
    await app.startNextPlayer(2);
    expect(app.savedReplays, [1, 0]);

    await app.play();
    expect(app.savedReplays, [1, 0]);
    await app.reachGameOver();
    await app.playAgain();
    expect(app.savedReplays, [1, 1]);
  });

  testWidgets('Next player asks first, and Cancel changes nothing', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await app.openReplayCounts(l10n.appTitle);
    await tester.tap(findLabel(l10n.nextPlayer));
    await tester.settle();
    expect(findLabel('Start player 2?'), findsOneWidget);
    await tester.tap(findLabel(l10n.cancel));
    await tester.settle();
    expect(findLabel(l10n.replayCountsTitle), findsOneWidget);
    expect(app.savedReplays, [0]);
  });

  testWidgets('double taps in Next player add one player', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await app.openReplayCounts(l10n.appTitle);
    for (final label in [l10n.nextPlayer, l10n.startPlayer(2)]) {
      await tester.tap(findLabel(label));
      await tester.tap(findLabel(label), warnIfMissed: false);
      await tester.settle();
    }
    expect(findLabel(l10n.play), findsOneWidget);
    expect(app.savedReplays, [0, 0]);
  });

  testWidgets('if Next player cannot be saved, the list stays and warns', (
    tester,
  ) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.reachGameOver();
    await app.openReplayCounts(l10n.gameOver);
    app.blockWrites();
    await app.startNextPlayer(2);
    expect(findLabel(l10n.countNotSaved), findsOneWidget);
    expect(findLabel(l10n.playerCounts(1, 0, 0, 0)), findsOneWidget);
    expect(findLabel(l10n.playerCounts(2, 0, 0, 0)), findsNothing);

    app.unblockWrites();
    await app.startNextPlayer(2);
    expect(findLabel(l10n.play), findsOneWidget);
    expect(app.savedReplays, [0, 0]);
  });

  testWidgets('only a hold of 3 seconds opens the replay counts', (
    tester,
  ) async {
    final app = TestApp(tester);
    final list = findLabel(l10n.replayCountsTitle);
    await app.launch();
    await app.hold(l10n.appTitle, const Duration(milliseconds: 2900));
    expect(list, findsNothing);

    await app.play();
    await app.endRun();
    // Too early after the run, however long it is held.
    await app.hold(l10n.gameOver, const Duration(seconds: 5));
    expect(list, findsNothing);
    await tester.pump(GameOverScreen.quietTime);
    await app.hold(l10n.gameOver, const Duration(milliseconds: 2900));
    expect(list, findsNothing);

    // A real finger is never quite still.
    await tester.pump(GameOverScreen.quietTime);
    final finger = await tester.startGesture(
      tester.getCenter(findLabel(l10n.gameOver)),
    );
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await finger.moveBy(Offset(i.isEven ? 1 : -1, 0));
    }
    await finger.up();
    await tester.settle();
    expect(list, findsOneWidget);
  });

  testWidgets('the replay counts say when the save cannot be read', (
    tester,
  ) async {
    useSmallPhone(tester, 1.3);
    final app = TestApp(tester);
    // A folder in its place exists, but cannot be read as a file.
    Directory(app.saveFile.path).createSync();
    await app.launch();
    await app.openReplayCounts(l10n.appTitle);
    expect(findLabel(l10n.saveUnreadable), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing the replay counts changes nothing', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.reachGameOver();
    await app.openReplayCounts(l10n.gameOver);
    expect(findLabel(l10n.countsLost), findsNothing);
    expect(findLabel(l10n.countNotSaved), findsNothing);
    await tester.tap(findLabel(l10n.close));
    await tester.settle();
    expect(findLabel(l10n.gameOver), findsOneWidget);
    expect(app.savedReplays, [0]);
  });

  testWidgets('the replay counts say when a save was damaged or failed', (
    tester,
  ) async {
    useSmallPhone(tester, 1.3);
    final app = TestApp(tester);
    app.saveFile.writeAsStringSync('{"vers');
    await app.launch();
    await app.play();
    await app.reachGameOver();
    app.blockWrites();
    await app.playAgain();
    await app.reachGameOver();
    await app.openReplayCounts(l10n.gameOver);
    // The current player is in view without scrolling, above the warnings.
    final current = findLabel(l10n.playerCounts(1, 1, 0, 0));
    expect(
      tester
          .getRect(find.byType(Scrollable).last)
          .contains(tester.getRect(current).bottomRight),
      isTrue,
    );
    expect(
      tester.getRect(current).bottom,
      lessThanOrEqualTo(tester.getRect(findLabel(l10n.countsLost)).top),
    );
    expect(findLabel(l10n.countsLost), findsOneWidget);
    expect(findLabel(l10n.countNotSaved), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

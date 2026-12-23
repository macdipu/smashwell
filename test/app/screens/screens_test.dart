import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/sim_stand_in.dart';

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

      testWidgets('the stand-in for the game fits', (tester) async {
        useSmallPhone(tester, scale);
        final app = TestApp(tester);
        await app.launch(buildView: SimStandIn.new);
        await tester.tap(find.text(l10n.play));
        await tester.pump();
        expectFits(tester, [
          l10n.depthMetres(0),
          l10n.ballsLeft(loadBalance().startBalls),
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
        for (var player = 1; player < 20; player++) {
          await app.openReplayCounts(l10n.appTitle);
          await tester.tap(find.text(l10n.nextPlayer));
          await tester.pumpAndSettle();
        }
        await app.openReplayCounts(l10n.appTitle);
        // The current player is in view without scrolling.
        expectFits(tester, [
          l10n.replayCountsTitle,
          l10n.playerReplays(20, 0),
          l10n.nextPlayer,
          l10n.close,
        ]);
        await tester.scrollUntilVisible(
          find.text(l10n.playerReplays(1, 0)),
          100,
          scrollable: find.byType(Scrollable).last,
        );
        expectFits(tester, [l10n.playerReplays(1, 0)]);
        for (final button in find.byType(TextButton).evaluate()) {
          expect(button.size!.height, greaterThanOrEqualTo(48));
        }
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
      expect(find.text(l10n.depthMetres(shown)), findsOneWidget);
    });
  }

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
    expect(find.text(l10n.playerReplays(1, 1)), findsOneWidget);
    await tester.tap(find.text(l10n.nextPlayer));
    await tester.pumpAndSettle();
    expect(app.savedReplays, [1, 0]);

    await app.play();
    expect(app.savedReplays, [1, 0]);
    await app.reachGameOver();
    await app.playAgain();
    expect(app.savedReplays, [1, 1]);
  });

  testWidgets('a double tap on Next player adds one player', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await app.openReplayCounts(l10n.appTitle);
    await tester.tap(find.text(l10n.nextPlayer));
    await tester.tap(find.text(l10n.nextPlayer), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text(l10n.play), findsOneWidget);
    expect(app.savedReplays, [0, 0]);
  });

  testWidgets('closing the replay counts changes nothing', (tester) async {
    final app = TestApp(tester);
    await app.launch();
    await app.play();
    await app.reachGameOver();
    await app.openReplayCounts(l10n.gameOver);
    expect(find.text(l10n.countsLost), findsNothing);
    expect(find.text(l10n.countNotSaved), findsNothing);
    await tester.tap(find.text(l10n.close));
    await tester.pumpAndSettle();
    expect(find.text(l10n.gameOver), findsOneWidget);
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
    expect(find.text(l10n.playerReplays(1, 1)), findsOneWidget);
    expect(find.text(l10n.countsLost), findsOneWidget);
    expect(find.text(l10n.countNotSaved), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

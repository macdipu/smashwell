import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/run_counters.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/settings_screen.dart';
import 'package:smashwell/app/screens/world_backdrop.dart';

import '../oklch.dart';
import 'harness.dart';

void main() {
  /// The look that the shown screen really uses.
  int worldOf(WidgetTester tester, Finder screen) => LookScope.of(
    tester.element(
      find.descendant(of: screen, matching: find.byType(WorldBackdrop)),
    ),
  ).world;

  test('an unknown world and Endless have the look of the last one', () {
    expect(ScreenLook.of(24).world, 24);
    expect(ScreenLook.of(0).world, 24);
    expect(ScreenLook.of(25).world, 24);
    expect(ScreenLook.of(3), same(ScreenLook.of(3)));
  });

  test('every text has a contrast of 4.5:1 on its fill, with pure white '
      'behind', () {
    const white = Color(0xFFFFFFFF);
    for (var world = 1; world <= ScreenLook.worldCount; world++) {
      final look = ScreenLook.of(world);
      final onScreens = Color.alphaBlend(look.screenFill, white);
      final inPlay = Color.alphaBlend(look.playFill, white);
      final pressed = Color.alphaBlend(
        mainButtonPainter(look, {WidgetState.pressed}).fill,
        white,
      );
      for (final (name, text, fill) in [
        ('text', look.text, onScreens),
        ('number', look.number, onScreens),
        ('new best', look.secondLine, onScreens),
        ('count', look.text, inPlay),
        ('depth', look.number, inPlay),
        ('low count', ScreenLook.low, inPlay),
        ('pressed button', look.text, pressed),
        ('dialog', look.text, look.fill),
        // The mark on a switch, which is not a text.
        ('switch', look.line, look.fill),
      ]) {
        expect(
          contrast(text, fill),
          greaterThanOrEqualTo(4.5),
          reason: 'world $world, $name',
        );
      }
    }
  });

  test('the pictures of Home that are listed are those that exist', () {
    final folder = Directory(ScreenLook.homePictureFolder);
    final files = folder.existsSync()
        ? [
            for (final file in folder.listSync())
              '${ScreenLook.homePictureFolder}${file.uri.pathSegments.last}',
          ]
        : <String>[];
    expect(
      files,
      unorderedEquals([
        for (final world in ScreenLook.worldsWithHomePicture)
          ScreenLook.homePicturePath(world),
      ]),
    );
    expect(ScreenLook.homePicturePath(7), 'assets/home/w07_home_01.webp');
  });

  group('world reached', () {
    testWidgets('is world 1 before the first run', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      expect(worldOf(tester, find.byType(Scaffold)), 1);
    });

    testWidgets('gives its look to game over, and to Home and Settings after '
        'a restart', (tester) async {
      final app = TestApp(tester);
      await app.launch();
      await app.play();
      await app.reachGameOver(500, 5);
      expect(worldOf(tester, find.byType(GameOverScreen)), 5);
      expect(findLabel('Ember Core'), findsOneWidget);

      await app.launch();
      expect(worldOf(tester, find.byType(Scaffold)), 5);
      await tester.tap(findLabel(l10n.settings));
      await tester.settle();
      expect(worldOf(tester, find.byType(SettingsScreen)), 5);
      await tester.pump(const Duration(milliseconds: 400));
      // Its pages are routes of their own.
      await tester.tap(findLabel(l10n.privacy));
      await tester.settle();
      expect(worldOf(tester, find.byType(PrivacyScreen)), 5);

      // A later run that ends earlier.
      await app.launch();
      await app.play();
      await app.reachGameOver(90, 2);
      expect(worldOf(tester, find.byType(GameOverScreen)), 2);
      await app.launch();
      expect(worldOf(tester, find.byType(Scaffold)), 2);
    });

    testWidgets('does not come from a run that broke down', (tester) async {
      final app = TestApp(tester);
      SaveStore.open(app.folder).runFinished(300, world: 3);
      await app.launch();
      await app.play();
      app.sendFailure();
      await tester.settle();
      // It ended in world 1, and game over says so.
      expect(worldOf(tester, find.byType(GameOverScreen)), 1);
      await tester.pump(GameOverScreen.tapGuard);
      expect(SaveStore.open(app.folder).worldReached, 3);
      await app.launch();
      expect(worldOf(tester, find.byType(Scaffold)), 3);
    });

    testWidgets('the counters follow the run and not the save', (tester) async {
      final app = TestApp(tester);
      SaveStore.open(app.folder).runFinished(300, world: 3);
      await app.launchGame();
      await app.startGame(l10n.play);
      final look = LookScope.of(tester.element(find.byType(DrawnBall)));
      expect(find.byType(RunCounters), findsOneWidget);
      expect(look.world, app.sims.single.state.world);
      expect(look.world, 1);
    });
  });
}

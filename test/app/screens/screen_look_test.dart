import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/playing_screen.dart';
import 'package:smashwell/app/screens/run_counters.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/settings_screen.dart';
import 'package:smashwell/app/screens/world_backdrop.dart';
import 'package:smashwell/render/open_world/endless_world.dart';
import 'package:smashwell/render/open_world/open_colours.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_renderer.dart';
import '../../render/well/fake_sim.dart';
import '../oklch.dart';
import 'harness.dart';

void main() {
  /// The look that the shown screen really uses.
  ScreenLook lookOf(WidgetTester tester, Finder screen) => LookScope.of(
    tester.element(
      find.descendant(of: screen, matching: find.byType(WorldBackdrop)),
    ),
  );
  int worldOf(WidgetTester tester, Finder screen) =>
      lookOf(tester, screen).world;

  test('an unknown world and room of Endless have the look of the last '
      'world', () {
    expect(ScreenLook.of(24).world, 24);
    expect(ScreenLook.of(0).world, 24);
    expect(ScreenLook.of(25).world, 24);
    expect(ScreenLook.of(3), same(ScreenLook.of(3)));
  });

  test('a room of Endless has the colours of its world and the letters of its '
      'kit', () {
    for (var room = 1; room <= 24; room++) {
      final own = EndlessWorld.of(5, room);
      final look = ScreenLook.of(0, endless: (seed: 5, room: room));
      expect(ScreenLook.of(0, endless: (seed: 5, room: room)), same(look));
      expect(look.world, own.kits.kit);
      expect(look.light, own.colours.light);
      expect(look.haze, own.colours.haze);
      expect(look.homePicture, isNull);
      expect(look.button.outline, ScreenLook.of(own.kits.kit).button.outline);
    }
    expect(
      {
        for (var room = 1; room <= 24; room++)
          ScreenLook.of(0, endless: (seed: 5, room: room)).fill,
      }.length,
      greaterThan(20),
    );
  });

  test('its colours are made as those of the designed worlds are', () {
    // With the colours of a designed world, all come out as looks.py wrote
    // them.
    for (var world = 1; world <= ScreenLook.worldCount; world++) {
      final data = ScreenLook.of(world);
      final made = ScreenLook.madeFrom(OpenColours.of(world), kit: world);
      expect(
        [
          made.fill,
          made.line,
          made.quietLine,
          made.secondLine,
          made.text,
          made.number,
        ],
        [
          data.fill,
          data.line,
          data.quietLine,
          data.secondLine,
          data.text,
          data.number,
        ],
        reason: 'world $world',
      );
    }
  });

  test('every text has a contrast of 4.5:1 on its fill, with pure white '
      'behind', () {
    const white = Color(0xFFFFFFFF);
    final looks = [
      for (var world = 1; world <= ScreenLook.worldCount; world++)
        ('world $world', ScreenLook.of(world)),
      for (var seed = 0; seed < 500; seed++)
        for (var room = 1; room <= 2; room++)
          (
            'seed $seed, room $room',
            ScreenLook.of(0, endless: (seed: seed, room: room)),
          ),
    ];
    for (final (where, look) in looks) {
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
          reason: '$where, $name',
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

    testWidgets('of Endless has the look of its room, also after a restart', (
      tester,
    ) async {
      final app = TestApp(tester)..seed = 9;
      await app.launch();
      await app.play();
      await app.reachGameOver(9000, 0, 3);
      final look = ScreenLook.of(0, endless: (seed: 9, room: 3));
      expect(look, isNot(same(ScreenLook.of(24))));
      expect(lookOf(tester, find.byType(GameOverScreen)), same(look));
      expect(findLabel('Lagoon Veils'), findsOneWidget);
      expect(findLabel('Endless'), findsNothing);
      await app.launch();
      expect(lookOf(tester, find.byType(Scaffold)), same(look));

      // Without a seed nobody knows the room.
      app.seed = null;
      await app.launch();
      await app.play();
      await app.reachGameOver(9000, 0, 3);
      expect(worldOf(tester, find.byType(GameOverScreen)), 24);
      expect(findLabel('Endless'), findsOneWidget);

      // Nor in a designed world, which has its own name.
      app.seed = 9;
      await app.launch();
      await app.play();
      await app.reachGameOver(500, 5, 3);
      expect(findLabel('Ember Core'), findsOneWidget);
    });

    testWidgets('of Endless has the look of its room after a run that broke '
        'down', (tester) async {
      final app = TestApp(tester)
        ..seed = 9
        ..makeSim = () => FakeSim()
          ..state.world = 0
          ..state.room = 3;
      await app.launch();
      await app.play();
      app.sendFailure();
      await tester.settle();
      expect(
        lookOf(tester, find.byType(GameOverScreen)),
        same(ScreenLook.of(0, endless: (seed: 9, room: 3))),
      );
      expect(findLabel('Lagoon Veils'), findsOneWidget);
      await tester.pump(GameOverScreen.tapGuard);
    });

    testWidgets('the scene and the counters of a run have its seed', (
      tester,
    ) async {
      final fogs = <Color>{};
      for (final seed in [9, 10]) {
        final app = TestApp(tester)
          ..seed = seed
          ..renderer = FakeRenderer()
          ..makeSim = () => FakeSim()
            ..state.world = 0
            ..state.ballCount = 20;
        await app.launchGame();
        await app.startGame(l10n.play);
        await app.frames(2);
        final look = ScreenLook.of(0, endless: (seed: seed, room: 1));
        final counters = find.byType(RunCounters);
        expect(tester.widget<RunCounters>(counters).seed, seed);
        expect(
          LookScope.of(tester.element(find.byType(DrawnBall))),
          same(look),
        );
        final fog = app.renderer.fog!;
        expect(fog, EndlessWorld.of(seed, 1).walls.fog);
        fogs.add(fog);
      }
      expect(fogs, hasLength(2));
    });

    testWidgets('changes with each room of Endless, also when paused', (
      tester,
    ) async {
      final app = TestApp(tester)..seed = 9;
      await app.launch();
      await app.play();
      ScreenLook now() =>
          LookScope.of(tester.element(find.byType(PauseButton)));
      for (var room = 1; room <= 3; room++) {
        app.sendEvents.last([
          if (room == 1) const WorldEntered(world: 0),
          RoomEntered(world: 0, room: room),
        ]);
        await tester.pump();
        expect(now(), same(ScreenLook.of(0, endless: (seed: 9, room: room))));
      }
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

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/home_screen.dart';
import 'package:smashwell/app/screens/paused_panel.dart';
import 'package:smashwell/app/screens/playing_screen.dart';
import 'package:smashwell/app/screens/power_up_button.dart';
import 'package:smashwell/app/screens/run_counters.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/settings_screen.dart';
import 'package:smashwell/app/screens/world_backdrop.dart';
import 'package:smashwell/l10n/app_localizations.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_sim.dart';

/// The parts of the app that take the look of a world.
enum WorldScreen {
  home,
  counters,
  countersLow,
  settings,
  gameOver,
  newBest,

  /// With a streak and a Feather to use.
  held,

  /// With a Feather that works, at the highest streak.
  active,

  /// The same, with a third of its time left.
  activeLate,
  paused,
  countdown,
}

const Key worldScreenKey = ValueKey('screen');

/// Fern Ice and Lagoon Lanterns. No name of an endless world is wider than the
/// second.
const EndlessRoom endlessWithShortName = (seed: 23, room: 1);
const EndlessRoom endlessWithLongestName = (seed: 1036, room: 3);

/// Shows [screen] alone, in [look]. [behind] is what the running game has
/// behind the counters. It is the world if this is null. [endless] is the room
/// that game over names, if it is not a designed world.
Future<void> showWorldScreen(
  WidgetTester tester,
  WorldScreen screen,
  ScreenLook look, {
  Color? behind,
  EndlessRoom? endless,
}) async {
  /// As in PlayingScreen and PlayingView, with [above] on top.
  Widget run(FakeState state, [List<Widget> above = const []]) => Scaffold(
    body: Stack(
      fit: StackFit.expand,
      children: [
        if (behind == null)
          const WorldBackdrop()
        else
          ColoredBox(color: behind),
        RunCounters(
          seed: 0,
          state: state
            ..world = look.world
            ..cameraDepth = 412,
          lowBalls: 5,
          streakLevels: const [8, 16, 24],
        ),
        PowerUpButton(state: state, onUse: () {}),
        ...above,
      ],
    ),
  );
  Widget counters(int balls) => run(FakeState()..ballCount = balls);
  FakeState streak(int gems, int level) => FakeState()
    ..ballCount = 27
    ..streak = gems
    ..streakLevel = level
    ..ballsPerThrow = level + 1;
  final active = streak(24, 3)
    ..activePowerUp = PowerUpKind.feather
    ..activePowerUpStepsLeft = 300;
  final pause = PauseButton(onPressed: () {});
  Widget gameOver({required bool newBest}) => GameOverScreen(
    depth: 1284,
    bestDepth: newBest ? 1284 : 2310,
    newBest: newBest,
    world: endless == null ? look.world : 0,
    endless: endless,
    onPlayAgain: () {},
    onHome: () {},
    onOpenSettings: () {},
    onShowReplayCounts: () {},
  );
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(brightness: Brightness.dark),
      builder: (context, child) => LookScope(look: look, child: child!),
      home: RepaintBoundary(
        key: worldScreenKey,
        child: switch (screen) {
          WorldScreen.home => HomeScreen(
            bestDepth: 1284,
            onPlay: () {},
            onOpenSettings: () {},
            onShowReplayCounts: () {},
          ),
          WorldScreen.counters => counters(27),
          WorldScreen.countersLow => counters(4),
          WorldScreen.settings => SettingsScreen(
            settings: (
              music: true,
              sound: true,
              vibration: false,
              reducedMotion: false,
            ),
            motionReducedByPhone: false,
            notSaved: false,
            onChanged: (_) {},
            onClose: () {},
          ),
          WorldScreen.gameOver => gameOver(newBest: false),
          WorldScreen.newBest => gameOver(newBest: true),
          WorldScreen.held => run(
            streak(13, 1)..heldPowerUp = PowerUpKind.feather,
            [pause],
          ),
          WorldScreen.active || WorldScreen.activeLate => run(active, [pause]),
          WorldScreen.paused => run(
            streak(5, 0)..heldPowerUp = PowerUpKind.feather,
            [
              PausedPanel(
                settings: (
                  music: true,
                  sound: true,
                  vibration: false,
                  reducedMotion: false,
                ),
                onSettingsChanged: (_) {},
                onResume: () {},
                onRestart: () {},
                onHome: () {},
              ),
            ],
          ),
          WorldScreen.countdown => run(streak(5, 0), [
            pause,
            const ResumeCountdown(seconds: 3),
          ]),
        },
      ),
    ),
  );
  if (screen == WorldScreen.activeLate) {
    // The button must have seen the full time first.
    await tester.pump();
    active.activePowerUpStepsLeft = 100;
  }
  // Until Play again looks ready.
  await tester.pump(GameOverScreen.tapGuard);
  await tester.pump(const Duration(milliseconds: 200));
}

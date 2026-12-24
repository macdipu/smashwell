import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/home_screen.dart';
import 'package:smashwell/app/screens/run_counters.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/settings_screen.dart';
import 'package:smashwell/app/screens/world_backdrop.dart';
import 'package:smashwell/l10n/app_localizations.dart';

import '../../render/well/fake_sim.dart';

/// The parts of the app that take the look of a world.
enum WorldScreen { home, counters, countersLow, settings, gameOver, newBest }

const Key worldScreenKey = ValueKey('screen');

/// Shows [screen] alone, in [look]. [behind] is what the running game has
/// behind the counters. It is the world if this is null.
Future<void> showWorldScreen(
  WidgetTester tester,
  WorldScreen screen,
  ScreenLook look, {
  Color? behind,
}) async {
  Widget counters(int balls) => Stack(
    fit: StackFit.expand,
    children: [
      if (behind == null) const WorldBackdrop() else ColoredBox(color: behind),
      RunCounters(
        state: FakeState()
          ..world = look.world
          ..ballCount = balls
          ..cameraDepth = 412,
        lowBalls: 5,
      ),
    ],
  );
  Widget gameOver({required bool newBest}) => GameOverScreen(
    depth: 1284,
    bestDepth: newBest ? 1284 : 2310,
    newBest: newBest,
    world: look.world,
    onPlayAgain: () {},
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
            settings: (sound: true, vibration: false, reducedMotion: false),
            motionReducedByPhone: false,
            notSaved: false,
            onChanged: (_) {},
            onClose: () {},
          ),
          WorldScreen.gameOver => gameOver(newBest: false),
          WorldScreen.newBest => gameOver(newBest: true),
        },
      ),
    ),
  );
  // Until Play again looks ready.
  await tester.pump(GameOverScreen.tapGuard);
  await tester.pump(const Duration(milliseconds: 200));
}

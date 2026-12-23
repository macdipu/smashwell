import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/app.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/playing_screen.dart';
import 'package:smashwell/l10n/app_localizations_en.dart';
import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';

final l10n = AppLocalizationsEn();

Balance loadBalance() =>
    Balance.parse(File('assets/config/balance.json').readAsStringSync());

RunEnded runEnded([double depth = 110]) =>
    RunEnded(depth: depth, world: 1, room: 1, steps: 1800);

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

  File get saveFile => File('${folder.path}/save.json');

  /// Puts a folder where the new save file goes, so writing fails.
  void blockWrites() => Directory('${saveFile.path}.new').createSync();

  /// What the save file holds, read as a restarted app would.
  List<int> get savedReplays => SaveStore.open(folder).replaysByPlayer;

  /// Starts the app as a new process would, from the saved file.
  Future<void> launch({PlayingViewBuilder? buildView}) async {
    await tester.pumpWidget(const SizedBox());
    final balance = loadBalance();
    await tester.pumpWidget(
      App(
        save: SaveStore.open(folder),
        newSim: () {
          sims.add(ScriptedGameSim(balance));
          return sims.last;
        },
        buildPlayingView:
            buildView ??
            (sim, onEvents) {
              if (sendEvents.length < sims.length) sendEvents.add(onEvents);
              return const Placeholder();
            },
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> play() async {
    await tester.tap(find.text(l10n.play));
    await tester.pumpAndSettle();
  }

  Future<void> endRun([double depth = 110]) async {
    sendEvents.last([runEnded(depth)]);
    await tester.pump();
  }

  /// Ends the run and waits until Play again can be tapped.
  Future<void> reachGameOver([double depth = 110]) async {
    await endRun(depth);
    await tester.pump(GameOverScreen.tapGuard);
    await tester.pumpAndSettle();
  }

  Future<void> playAgain() async {
    await tester.tap(find.text(l10n.playAgain));
    await tester.pumpAndSettle();
  }

  Future<void> openReplayCounts(String title) async {
    await tester.longPress(find.text(title));
    await tester.pumpAndSettle();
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
    final rect = tester.getRect(find.text(label));
    expect(phoneSafeArea.expandToInclude(rect), phoneSafeArea, reason: label);
  }
}

// The names of endless worlds at game over, in the font of the phone.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/render/open_world/endless_data.dart';
import 'package:smashwell/render/open_world/endless_world.dart';

import '../fonts.dart';
import 'harness.dart' show findLabel, l10n;
import 'world_screens.dart';

String _nameOf(EndlessRoom endless) {
  final world = EndlessWorld.of(endless.seed, endless.room);
  return l10n.endlessWorldName(world.lightName, 'w${world.kits.kit}');
}

void main() {
  setUpAll(loadRoboto);

  Future<void> show(
    WidgetTester tester,
    EndlessRoom endless, {
    required bool newBest,
  }) => showWorldScreen(
    tester,
    newBest ? WorldScreen.newBest : WorldScreen.gameOver,
    ScreenLook.of(0, endless: endless),
    endless: endless,
  );

  testWidgets('no name is wider than the longest one of the tests', (
    tester,
  ) async {
    await show(tester, endlessWithLongestName, newBest: false);
    final longest = _nameOf(endlessWithLongestName);
    final style = tester.widget<Text>(find.text(longest)).style!;
    double widthOf(String name) {
      final painter = TextPainter(
        text: TextSpan(text: name, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    final names = [
      for (final light in EndlessData.lightNames)
        for (var kit = 1; kit <= EndlessData.worldCount; kit++)
          l10n.endlessWorldName(light, 'w$kit'),
    ]..sort((a, b) => widthOf(b).compareTo(widthOf(a)));
    expect(longest, 'Lagoon Lanterns');
    expect(names.first, longest);
    expect(widthOf(names.last), lessThan(widthOf(longest) * 0.6));
  });

  for (final size in const [Size(320, 480), Size(360, 780)]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      for (final newBest in [false, true]) {
        testWidgets('the longest name fits at $size and font scale $scale'
            '${newBest ? ' with a new best depth' : ''}', (tester) async {
          tester.view
            ..devicePixelRatio = 1
            ..physicalSize = size
            ..padding = const FakeViewPadding(top: 28, bottom: 24)
            ..viewPadding = const FakeViewPadding(top: 28, bottom: 24);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearAllTestValues);
          await show(tester, endlessWithLongestName, newBest: newBest);
          expect(tester.takeException(), isNull);
          final name = findLabel(_nameOf(endlessWithLongestName));
          final text = tester.getRect(name);
          final panel = tester.getRect(find.byType(DarkPanel));
          final safe = Rect.fromLTRB(0, 28, size.width, size.height - 24);
          expect(panel.deflate(8).expandToInclude(text), panel.deflate(8));
          expect(safe.expandToInclude(panel), safe);
          // On one line, and as large as its style and the panel allow.
          final shrunk = text.height / tester.getSize(name).height;
          final read = 22 * scale * shrunk;
          expect(read, greaterThanOrEqualTo(16));
          expect(tester.getSize(name).height, lessThan(22 * scale * 1.5));
        });
      }
    }
  }

  testWidgets('a screen reader reads the name once, as it is written', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    for (final newBest in [false, true]) {
      await show(tester, endlessWithShortName, newBest: newBest);
      expect(find.bySemanticsLabel(RegExp('Fern Ice')), findsOneWidget);
      expect(find.semantics.byLabel('Fern Ice'), findsOne);
    }
    semantics.dispose();
  });
}

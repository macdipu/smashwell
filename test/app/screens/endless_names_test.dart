// The names of endless worlds at game over, in the font of the phone.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/render/open_world/colour_maths.dart';
import 'package:smashwell/render/open_world/endless_data.dart';
import 'package:smashwell/render/open_world/endless_world.dart';
import 'package:smashwell/render/open_world/open_colours.dart';

import '../fonts.dart';
import '../oklch.dart' show contrast;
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
    ScreenLook? look,
  }) => showWorldScreen(
    tester,
    newBest ? WorldScreen.newBest : WorldScreen.gameOver,
    look ?? ScreenLook.of(0, endless: endless),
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

  // The least size that the name is drawn at, in dp, as measured. The smallest
  // case is 320x480 with kit w24, as in the designed world 24: its button is
  // high, so the whole panel gets smaller. With larger text the button gets
  // wider instead, and the panel has more room.
  for (final (size, leasts) in [
    (const Size(320, 480), {1.0: 12.3, 1.3: 20.0, 2.0: 15.5}),
    (const Size(360, 780), {1.0: 22.0, 1.3: 28.5, 2.0: 38.1}),
  ]) {
    for (final MapEntry(key: scale, value: least) in leasts.entries) {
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
          // The main button is that of the kit, and a high one leaves less
          // room for the panel. The first 24 rooms have all kits.
          final sizes = <int, double>{};
          for (var room = 1; room <= EndlessData.worldCount; room++) {
            final look = ScreenLook.of(0, endless: (seed: 1, room: room));
            await show(
              tester,
              endlessWithLongestName,
              newBest: newBest,
              look: look,
            );
            final reason = 'kit ${look.world}';
            expect(tester.takeException(), isNull, reason: reason);
            final name = findLabel(_nameOf(endlessWithLongestName));
            final text = tester.getRect(name);
            final panel = tester.getRect(find.byType(DarkPanel));
            final inside = panel.deflate(8);
            final safe = Rect.fromLTRB(0, 28, size.width, size.height - 24);
            expect(inside.expandToInclude(text), inside, reason: reason);
            expect(safe.expandToInclude(panel), safe, reason: reason);
            // On one line.
            final height = tester.getSize(name).height;
            expect(height, lessThan(22 * scale * 1.5), reason: reason);
            // How large it is drawn.
            sizes[look.world] = 22 * scale * text.height / height;
          }
          expect(sizes, hasLength(EndlessData.worldCount));
          final smallest = sizes.entries.reduce(
            (a, b) => b.value < a.value ? b : a,
          );
          expect(
            smallest.value,
            greaterThanOrEqualTo(least),
            reason: 'kit ${smallest.key}',
          );
        });
      }
    }
  }

  testWidgets('the name has the colour of the light that it says', (
    tester,
  ) async {
    const share = 360 / 8;
    for (var seed = 0; seed < 25; seed++) {
      for (final newBest in [false, true]) {
        final endless = (seed: seed, room: 1 + seed % 4);
        await show(tester, endless, newBest: newBest);
        final world = EndlessWorld.of(endless.seed, endless.room);
        final color = tester
            .widget<Text>(find.text(_nameOf(endless)))
            .style!
            .color!;
        final from = (Oklab.of(color).hue - EndlessData.nameHueStart) % 360;
        expect(
          EndlessData.lightNames[from ~/ share],
          world.lightName,
          reason: '$endless, new best $newBest',
        );
        expect(color, world.colours.light);
      }
    }
  });

  test('that colour has a contrast of 4.5:1 on the panel', () {
    const white = Color(0xFFFFFFFF);
    for (var seed = 0; seed < 2000; seed++) {
      for (var room = 1; room <= 2; room++) {
        final look = ScreenLook.of(0, endless: (seed: seed, room: room));
        final color = look.lightText;
        final reason = 'seed $seed, room $room';
        final onWhite = Color.alphaBlend(look.screenFill, white);
        expect(contrast(color, onWhite), greaterThan(4.5), reason: reason);
        // Where its own glow is strongest. The panel is over the haze.
        final onGlow = Color.alphaBlend(
          color.withValues(alpha: 0.27),
          Color.alphaBlend(look.screenFill, look.haze),
        );
        expect(contrast(color, onGlow), greaterThan(4.5), reason: reason);
        // So no known world needs the text colour instead.
        expect(color, look.light, reason: reason);
      }
    }
  });

  test('a light that is too dark to read gives way to the text colour', () {
    final own = EndlessWorld.of(1, 1).colours;
    final dark = ScreenLook.madeFrom(
      OpenColours(
        0xFF704010,
        own.second.toARGB32(),
        own.ground.toARGB32(),
        own.ground2.toARGB32(),
        own.haze.toARGB32(),
      ),
      kit: 1,
    );
    expect(dark.lightText, dark.text);
  });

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

// What the block font of the tests would hide.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/prepared_picture.dart';
import 'package:smashwell/app/screens/run_counters.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';

import '../fonts.dart';
import 'harness.dart' show l10n;
import 'world_screens.dart';

void main() {
  setUpAll(() async {
    await loadRoboto();
    await loadUnevenFont();
  });

  for (final width in [360.0, 800.0]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('the text on the panel of game over is in its middle, '
          '$width wide at $scale', (tester) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(width, 780);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        for (final screen in [WorldScreen.gameOver, WorldScreen.newBest]) {
          for (var world = 1; world <= ScreenLook.worldCount; world++) {
            await showWorldScreen(tester, screen, ScreenLook.of(world));
            final panel = tester.getRect(find.byType(DarkPanel));
            expect(panel.center.dx, closeTo(width / 2, 0.01));
            final texts = find.descendant(
              of: find.byType(DarkPanel),
              matching: find.byType(Text),
            );
            expect(texts, findsNWidgets(4));
            for (final text in texts.evaluate()) {
              expect(
                tester.getCenter(find.byWidget(text.widget)).dx,
                closeTo(panel.center.dx, 0.01),
                reason: '${screen.name}, world $world, ${text.widget}',
              );
            }
          }
        }
      });
    }
  }

  testWidgets('a number does not change its width with its digits', (
    tester,
  ) async {
    Future<double> widthOf(Widget child) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: unevenFont),
          home: LookScope(
            look: ScreenLook.of(1),
            child: Center(child: child),
          ),
        ),
      );
      return tester.getSize(find.byWidget(child)).width;
    }

    // The font matters.
    Widget plain(String text) =>
        Text(text, style: const TextStyle(fontFamily: unevenFont));
    expect(
      await widthOf(plain('0000')),
      lessThan(await widthOf(plain('9999')) * 0.6),
    );

    const color = Color(0xFFFFFFFF);
    final numbers = <double>{
      for (var digit = 0; digit < 10; digit++)
        await widthOf(PreparedText('$digit' * 4, size: 40, color: color)),
    };
    expect(numbers, {4 * 0.6 * 40});
    final painted = <double>{
      for (var digit = 0; digit < 10; digit++)
        await widthOf(
          Builder(
            builder: (context) =>
                Text('$digit' * 4, style: boldText(context, 40)),
          ),
        ),
    };
    expect(painted, {4 * 0.6 * 40});
  });

  testWidgets('the name of the world glows with a new best depth', (
    tester,
  ) async {
    for (final (screen, glows) in [
      (WorldScreen.gameOver, findsNothing),
      (WorldScreen.newBest, findsOneWidget),
    ]) {
      final look = ScreenLook.of(5);
      await showWorldScreen(tester, screen, look);
      expect(find.byType(GlowingText), glows);
      // Its blur is painted once, into a picture.
      expect(
        find.descendant(
          of: find.byType(GlowingText),
          matching: find.byType(PreparedPicture),
        ),
        glows,
      );
      final name = tester.widget<Text>(find.text(l10n.worldName('w5')));
      expect(
        name.style!.color,
        glows == findsOneWidget ? look.secondLine : look.text,
      );
    }
  });
}

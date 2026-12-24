import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/cut_text.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/well_screen.dart';

import 'harness.dart';

double contrast(Color text, double behind) {
  final light = text.computeLuminance();
  return light > behind
      ? (light + 0.05) / (behind + 0.05)
      : (behind + 0.05) / (light + 0.05);
}

/// The luminance of the brightest pixel in an area of the shown [WellScreen].
Future<double Function(Rect area)> brightestOf(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find
        .ancestor(
          of: find.byType(WellScreen),
          matching: find.byType(RepaintBoundary),
        )
        .first,
  );
  final (bytes, width) = (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData();
    final width = image.width;
    image.dispose();
    return (data!, width);
  }))!;
  double brightestIn(Rect area) {
    var brightest = 0.0;
    for (var y = area.top.ceil(); y < area.bottom; y++) {
      for (var x = area.left.ceil(); x < area.right; x++) {
        final at = (y * width + x) * 4;
        final light = ui.Color.fromARGB(
          255,
          bytes.getUint8(at),
          bytes.getUint8(at + 1),
          bytes.getUint8(at + 2),
        ).computeLuminance();
        if (light > brightest) brightest = light;
      }
    }
    return brightest;
  }

  return brightestIn;
}

Color darkestOf(CutInk ink) => ink.face.reduce(
  (a, b) => a.computeLuminance() < b.computeLuminance() ? a : b,
);

void main() {
  test('the colours are those of world 1 in the style file', () {
    final style = jsonDecode(
      File('tools/assets/style.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final world =
        (style['worlds']! as Map<String, Object?>)['w01']!
            as Map<String, Object?>;
    String hex(Color color) {
      final rgb = color.toARGB32() & 0xFFFFFF;
      return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
    }

    expect(hex(ScreenColors.main), world['main']);
    expect(hex(ScreenColors.dark), world['dark']);
    expect(hex(ScreenColors.accent), world['accent']);
  });

  test('text on dialogs has a contrast of 4.5:1', () {
    for (final (text, behind) in [(ScreenColors.text, ScreenColors.dialog)]) {
      expect(
        contrast(text, behind.computeLuminance()),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  testWidgets('the label of the main button can be read on its glass', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: MainButton(label: 'Go', onPressed: () {}),
        ),
      ),
    );
    void check() {
      final label = tester.renderObject<RenderParagraph>(find.text('Go'));
      final slab = tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byType(MainButton),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((paint) => paint.painter)
          .whereType<GlassSlab>()
          .single;
      for (final behind in slab.colors) {
        expect(behind.a, 1);
        expect(
          contrast(label.text.style!.color!, behind.computeLuminance()),
          greaterThanOrEqualTo(4.5),
          reason: '$behind',
        );
      }
    }

    check();
    final finger = await tester.press(find.byType(MainButton));
    await tester.pump();
    check();
    await finger.up();
  });

  test('drawn text has a contrast of 4.5:1 with its own contour', () {
    final contour = ScreenColors.contour.computeLuminance();
    for (final ink in CutInk.values) {
      expect(contrast(darkestOf(ink), contour), greaterThanOrEqualTo(4.5));
    }
  });

  for (final size in [
    const Size(360, 800),
    const Size(320, 568),
    const Size(320, 480),
  ]) {
    for (final (broken, frames) in [(false, 0), (true, 0), (false, 60)]) {
      testWidgets('white text can be read on the well at $size, '
          'broken: $broken, after $frames moving frames', (tester) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = size;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            home: RepaintBoundary(
              child: WellScreen(
                broken: broken,
                moving: frames > 0,
                title: const SizedBox(),
                // As long as a depth of four digits.
                middle: broken
                    ? const SizedBox(
                        key: ValueKey('depth'),
                        width: 270,
                        height: 95,
                      )
                    : null,
                // Looks off, so its white text stands on see-through glass.
                button: const MainButton(
                  label: '',
                  onPressed: null,
                  height: 88,
                ),
              ),
            ),
          ),
        );
        for (var i = 0; i < frames; i++) {
          await tester.pump(const Duration(milliseconds: 40));
        }
        final brightest = await brightestOf(tester);
        final button = tester.getRect(find.byType(FilledButton));
        for (final (name, area) in [
          ('title', Rect.fromLTRB(24, 30, size.width - 24, 140)),
          ('button', button.deflate(20)),
          if (broken)
            ('depth', tester.getRect(find.byKey(const ValueKey('depth')))),
        ]) {
          final behind = brightest(area);
          // The picture must really be there.
          expect(behind, greaterThan(0.005), reason: name);
          expect(
            contrast(ScreenColors.text, behind),
            greaterThanOrEqualTo(4.5),
            reason: name,
          );
        }
      });
    }
  }

  for (final size in const [Size(360, 780), Size(360, 640), Size(320, 480)]) {
    testWidgets('the best depth can be read on Home and after a run at $size', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = size
        ..padding = const FakeViewPadding(top: 24, bottom: 24);
      addTearDown(tester.view.reset);
      final app = TestApp(tester);
      SaveStore.open(app.folder).runFinished(247);
      await app.launch();

      /// Where a text is, its darkest colour, and the contrast that it needs.
      (Rect, Color, double) shown(String label) {
        final found = findLabel(label);
        final (color, least) = switch (tester.widget(found)) {
          // Large, and with a dark contour of its own, tested below.
          CutText(:final ink) => (darkestOf(ink), 3.0),
          final Text text => (text.style!.color!, 4.5),
          _ => throw StateError('no text'),
        };
        return (tester.getRect(found), color, least);
      }

      final home = [shown(l10n.bestDepth), shown(l10n.depthMetres(247))];
      await app.play();
      await app.reachGameOver(110);
      final after = [shown(l10n.bestDepthIs(247))];
      await app.playAgain();
      await app.reachGameOver(300);
      after.add(shown(l10n.newBestDepth));

      // The same places on the same well, without the text.
      for (final (texts, broken) in [(home, false), (after, true)]) {
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: RepaintBoundary(
              child: WellScreen(
                broken: broken,
                moving: !broken,
                title: const SizedBox(),
                button: const SizedBox(),
              ),
            ),
          ),
        );
        for (var moment = 0; moment < (broken ? 1 : 12); moment++) {
          await tester.pump(const Duration(milliseconds: 170));
          final brightest = await brightestOf(tester);
          for (final (place, color, least) in texts) {
            final behind = brightest(place);
            expect(behind, greaterThan(0.001));
            expect(
              contrast(color, behind),
              greaterThanOrEqualTo(least),
              reason: '$place',
            );
          }
        }
      }
    });
  }

  testWidgets('a very low window at the largest font size does not overflow', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 220);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => WellScreen(
              broken: true,
              title: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Title', style: boldText(context, 64)),
              ),
              middle: Text('123 m', style: boldText(context, 80)),
              button: MainButton(
                label: 'A long label on the button',
                onPressed: () {},
                height: 88,
                fontSize: 30,
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(FilledButton)).height, 88);
  });
}

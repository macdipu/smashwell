import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/well_screen.dart';

double contrast(Color text, double behind) {
  final light = text.computeLuminance();
  return light > behind
      ? (light + 0.05) / (behind + 0.05)
      : (behind + 0.05) / (light + 0.05);
}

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

  test('text on buttons and dialogs has a contrast of 4.5:1', () {
    for (final (text, behind) in [
      // The darkest part of the main button.
      (ScreenColors.textOnAccent, const Color(0xFFF3AA52)),
      (ScreenColors.text, ScreenColors.dialog),
    ]) {
      expect(
        contrast(text, behind.computeLuminance()),
        greaterThanOrEqualTo(4.5),
      );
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
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find
              .ancestor(
                of: find.byType(WellScreen),
                matching: find.byType(RepaintBoundary),
              )
              .first,
        );
        final bytes = (await tester.runAsync(() async {
          final image = await boundary.toImage();
          final data = await image.toByteData();
          image.dispose();
          return data!;
        }))!;
        final button = tester.getRect(find.byType(FilledButton));
        for (final (name, area) in [
          ('title', Rect.fromLTRB(24, 30, size.width - 24, 140)),
          ('button', button.deflate(20)),
          if (broken)
            ('depth', tester.getRect(find.byKey(const ValueKey('depth')))),
        ]) {
          var brightest = 0.0;
          for (var y = area.top.ceil(); y < area.bottom; y++) {
            for (var x = area.left.ceil(); x < area.right; x++) {
              final at = (y * size.width.toInt() + x) * 4;
              final light = ui.Color.fromARGB(
                255,
                bytes.getUint8(at),
                bytes.getUint8(at + 1),
                bytes.getUint8(at + 2),
              ).computeLuminance();
              if (light > brightest) brightest = light;
            }
          }
          // The picture must really be there.
          expect(brightest, greaterThan(0.005), reason: name);
          expect(
            contrast(ScreenColors.text, brightest),
            greaterThanOrEqualTo(4.5),
            reason: name,
          );
        }
      });
    }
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

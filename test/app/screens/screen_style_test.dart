import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/game_name.dart';
import 'package:smashwell/app/screens/prepared_picture.dart';
import 'package:smashwell/app/screens/run_counters.dart';
import 'package:smashwell/app/screens/screen_layout.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/world_backdrop.dart';

import '../fonts.dart';
import '../oklch.dart';
import 'harness.dart';
import 'world_screens.dart';

/// One pure white pixel.
Future<ImageProvider> _whitePicture() async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(const Color(0xFFFFFFFF), BlendMode.src);
  final image = await recorder.endRecording().toImage(1, 1);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return MemoryImage(data!.buffer.asUint8List());
}

/// The picture of the shown screen, one pixel for each dp.
Future<Color Function(int x, int y)> _pixels(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(worldScreenKey),
  );
  final (data, size) = (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData();
    final size = Size(image.width.toDouble(), image.height.toDouble());
    image.dispose();
    return (data!, size);
  }))!;
  Color colorAt(int x, int y) {
    if (x < 0 || y < 0 || x >= size.width || y >= size.height) {
      return const Color(0xFFFFFFFF);
    }
    final at = (y * size.width.toInt() + x) * 4;
    return _colorAt(data, at);
  }

  return colorAt;
}

Color _colorAt(ByteData data, int at) => Color.fromARGB(
  255,
  data.getUint8(at),
  data.getUint8(at + 1),
  data.getUint8(at + 2),
);

void main() {
  const size = Size(360, 780);

  void usePhone(WidgetTester tester, {double scale = 1}) {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size
      ..padding = const FakeViewPadding(top: 28, bottom: 24);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
  }

  /// Every text of the screen with its colour and place.
  Iterable<(String, Color, Rect)> texts(WidgetTester tester) sync* {
    for (final element in find.byType(Text).evaluate()) {
      final text = element.widget as Text;
      // A button gives its colour to its text.
      final color =
          text.style?.color ?? DefaultTextStyle.of(element).style.color!;
      yield (text.data!, color, tester.getRect(find.byWidget(text)));
    }
    for (final element in find.byType(PreparedText).evaluate()) {
      final text = element.widget as PreparedText;
      yield (text.text, text.color, tester.getRect(find.byWidget(text)));
    }
  }

  for (final screen in WorldScreen.values) {
    testWidgets('every text of ${screen.name} lies on a dark fill in all 24 '
        'worlds, above a pure white picture', (tester) async {
      usePhone(tester, scale: 1.3);
      final white = (await tester.runAsync(_whitePicture))!;
      for (var world = 1; world <= ScreenLook.worldCount; world++) {
        final look = ScreenLook.of(world).withHomePicture(white);
        await showWorldScreen(
          tester,
          screen,
          look,
          behind: const Color(0xFFFFFFFF),
        );
        await tester.runAsync(
          () =>
              precacheImage(white, tester.element(find.byKey(worldScreenKey))),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        final found = texts(tester).toList();
        // The letters would hide what is behind them.
        for (final paragraph in tester.renderObjectList<RenderParagraph>(
          find.byType(RichText),
        )) {
          paragraph.text = TextSpan(
            text: paragraph.text.toPlainText(),
            style: paragraph.text.style!.copyWith(
              color: const Color(0x00000000),
            ),
          );
        }
        await tester.pump();
        final colorAt = await _pixels(tester);
        expect(found.length, greaterThanOrEqualTo(2));
        for (final (text, color, rect) in found) {
          var brightest = 0.0;
          void look(double x, double y) {
            final light = colorAt(x.floor(), y.floor()).computeLuminance();
            if (light > brightest) brightest = light;
          }

          if (find.byType(PreparedText).evaluate().isEmpty) {
            // Letters are lower than their line.
            final ink = Rect.fromCenter(
              center: rect.center,
              width: rect.width,
              height: rect.height * 0.72,
            );
            for (var y = ink.top; y <= ink.bottom; y++) {
              for (var x = ink.left; x <= ink.right; x++) {
                look(x, y);
              }
            }
          } else {
            // Its picture still has its letters, so look beside them.
            final half = rect.height * 0.36;
            for (
              var y = rect.center.dy - half;
              y <= rect.center.dy + half;
              y++
            ) {
              look(rect.left - 2, y);
              look(rect.right + 2, y);
            }
          }
          expect(
            (color.computeLuminance() + 0.05) / (brightest + 0.05),
            greaterThanOrEqualTo(4.5),
            reason: 'world $world, "$text"',
          );
        }
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('a picture of Home takes the place of the drawing, and a broken '
      'one does not', (tester) async {
    usePhone(tester);
    final drawing = find.byWidgetPredicate(
      (widget) => widget is PreparedPicture && widget.painter is SketchPainter,
    );
    await showWorldScreen(
      tester,
      WorldScreen.home,
      ScreenLook.of(2).withHomePicture(null),
    );
    expect(drawing, findsOneWidget);
    final white = (await tester.runAsync(_whitePicture))!;
    for (final (picture, isDrawn) in [
      (white, false),
      (MemoryImage(Uint8List.fromList([1, 2, 3])), true),
    ]) {
      await showWorldScreen(
        tester,
        WorldScreen.home,
        ScreenLook.of(2).withHomePicture(picture),
      );
      await tester.runAsync(
        () => precacheImage(
          picture,
          tester.element(find.byKey(worldScreenKey)),
          onError: (_, _) {},
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(drawing, isDrawn ? findsOneWidget : findsNothing);
    }
  });

  testWidgets('the drawing of Home is dark behind the name in all worlds', (
    tester,
  ) async {
    usePhone(tester);
    for (var world = 1; world <= ScreenLook.worldCount; world++) {
      final look = ScreenLook.of(world).withHomePicture(null);
      await showWorldScreen(tester, WorldScreen.home, look);
      final name = tester.getRect(find.byType(GameName));
      await tester.pumpWidget(
        LookScope(
          look: look,
          child: const RepaintBoundary(
            key: worldScreenKey,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: WorldBackdrop(),
            ),
          ),
        ),
      );
      final colorAt = await _pixels(tester);
      // The mean of small squares, because stars are single bright points.
      for (var y = name.top.floor(); y < name.bottom; y += 8) {
        for (var x = 0; x < size.width; x += 8) {
          var light = 0.0;
          for (var i = 0; i < 64; i++) {
            light += toOklch(colorAt(x + i % 8, y + i ~/ 8)).light / 64;
          }
          expect(light, lessThanOrEqualTo(0.35), reason: 'world $world');
        }
      }
    }
  });

  group('the main button', () {
    Future<Size> show(
      WidgetTester tester,
      int world, {
      String label = 'Play',
      double scale = 1,
      double width = 328,
      double fontSize = 30,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: LookScope(
              look: ScreenLook.of(world),
              child: Center(
                child: SizedBox(
                  width: width,
                  child: Center(
                    child: MainButton(
                      label: label,
                      onPressed: () {},
                      fontSize: fontSize,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      return tester.getSize(find.byType(FilledButton));
    }

    testWidgets('has the size of docs/ui.md in all worlds and stays inside its '
        'room', (tester) async {
      for (var world = 1; world <= ScreenLook.worldCount; world++) {
        for (final scale in [1.0, 1.3]) {
          for (final label in [l10n.play, l10n.playAgain]) {
            final size = await show(tester, world, label: label, scale: scale);
            final reason = 'world $world, $label at $scale';
            final round = ScreenLook.of(world).button.isRound;
            expect(
              size.height,
              greaterThanOrEqualTo(round ? 136 : 72),
              reason: reason,
            );
            expect(
              size.width,
              greaterThanOrEqualTo(round ? 136 : 200),
              reason: reason,
            );
            expect(
              tester.getSize(find.byType(MainButton)).width,
              lessThanOrEqualTo(328.01),
              reason: reason,
            );
          }
        }
      }
    });

    testWidgets('has its text inside the outline in all worlds', (
      tester,
    ) async {
      for (var world = 1; world <= ScreenLook.worldCount; world++) {
        for (final label in [l10n.play, l10n.playAgain]) {
          await show(tester, world, label: label, scale: 1.3);
          final button = tester.getRect(find.byType(FilledButton));
          final outline = ScreenLook.of(world).button.outlineOn(button.size);
          final text = tester
              .getRect(find.text(label.toUpperCase()))
              .shift(-button.topLeft);
          // Letters are lower than their line.
          final ink = Rect.fromCenter(
            center: text.center,
            width: text.width,
            height: text.height * 0.65,
          );
          for (final corner in [
            ink.topLeft,
            ink.topRight,
            ink.bottomLeft,
            ink.bottomRight,
          ]) {
            expect(
              outline.contains(corner),
              isTrue,
              reason: 'world $world, $label at $corner',
            );
          }
        }
      }
    });

    testWidgets('gets wider, then has two lines, and its text is never below '
        '16 dp', (tester) async {
      double font() => tester
          .widget<Text>(
            find.descendant(
              of: find.byType(MainButton),
              matching: find.byType(Text),
            ),
          )
          .style!
          .fontSize!;
      final short = await show(tester, 1, fontSize: 24);
      final wider = await show(tester, 1, label: 'Play now', fontSize: 24);
      expect(wider.width, greaterThan(short.width));
      expect(wider.height, short.height);
      expect(font(), 24);
      final lines = await show(
        tester,
        1,
        label: 'Play once again',
        fontSize: 22,
      );
      expect(lines.height, greaterThan(short.height));
      expect(font(), 22);
      await show(tester, 1, label: 'Play this again and again and again');
      expect(font(), greaterThanOrEqualTo(16));
    });

    test('stretches without a change of its ends', () {
      for (var world = 1; world <= ScreenLook.worldCount; world++) {
        final shape = ScreenLook.of(world).button;
        final own = Size(80 * shape.aspect, 80);
        final wide = Size(own.width + 90, 80);
        final before = shape.outlineOn(own).getBounds();
        final after = shape.outlineOn(wide).getBounds();
        expect(after.width - before.width, closeTo(90, 0.01));
        expect(after.height, closeTo(before.height, 0.01));
        // As wide as it says.
        final room = shape.roomForText(wide);
        expect(shape.widthFor(room, 80), closeTo(wide.width, 0.01));
      }
    });

    testWidgets('is dimmer while it is off and lit while pressed', (
      tester,
    ) async {
      final look = ScreenLook.of(3);
      final on = mainButtonPainter(look, {});
      final off = mainButtonPainter(look, {WidgetState.disabled});
      final pressed = mainButtonPainter(look, {WidgetState.pressed});
      expect(on.glow, 1);
      expect(off.glow, 0);
      expect(off.line, look.quietLine);
      expect(
        pressed.fill.computeLuminance(),
        greaterThan(on.fill.computeLuminance()),
      );
    });
  });

  testWidgets('a very low window at the largest font size does not overflow', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 220);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    for (final world in [1, 2]) {
      for (final screen in WorldScreen.values) {
        await showWorldScreen(tester, screen, ScreenLook.of(world));
        expect(tester.takeException(), isNull, reason: '$world $screen');
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('no text is cut or outside the safe area at 130% in all 24 '
      'worlds', (tester) async {
    usePhone(tester, scale: 1.3);
    for (final phone in [size, const Size(320, 640)]) {
      tester.view.physicalSize = phone;
      final safe = Rect.fromLTRB(0, 28, phone.width, phone.height - 24);
      for (final screen in WorldScreen.values) {
        for (var world = 1; world <= ScreenLook.worldCount; world++) {
          final reason = 'world $world, ${screen.name} at $phone';
          await showWorldScreen(tester, screen, ScreenLook.of(world));
          expect(tester.takeException(), isNull, reason: reason);
          for (final paragraph in tester.renderObjectList<RenderParagraph>(
            find.byType(RichText),
          )) {
            expect(paragraph.didExceedMaxLines, isFalse, reason: reason);
          }
          // Settings scrolls on a low phone.
          if (screen != WorldScreen.settings || phone == size) {
            for (final (text, _, rect) in texts(tester)) {
              expect(
                safe.expandToInclude(rect),
                safe,
                reason: '$reason, "$text"',
              );
            }
          }
          await tester.pumpWidget(const SizedBox());
        }
      }
    }
  });

  // The last test, because the font stays loaded.
  testWidgets('the main button is in reach of a thumb', (tester) async {
    // The blocks of the test font are so wide that Play again has two lines.
    await tester.runAsync(loadRoboto);
    usePhone(tester);
    for (var world = 1; world <= ScreenLook.worldCount; world++) {
      for (final screen in [WorldScreen.home, WorldScreen.gameOver]) {
        await showWorldScreen(tester, screen, ScreenLook.of(world));
        final middle =
            tester.getCenter(find.byType(FilledButton)).dy / size.height;
        expect(middle, inInclusiveRange(0.75, 0.8), reason: '$world $screen');
        expect(find.byType(ScreenLayout), findsOneWidget);
      }
    }
  });
}

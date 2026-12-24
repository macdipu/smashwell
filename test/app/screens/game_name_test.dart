import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/game_name.dart';
import 'package:smashwell/app/screens/name_letters.dart';
import 'package:smashwell/app/screens/prepared_picture.dart';
import 'package:smashwell/app/screens/screen_look.dart';

import 'harness.dart';

class _CountingPainter extends CustomPainter {
  _CountingPainter(this.onPaint, {this.look = 0});

  final VoidCallback onPaint;
  final int look;

  @override
  void paint(Canvas canvas, Size size) {
    onPaint();
    canvas.drawRect(Offset.zero & size, Paint());
  }

  @override
  bool shouldRepaint(_CountingPainter oldDelegate) => oldDelegate.look != look;
}

void main() {
  Future<void> show(
    WidgetTester tester, {
    bool shining = true,
    bool still = false,
    int world = 1,
  }) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: LookScope(
          look: ScreenLook.of(world),
          child: Center(
            child: GameName(name: l10n.appTitle, shining: shining),
          ),
        ),
      ),
    ),
  );

  testWidgets('is read aloud once, as the name of the game', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester);
    expect(find.bySemanticsLabel(l10n.appTitle), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    handle.dispose();
  });

  testWidgets('is shown as one picture, not painted part by part', (
    tester,
  ) async {
    await show(tester);
    final canvas = TestRecordingCanvas();
    tester
        .renderObject(find.byType(GameName))
        .paint(TestRecordingPaintingContext(canvas), Offset.zero);
    expect(
      [for (final call in canvas.invocations) call.invocation.memberName]
          .where((name) => '$name'.contains('draw')),
      [#drawImageRect],
    );
  });

  test('every world has nine letters that do not touch', () {
    final seen = <String>{};
    for (var world = 1; world <= ScreenLook.worldCount; world++) {
      final letters = NameLetters.of(world);
      expect(letters.places, hasLength(9), reason: 'world $world');
      for (var i = 1; i < 9; i++) {
        expect(
          letters.places[i].left - letters.places[i - 1].right,
          greaterThan(letters.weight + 5),
          reason: 'world $world',
        );
      }
      // Lines, dots and feet stay in the room of the name.
      final drawn = letters.lines
          .getBounds()
          .expandToInclude(letters.rays.getBounds())
          .shift(letters.origin)
          .inflate(letters.weight / 2);
      expect(
        (Offset.zero & letters.size).inflate(10).expandToInclude(drawn),
        (Offset.zero & letters.size).inflate(10),
        reason: 'world $world',
      );
      seen.add(
        '${letters.size} ${letters.lines.getBounds()} '
        '${letters.weight}',
      );
    }
    // Few worlds have the same letters.
    expect(seen.length, greaterThanOrEqualTo(20));
  });

  testWidgets('the light on it stops with reduced motion', (tester) async {
    await show(tester);
    expect(tester.binding.hasScheduledFrame, isTrue);
    await show(tester, still: true);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await show(tester);
    await tester.pump(GameName.shineEvery * 0.95);
    expect(tester.takeException(), isNull);
    expect(tester.binding.hasScheduledFrame, isTrue);
    await show(tester, shining: false);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('takes 80% of a small phone at any font size', (tester) async {
    for (final scale in [1.0, 2.0]) {
      useSmallPhone(tester, scale);
      final app = TestApp(tester);
      await app.launch();
      expect(tester.getSize(find.byType(GameName)).width, 256);
      expectFits(tester, [l10n.appTitle]);
    }
  });

  testWidgets('a prepared picture is painted once, until it changes', (
    tester,
  ) async {
    var paints = 0;
    Future<void> frame(double left, {int look = 0, double size = 50}) =>
        tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Align(
                alignment: Alignment(left, 0),
                child: SizedBox.square(
                  dimension: size,
                  child: PreparedPicture(
                    painter: _CountingPainter(() => paints++, look: look),
                  ),
                ),
              ),
            ),
          ),
        );
    await frame(0);
    await frame(0.5);
    await frame(1);
    expect(paints, 1);
    await frame(1, look: 1);
    expect(paints, 2);
    await frame(1, look: 1, size: 60);
    expect(paints, 3);
  });

  testWidgets('a prepared picture is freed, and made again for another pixel '
      'ratio', (tester) async {
    final alive = <ui.Image>{};
    ui.Image.onCreate = alive.add;
    ui.Image.onDispose = alive.remove;
    addTearDown(() {
      ui.Image.onCreate = null;
      ui.Image.onDispose = null;
    });
    Future<void> frame(double ratio) => tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(devicePixelRatio: ratio),
        child: Center(
          child: SizedBox.square(
            dimension: 50,
            child: PreparedPicture(painter: _CountingPainter(() {})),
          ),
        ),
      ),
    );
    await frame(2);
    expect(alive.single.width, 100);
    await frame(3);
    expect(alive.single.width, 150);
    await tester.pumpWidget(const SizedBox());
    expect(alive, isEmpty);
  });
}

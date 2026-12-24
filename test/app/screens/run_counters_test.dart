import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart'
    show RenderObject, RenderRepaintBoundary, debugOnProfilePaint;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/cut_text.dart';
import 'package:smashwell/app/screens/run_counters.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/l10n/app_localizations.dart';

import '../../render/well/fake_sim.dart';
import 'harness.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    FakeState state, {
    bool still = false,
    VoidCallback? onTap,
    Color? behind,
  }) => tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: child!,
      ),
      home: RepaintBoundary(
        key: const ValueKey('picture'),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (behind != null) ColoredBox(color: behind),
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => onTap?.call(),
            ),
            RunCounters(state: state, lowBalls: 5),
          ],
        ),
      ),
    ),
  );

  Finder balls(FakeState state) => findLabel(l10n.ballCount(state.ballCount));
  CutInk inkOf(WidgetTester tester, Finder text) =>
      tester.widget<CutText>(text).ink;

  /// Of the ring around the ball.
  Color? ringOf(WidgetTester tester) {
    final box = tester.widget<DecoratedBox>(
      find
          .ancestor(
            of: find.byType(DrawnBall),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    return (box.decoration as ShapeDecoration).color;
  }

  /// The largest the count gets in one second.
  Future<double> largest(WidgetTester tester, Finder text) async {
    final width = tester.getSize(text).width;
    var most = 0.0;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final rect = tester.getRect(text);
      if (rect.width / width > most) most = rect.width / width;
    }
    return most;
  }

  testWidgets('follow the state', (tester) async {
    final state = FakeState();
    await show(tester, state);
    expect(balls(state), findsOneWidget);
    expect(findLabel(l10n.depthMetres(0)), findsOneWidget);
    state
      ..ballCount = 12
      ..cameraDepth = 45.9;
    await tester.pump();
    await tester.pump();
    expect(findLabel('12'), findsOneWidget);
    expect(findLabel('45 m'), findsOneWidget);
  });

  testWidgets('the count is red and pulses at 5 or fewer', (tester) async {
    final state = FakeState()..ballCount = 6;
    await show(tester, state);
    expect(inkOf(tester, balls(state)), CutInk.ice);
    expect(ringOf(tester), ScreenColors.contour);
    expect(await largest(tester, balls(state)), closeTo(1, 1e-6));
    state.ballCount = 5;
    await tester.pump();
    await tester.pump();
    expect(inkOf(tester, balls(state)), CutInk.red);
    expect(ringOf(tester), ScreenColors.low);
    expect(await largest(tester, balls(state)), greaterThan(1.1));
    state.ballCount = 8;
    await tester.pump();
    await tester.pump();
    expect(inkOf(tester, balls(state)), CutInk.ice);
    expect(ringOf(tester), ScreenColors.contour);
    expect(await largest(tester, balls(state)), closeTo(1, 1e-6));
  });

  testWidgets('reduced motion turns off the pulse, not the red', (
    tester,
  ) async {
    final state = FakeState()..ballCount = 3;
    await show(tester, state, still: true);
    expect(inkOf(tester, balls(state)), CutInk.red);
    expect(ringOf(tester), ScreenColors.low);
    expect(await largest(tester, balls(state)), closeTo(1, 1e-6));
  });

  testWidgets('are built again only when a number changes', (tester) async {
    final state = FakeState()..ballCount = 4;
    await show(tester, state);
    final before = tester.widget(find.byType(FittedBox));
    state.cameraDepth = 0.9;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.widget(find.byType(FittedBox)), same(before));
    state.cameraDepth = 1;
    await tester.pump();
    await tester.pump();
    expect(tester.widget(find.byType(FittedBox)), isNot(same(before)));
  });

  testWidgets('a number is painted into a picture only when it changes', (
    tester,
  ) async {
    final alive = <ui.Image>{};
    var made = 0;
    ui.Image.onCreate = (image) {
      made++;
      alive.add(image);
    };
    ui.Image.onDispose = alive.remove;
    addTearDown(() {
      ui.Image.onCreate = null;
      ui.Image.onDispose = null;
    });
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final state = FakeState()..ballCount = 4;
    Future<void> frames(int count) async {
      for (var i = 0; i < count; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    await show(tester, state);
    expect(made, 2);
    state.cameraDepth = 0.9;
    await frames(60);
    expect(made, 2, reason: 'the pulse only moves the picture');
    state.cameraDepth = 1;
    await frames(2);
    expect(made, 3);
    state.ballCount = 3;
    await frames(20);
    expect(made, 4);
    tester.view.devicePixelRatio = 2;
    await frames(2);
    expect(made, 6);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    await frames(2);
    expect(made, 8);
    expect(alive, hasLength(2));
    await tester.pumpWidget(const SizedBox());
    expect(alive, isEmpty);
  });

  testWidgets('a changed number is there in the same frame', (tester) async {
    Future<Uint8List> picture() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('picture')),
      );
      return (await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData();
        image.dispose();
        return data!.buffer.asUint8List();
      }))!;
    }

    const behind = Color(0xFF7FA6C0);
    final state = FakeState()..ballCount = 6;
    await show(tester, state, still: true, behind: behind);
    final old = await picture();
    state
      ..ballCount = 5
      ..cameraDepth = 7;
    // The numbers are read and painted in this one frame.
    await tester.pump();
    final changed = await picture();
    await tester.pumpWidget(const SizedBox());
    await show(tester, state, still: true, behind: behind);
    expect(changed, await picture());
    expect(changed, isNot(old));
  });

  testWidgets('only what changes is painted again', (tester) async {
    final state = FakeState()..ballCount = 4;
    const behind = Color(0xFF7FA6C0);
    await show(tester, state, behind: behind);
    final painted = <RenderObject>{};
    debugOnProfilePaint = painted.add;
    addTearDown(() => debugOnProfilePaint = null);
    bool paintedIn(Finder part) => find
        .descendant(of: part, matching: find.byType(CustomPaint))
        .evaluate()
        .any((element) => painted.contains(element.renderObject));
    final background = tester.renderObject(
      find.byWidgetPredicate(
        (widget) => widget is ColoredBox && widget.color == behind,
      ),
    );

    // The pulse of the count.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(paintedIn(balls(state)), isTrue);
    expect(paintedIn(findLabel(l10n.depthMetres(0))), isFalse);
    expect(paintedIn(find.byType(DrawnBall)), isFalse);
    expect(painted, isNot(contains(background)));

    // The depth, and nothing around the counters.
    painted.clear();
    state.cameraDepth = 1;
    await tester.pump(const Duration(milliseconds: 16));
    expect(paintedIn(findLabel(l10n.depthMetres(1))), isTrue);
    expect(painted, isNot(contains(background)));

    // What is behind the counters, and not they. Six balls do not pulse.
    state.ballCount = 6;
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    painted.clear();
    await show(tester, state, behind: const Color(0xFF000000));
    expect(painted, contains(background));
    expect(paintedIn(find.byType(RunCounters)), isFalse);
    debugOnProfilePaint = null;
  });

  for (final still in [false, true]) {
    testWidgets('a change ${still ? 'does not move' : 'briefly moves'} the '
        'count with reduced motion ${still ? 'on' : 'off'}', (tester) async {
      final state = FakeState()..ballCount = 20;
      await show(tester, state, still: still);
      final place = tester.getCenter(balls(state)).dy;
      for (final (count, moved) in [
        (19, greaterThan(place + 1)),
        (25, lessThan(place - 1)),
      ]) {
        state.ballCount = count;
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          tester.getCenter(balls(state)).dy,
          still ? closeTo(place, 1e-6) : moved,
        );
        await tester.pump(const Duration(milliseconds: 180));
        expect(tester.getCenter(balls(state)).dy, closeTo(place, 1e-6));
      }
    });
  }

  testWidgets('a screen reader says what the number means', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, FakeState()..ballCount = 12);
    expect(find.bySemanticsLabel(RegExp('12 balls')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a tap on them still reaches the well', (tester) async {
    final state = FakeState();
    var taps = 0;
    await show(tester, state, onTap: () => taps++);
    await tester.tapAt(tester.getCenter(balls(state)));
    expect(taps, 1);
  });

  test('the text has a contrast of 4.5:1 with its contour', () {
    final behind = ScreenColors.contour.computeLuminance();
    for (final color in [
      for (final ink in CutInk.values) ...[ink.color, ...ink.face],
    ]) {
      expect(
        (color.computeLuminance() + 0.05) / (behind + 0.05),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  for (final count in [28, 3]) {
    testWidgets('the contour of $count parts the text from any background', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(320, 480);
      addTearDown(tester.view.reset);
      final state = FakeState()
        ..ballCount = count
        ..cameraDepth = 127;
      Future<ByteData> pixels(Color behind) async {
        await show(tester, state, still: true, behind: behind);
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('picture')),
        );
        return (await tester.runAsync(() async {
          final image = await boundary.toImage();
          final data = await image.toByteData();
          image.dispose();
          return data!;
        }))!;
      }

      final onWhite = await pixels(const Color(0xFFFFFFFF));
      final onBlack = await pixels(const Color(0xFF000000));
      int red(ByteData data, int x, int y) => data.getUint8((y * 320 + x) * 4);
      // What is behind shows through where the two pictures differ.
      bool seeThrough(int x, int y) =>
          (red(onWhite, x, y) - red(onBlack, x, y)).abs() > 40;
      var checked = 0;
      for (final text in ['$count', l10n.depthMetres(127)]) {
        final rect = tester.getRect(findLabel(text)).inflate(2);
        for (var y = rect.top.floor(); y < rect.bottom; y++) {
          for (var x = rect.left.floor(); x < rect.right; x++) {
            if (seeThrough(x, y) || red(onBlack, x, y) < 200) continue;
            checked++;
            for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
              expect(seeThrough(x + dx, y + dy), isFalse, reason: '$x, $y');
            }
          }
        }
      }
      expect(checked, greaterThan(200));
    });
  }
}

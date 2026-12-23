import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
      home: Stack(
        fit: StackFit.expand,
        children: [
          Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => onTap?.call(),
          ),
          RunCounters(state: state, lowBalls: 5),
        ],
      ),
    ),
  );

  Finder balls(FakeState state) => find.text(l10n.ballCount(state.ballCount));
  Color? colorOf(WidgetTester tester, Finder text) =>
      tester.widget<Text>(text).style?.color;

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
    expect(find.text(l10n.depthMetres(0)), findsOneWidget);
    state
      ..ballCount = 12
      ..cameraDepth = 45.9;
    await tester.pump();
    await tester.pump();
    expect(find.text('12'), findsOneWidget);
    expect(find.text('45 m'), findsOneWidget);
  });

  testWidgets('the count is red and pulses at 5 or fewer', (tester) async {
    final state = FakeState()..ballCount = 6;
    await show(tester, state);
    expect(colorOf(tester, balls(state)), ScreenColors.text);
    expect(await largest(tester, balls(state)), closeTo(1, 1e-6));
    state.ballCount = 5;
    await tester.pump();
    await tester.pump();
    expect(colorOf(tester, balls(state)), ScreenColors.low);
    expect(await largest(tester, balls(state)), greaterThan(1.1));
    state.ballCount = 8;
    await tester.pump();
    await tester.pump();
    expect(colorOf(tester, balls(state)), ScreenColors.text);
    expect(await largest(tester, balls(state)), closeTo(1, 1e-6));
  });

  testWidgets('reduced motion turns off the pulse, not the red', (
    tester,
  ) async {
    final state = FakeState()..ballCount = 3;
    await show(tester, state, still: true);
    expect(colorOf(tester, balls(state)), ScreenColors.low);
    expect(await largest(tester, balls(state)), closeTo(1, 1e-6));
  });

  testWidgets('are built again only when a number changes', (tester) async {
    final state = FakeState()..ballCount = 4;
    await show(tester, state);
    final before = tester.widget(find.byType(GlassPanel));
    state.cameraDepth = 0.9;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.widget(find.byType(GlassPanel)), same(before));
    state.cameraDepth = 1;
    await tester.pump();
    await tester.pump();
    expect(tester.widget(find.byType(GlassPanel)), isNot(same(before)));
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

  test('the text has a contrast of 4.5:1, even on white glass', () {
    final behind = Color.alphaBlend(
      ScreenColors.shade,
      const Color(0xFFFFFFFF),
    ).computeLuminance();
    for (final color in [ScreenColors.text, ScreenColors.low]) {
      expect(
        (color.computeLuminance() + 0.05) / (behind + 0.05),
        greaterThanOrEqualTo(4.5),
      );
    }
  });
}

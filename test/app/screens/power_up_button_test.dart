import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/game_flow.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/page_guard.dart';
import 'package:smashwell/app/screens/power_up_button.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/l10n/app_localizations.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_sim.dart';
import 'harness.dart';

/// Give a folder to get pictures of the button.
const _pictures = String.fromEnvironment('PICTURES');

/// Counts what the button asks for.
class _Sim extends FakeSim {
  _Sim([super.onStep]);

  int used = 0;

  @override
  void usePowerUp() => used++;
}

void main() {
  final mark = find.byType(PowerUpMark);

  Future<TestApp> start(WidgetTester tester, GameSim sim) async {
    final app = TestApp(tester)..makeSim = () => sim;
    await app.launchGame();
    await app.startGame(l10n.play);
    // Past the guard of a new run.
    await app.frames(30);
    return app;
  }

  testWidgets('with the real rules: a Feather is hit, used, halves the speed '
      'for 5 s and is gone', (tester) async {
    final balance = loadBalance();
    RoomPlan room(int index) => const RoomPlan(
      world: 1,
      depth: 120,
      speed: 4,
      powerUps: [
        PowerUpPlacement(kind: PowerUpKind.feather, x: 0, depth: 12, z: 0),
      ],
    );
    final app = await start(
      tester,
      WellGameSim(balance, seed: 1, glass: const [], rooms: room),
    );
    final state = app.sims.single.state;
    expect(mark, findsNothing);
    // The fake renderer sees straight down there.
    await tester.tapAt(Offset.zero);
    for (var i = 0; i < 60 && state.heldPowerUp == null; i++) {
      await app.frames(1);
    }
    expect(state.heldPowerUp, PowerUpKind.feather);
    await app.frames(1);
    expect(find.bySemanticsLabel(l10n.usePowerUp('feather')), findsOneWidget);
    final speed = state.fallSpeed;
    final balls = state.ballCount;

    await tester.pump(PowerUpButton.guard);
    await tester.tap(mark);
    await app.frames(3);
    expect(state.activePowerUp, PowerUpKind.feather);
    expect(state.fallSpeed, speed / 2);
    expect(state.ballCount, balls, reason: 'no ball is thrown');
    expect(findLabel(l10n.secondsLeft(5)), findsOneWidget);
    await app.frames(60);
    expect(findLabel(l10n.secondsLeft(4)), findsOneWidget);

    // A pause stops its time too.
    await app.pause();
    final left = state.activePowerUpStepsLeft;
    await tester.pump(const Duration(seconds: 9));
    await tester.tap(findLabel(l10n.resume));
    await tester.pump(const Duration(seconds: 3));
    expect(state.activePowerUpStepsLeft, left);
    expect(findLabel(l10n.secondsLeft(4)), findsOneWidget);

    // Taps on it throw no ball while it only shows the time.
    await tester.tap(mark);
    await app.frames(2);
    expect(state.ballCount, balls);
    await app.frames(left + 5);
    expect(state.activePowerUp, isNull);
    expect(state.fallSpeed, speed);
    expect(mark, findsNothing);
  });

  testWidgets('a player who is tapping there when it appears does not use it', (
    tester,
  ) async {
    final sim = _Sim();
    final app = await start(tester, sim);
    final state = sim.state..heldPowerUp = PowerUpKind.feather;
    await app.frames(2);
    final place = tester.getCenter(mark);
    sim.aims.clear();
    await tester.tapAt(place);
    final early = await tester.startGesture(place);
    await tester.pump(PowerUpButton.guard);
    await early.up();
    await tester.pump();
    expect(sim.used, 0);
    await tester.tapAt(place);
    expect(sim.used, 1);
    expect(sim.aims, isEmpty);

    // The second tap of a double tap neither uses the next one nor throws.
    state
      ..heldPowerUp = null
      ..activePowerUp = PowerUpKind.feather
      ..activePowerUpStepsLeft = 300;
    await app.frames(2);
    await tester.tapAt(place);
    state.heldPowerUp = PowerUpKind.feather;
    await app.frames(2);
    await tester.tapAt(place);
    expect(sim.used, 1);
    await tester.pump(PowerUpButton.guard);
    await tester.tapAt(place);
    expect(sim.used, 2, reason: 'one that is held can end the active one');
    expect(sim.aims, isEmpty);
  });

  testWidgets('near misses throw no ball, and without a power-up the corner '
      'is part of the well', (tester) async {
    final sim = _Sim();
    final app = await start(tester, sim);
    sim.state.heldPowerUp = PowerUpKind.feather;
    await app.frames(2);
    await tester.pump(PowerUpButton.guard);
    // Outside the button, and less than its margin away.
    const out = PowerUpButton.size / 2 + PowerUpButton.margin / 2;
    final near = [
      for (final way in const [
        Offset(-1, 0),
        Offset(0, -1),
        Offset(1, 0),
        Offset(0, 1),
        Offset(-1, -1),
      ])
        tester.getCenter(mark) + way * out,
    ];
    for (final place in near) {
      await tester.tapAt(place);
    }
    expect(sim.aims, isEmpty);
    expect(sim.used, 0);
    sim.state.heldPowerUp = null;
    await app.frames(2);
    for (final place in near) {
      await tester.tapAt(place);
    }
    expect(sim.aims, hasLength(near.length));
  });

  testWidgets('a press that a pause interrupts is not kept for later', (
    tester,
  ) async {
    final sim = _Sim()..state.heldPowerUp = PowerUpKind.feather;
    final app = await start(tester, sim);
    await tester.pump(PowerUpButton.guard);
    final finger = await tester.startGesture(tester.getCenter(mark));
    await tester.binding.handlePopRoute();
    await tester.pump();
    await finger.up();
    expect(sim.used, 0);
    await app.frames(2);
  });

  for (final inFrame in [true, false]) {
    testWidgets('a finger held through a pause and the countdown does not use '
        'it, with a frame in the pause: $inFrame', (tester) async {
      final sim = _Sim()..state.heldPowerUp = PowerUpKind.feather;
      final app = await start(tester, sim);
      await tester.pump(PowerUpButton.guard);
      final place = tester.getCenter(mark);
      final finger = await tester.startGesture(place, pointer: 41);
      if (inFrame) {
        await app.pause();
        await tester.tap(findLabel(l10n.resume));
        await tester.pump(const Duration(seconds: 3));
        await app.frames(5);
      } else {
        // Lifted before anything is built again.
        await tester.tap(pauseButton);
      }
      await finger.up();
      await app.frames(5);
      expect(sim.used, 0);
      if (!inFrame) {
        await tester.pump(PageGuard.time);
        await tester.pump();
        await tester.tap(findLabel(l10n.resume));
        await tester.pump(const Duration(seconds: 3));
        await app.frames(5);
      }
      expect(sim.used, 0);
      expect(sim.aims, isEmpty);
      // A new press works at once.
      await tester.tapAt(place);
      expect(sim.used, 1);
    });
  }

  group('drawn', () {
    final look = ScreenLook.of(1);
    const picture = ValueKey('picture');
    const side = 200.0;

    /// The button alone, on black.
    Future<void> show(WidgetTester tester, FakeState state) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: picture,
              child: SizedBox.square(
                dimension: side,
                child: ColoredBox(
                  color: Colors.black,
                  child: LookScope(
                    look: look,
                    child: PowerUpButton(state: state, onUse: () {}),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(PowerUpButton.guard);
      await tester.pump();
    }

    /// The colour at an angle, clockwise from the top, and a distance from the
    /// middle of the button.
    Future<Color Function(double degrees, double distance)> colours(
      WidgetTester tester,
    ) async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(picture),
      );
      final data = (await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData();
        image.dispose();
        return data;
      }))!;
      const middle = side - PowerUpButton.margin - PowerUpButton.size / 2;
      Color colour(double degrees, double distance) {
        final angle = degrees * math.pi / 180;
        final x = (middle + distance * math.sin(angle)).floor();
        final y = (middle - distance * math.cos(angle)).floor();
        final at = (y * side.toInt() + x) * 4;
        return Color.fromARGB(
          data.getUint8(at + 3),
          data.getUint8(at),
          data.getUint8(at + 1),
          data.getUint8(at + 2),
        );
      }

      return colour;
    }

    /// The angles, in steps of 10 degrees, at which the ring is lit.
    Future<List<int>> lit(WidgetTester tester) async {
      final colour = await colours(tester);
      final ring = look.secondLine;
      return [
        for (var degrees = 5; degrees < 360; degrees += 10)
          if (colour(degrees.toDouble(), 30) case final seen
              when (seen.r - ring.r).abs() < 0.1 &&
                  (seen.g - ring.g).abs() < 0.1 &&
                  (seen.b - ring.b).abs() < 0.1)
            degrees,
      ];
    }

    List<int> from(int first) => [
      for (var degrees = first; degrees < 360; degrees += 10) degrees,
    ];

    testWidgets('the ring runs out clockwise from the top, in the time that '
        'the power-up had when it was used', (tester) async {
      final state = FakeState()
        ..activePowerUp = PowerUpKind.feather
        ..activePowerUpStepsLeft = 300;
      Future<List<int>> at(int steps) async {
        state.activePowerUpStepsLeft = steps;
        await tester.pump();
        await tester.pump();
        return await lit(tester);
      }

      await show(tester, state);
      expect(await at(300), from(5));
      expect(await at(225), from(95));
      // The number of seconds stays 4, so only the ring is painted again.
      expect(await at(190), from(135));
      expect(await at(150), from(185));
      expect(await at(75), from(275));
      // Used again before it ended: full again, also with another time.
      expect(await at(240), from(5));
      expect(await at(120), from(185));
    });

    testWidgets('Feather, Burst and Rain have outlines of their own, also '
        'when small beside the seconds', (tester) async {
      /// The pixels inside the button that are lighter than its fill.
      Future<Set<int>> drawing(FakeState state, String name) async {
        await tester.pumpWidget(const SizedBox());
        await show(tester, state);
        final box = tester.getRect(mark);
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(picture),
        );
        final data = (await tester.runAsync(() async {
          if (_pictures != '') {
            final large = await boundary.toImage(pixelRatio: 3);
            final png = await large.toByteData(format: ImageByteFormat.png);
            File('$_pictures/button_$name.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
          }
          return await (await boundary.toImage()).toByteData();
        }))!;
        int red(int x, int y) => data.getUint8((y * side.toInt() + x) * 4);
        return {
          for (var y = box.top.floor(); y < box.bottom; y++)
            for (var x = box.left.floor(); x < box.right; x++)
              if (red(x, y) > 120)
                (y - box.top.floor()) * side.toInt() + x - box.left.floor(),
        };
      }

      for (final active in [false, true]) {
        final drawn = [
          for (final kind in PowerUpKind.values)
            await drawing(
              active
                  ? (FakeState()
                      ..activePowerUp = kind
                      ..activePowerUpStepsLeft = 200)
                  : (FakeState()..heldPowerUp = kind),
              '${kind.name}_${active ? 'active' : 'held'}',
            ),
        ];
        for (var a = 0; a < drawn.length; a++) {
          expect(drawn[a].length, greaterThan(active ? 60 : 150));
          for (var b = 0; b < a; b++) {
            final same =
                drawn[a].intersection(drawn[b]).length /
                drawn[a].union(drawn[b]).length;
            expect(
              same,
              lessThan(0.5),
              reason: '${PowerUpKind.values[a]} and ${PowerUpKind.values[b]}',
            );
          }
        }
      }
    });

    testWidgets('it glows only while a power-up is held', (tester) async {
      /// The least light around the button, just outside its line.
      Future<double> glow(FakeState state) async {
        await show(tester, state);
        final colour = await colours(tester);
        return [
          for (var degrees = 0.0; degrees < 360; degrees += 30)
            colour(degrees, PowerUpButton.size / 2 + 4).computeLuminance(),
        ].reduce(math.min);
      }

      expect(
        await glow(FakeState()..heldPowerUp = PowerUpKind.feather),
        greaterThan(0.01),
      );
      await tester.pumpWidget(const SizedBox());
      expect(
        await glow(
          FakeState()
            ..activePowerUp = PowerUpKind.feather
            ..activePowerUpStepsLeft = 300,
        ),
        0,
      );
    });
  });

  testWidgets('it is gone when the run ends, without a PowerUpEnded', (
    tester,
  ) async {
    final sim = _Sim((state) {
      if (state.step == 40) {
        state
          ..heldPowerUp = PowerUpKind.feather
          ..activePowerUp = PowerUpKind.feather
          ..activePowerUpStepsLeft = 200;
      }
      if (state.step != 60) return const [];
      state.phase = RunPhase.ended;
      return [runEnded(5)];
    });
    final app = await start(tester, sim);
    while (sim.state.step < 50) {
      await app.frames(1);
    }
    expect(mark, findsOneWidget);
    while (sim.state.phase == RunPhase.playing) {
      await app.frames(1);
    }
    await app.frames(2);
    expect(mark, findsNothing);
    await tester.pump(GameFlow.endHold);
    await tester.pump();
    expect(find.byType(GameOverScreen), findsOneWidget);
    await tester.pump(GameOverScreen.tapGuard);
  });

  testWidgets('a screen reader hears what it does and the time left', (
    tester,
  ) async {
    final sim = _Sim()..state.heldPowerUp = PowerUpKind.feather;
    final app = await start(tester, sim);
    await tester.pump(PowerUpButton.guard);
    await app.frames(1);
    tester.semantics.tap(find.semantics.byLabel('Use Feather'));
    expect(sim.used, 1);
    sim.state
      ..heldPowerUp = null
      ..activePowerUp = PowerUpKind.feather
      ..activePowerUpStepsLeft = 61;
    await app.frames(2);
    expect(find.bySemanticsLabel('Feather, 2 seconds left'), findsOneWidget);
    sim.state.activePowerUpStepsLeft = 60;
    await app.frames(2);
    expect(find.bySemanticsLabel('Feather, 1 second left'), findsOneWidget);
    for (final (kind, name) in [
      (PowerUpKind.burst, 'Burst'),
      (PowerUpKind.rain, 'Rain'),
    ]) {
      sim.state
        ..heldPowerUp = kind
        ..activePowerUp = null;
      await app.frames(2);
      expect(find.bySemanticsLabel('Use $name'), findsOneWidget);
      sim.state
        ..heldPowerUp = null
        ..activePowerUp = kind;
      await app.frames(2);
      expect(find.bySemanticsLabel('$name, 1 second left'), findsOneWidget);
    }
  });
}

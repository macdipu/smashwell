// The events of the real app, from Play to the end of a run. Only the rules,
// the drawing and the file are not real.
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/analytics/analytics_sink.dart';
import 'package:smashwell/app/analytics/run_analytics.dart';
import 'package:smashwell/app/screens/game_flow.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/home_screen.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_renderer.dart';
import '../../render/well/fake_sim.dart';
import '../screens/harness.dart';
import 'frame_rates_test.dart' show timing;
import 'recording_sink.dart';

/// Writes down the calls that measure a run.
class _SpyRecord implements RunRecord {
  final calls = <String>[];

  @override
  void onPause() => calls.add('pause');
  @override
  void onFrame(int number) => calls.add('frame');
  @override
  void left(GameState state) => calls.add('left');
  @override
  void failed(GameState state) => calls.add('failed');
  @override
  void onEvents(List<GameEvent> events, GameState state) {}
}

class _SpyAnalytics extends RunAnalytics {
  _SpyAnalytics() : super(sink: const AnalyticsOff(), countRun: () => 1);

  final record = _SpyRecord();

  @override
  RunRecord start(GameState state) => record;
}

void main() {
  late RecordingSink sink;
  setUp(() => sink = RecordingSink());

  Future<TestApp> start(
    WidgetTester tester, {
    List<GameEvent> Function(FakeState state)? onStep,
  }) async {
    final app = TestApp(tester)
      ..sink = sink
      ..makeSim = () => FakeSim(onStep);
    await app.launchGame();
    expect(sink.events, isEmpty);
    await app.startGame(l10n.play);
    return app;
  }

  List<GameEvent> endsAt60(FakeState state) {
    if (state.step != 60) return const [];
    state
      ..cameraDepth = 4
      ..ballCount = 0
      ..phase = RunPhase.ended
      ..endReason = RunEndReason.crash;
    return const [
      Crashed(paneId: 1, type: PaneType.flat, ballsLost: 8, ballsLeft: 0),
      RunEnded(depth: 4, world: 1, room: 1, steps: 60),
    ];
  }

  Map<String, Object> runStart(int run) => {
    'event': 'run_start',
    'world': 1,
    'run': run,
  };

  testWidgets('a run that ends by the rules, and Play again', (tester) async {
    final app = await start(tester, onStep: endsAt60);
    expect(sink.events, [runStart(1)]);
    await app.frames(70);
    final whole = [
      runStart(1),
      {'event': 'crash', 'world': 1, 'room': 1, 'obstacle': 'flatPane'},
      {
        'event': 'run_end',
        'world': 1,
        'room': 1,
        'depth': 4.0,
        'seconds': 1.0,
        'cause': 'crash',
      },
    ];
    expect(sink.events, whole);
    await tester.pump(GameFlow.endHold);
    await tester.pump(GameOverScreen.tapGuard);
    expect(sink.events, whole, reason: 'the view is gone, and no more comes');
    app.renderer = FakeRenderer();
    await app.startGame(l10n.playAgain);
    expect(sink.events.skip(3), [runStart(2)]);
  });

  for (final label in [l10n.home, l10n.restart]) {
    testWidgets('a run left with $label', (tester) async {
      final app = await start(tester);
      await app.frames(90);
      await app.pause();
      // Time in the pause is not game time.
      await tester.pump(const Duration(minutes: 5));
      expect(sink.events, hasLength(1));
      final steps = app.sims.single.state.step;
      app.renderer = FakeRenderer();
      await app.startGame(label);
      final end = sink.events[1];
      expect(end['event'], 'run_end');
      expect(end['cause'], 'left');
      expect(end['seconds'], closeTo(steps / stepsPerSecond, 0.001));
      expect(sink.events.skip(2), [if (label == l10n.restart) runStart(2)]);
    });
  }

  testWidgets('leaving the app and coming back changes nothing', (
    tester,
  ) async {
    final app = await start(tester);
    await app.frames(30);
    app.leaveApp();
    await tester.pump(const Duration(minutes: 1));
    app.returnToApp();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(findLabel(l10n.resume));
    await app.frames(200);
    expect(app.sims.single.state.step, greaterThan(40));
    expect(sink.events, [runStart(1)]);
  });

  testWidgets('a run that breaks down', (tester) async {
    final app = await start(tester);
    await app.frames(30);
    app.renderer.onDrawFailed!();
    await tester.pump();
    await tester.pump();
    expect(find.byType(GameOverScreen), findsOneWidget);
    expect(sink.events, hasLength(2));
    expect(sink.events.last, containsPair('cause', 'failed'));
  });

  testWidgets('a run whose models do not load', (tester) async {
    final app = TestApp(tester)
      ..sink = sink
      ..makeSim = FakeSim.new
      ..renderer.fails = true;
    await app.launchGame();
    await app.startGame(l10n.play);
    expect(tester.takeException(), isStateError);
    expect(sink.events, [
      runStart(1),
      {
        'event': 'run_end',
        'world': 1,
        'room': 1,
        'depth': 0.0,
        'seconds': 0.0,
        'cause': 'failed',
      },
    ]);
  });

  testWidgets('the run number goes on after a restart of the app', (
    tester,
  ) async {
    final app = await start(tester);
    await app.launchGame();
    sink.events.clear();
    app.renderer = FakeRenderer();
    await app.startGame(l10n.play);
    expect(sink.events, [runStart(2)]);
  });

  testWidgets('frame times become a sample just before the end', (
    tester,
  ) async {
    final app = await start(tester);
    // In tests every frame has the same number.
    final number = PlatformDispatcher.instance.frameData.frameNumber;
    await app.frames(5);
    PlatformDispatcher.instance.onReportTimings!([
      for (var i = 0; i < 100; i++) timing(number, 1000000 + i * 20000),
    ]);
    await app.pause();
    expect(sink.events, hasLength(1), reason: 'a pause sends none');
    await tester.tap(findLabel(l10n.home));
    await tester.settle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(sink.events[1], {
      'event': 'perf_sample',
      'averageFps': closeTo(50, 0.01),
      'lowestFps': 50,
      'phoneModel': 'Test 1',
    });
    expect(sink.events[2]['event'], 'run_end');
    expect(sink.events, hasLength(3));
  });

  testWidgets('a pause and leaving the app stop the measuring', (tester) async {
    final app = TestApp(tester)..makeSim = FakeSim.new;
    await app.launchGame();
    final spy = _SpyAnalytics();
    app.analytics = spy;
    final calls = spy.record.calls;
    await app.startGame(l10n.play);
    await app.frames(5);
    expect(calls.toSet(), {'frame'});
    await app.pause();
    expect(calls.last, 'pause');
    calls.clear();
    // At once, because no frame may come before the app is back.
    app.leaveApp();
    expect(calls.firstOrNull, 'pause');
    app.returnToApp();
    await tester.pump();
  });

  testWidgets('a sink that fails does not stop a run', (tester) async {
    final broken = BrokenSink();
    final app = TestApp(tester)
      ..sink = broken
      ..makeSim = () => FakeSim(endsAt60);
    await app.launchGame();
    await app.startGame(l10n.play);
    await app.frames(70);
    await tester.pump(GameFlow.endHold);
    await tester.pump();
    expect(find.byType(GameOverScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(app.savedBroken, [0]);
    expect(broken.asked, 3);
  });
}

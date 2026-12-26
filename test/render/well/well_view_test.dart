// The widget with a fake renderer: time, background and new runs.
import 'dart:async';
import 'dart:developer' show Timeline;
import 'dart:io';

import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/endless_world.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/run_log.dart';
import 'package:smashwell/render/well/well_view.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../open_world/kits.dart';
import 'fake_renderer.dart';
import 'fake_sim.dart';

const _frame = Duration(microseconds: 16667);

void main() {
  late FakeRenderer renderer;
  setUp(() {
    renderer = FakeRenderer();
    // A file cached in one test never arrives in the next one.
    rootBundle.clear();
  });

  Future<void> show(
    WidgetTester tester,
    GameSim sim, {
    void Function(List<GameEvent>)? onEvents,
    void Function(int stepBegan)? onStepBegan,
    bool ticking = true,
    bool still = false,
    void Function(int liveShards)? onFrame,
    VoidCallback? onFailed,
    RunLog? log,
    KitLibrary? kits,
    int seed = 0,
    Key? key,
  }) async {
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: const Size(800, 600),
          disableAnimations: still,
        ),
        child: TickerMode(
          enabled: ticking,
          child: WellView(
            key: key,
            kits: kits,
            sim: sim,
            seed: seed,
            onEvents: (events, stepBegan) {
              onStepBegan?.call(stepBegan);
              onEvents?.call(events);
            },
            onFrame: onFrame,
            onFailed: onFailed,
            log: log,
            renderer: renderer,
          ),
        ),
      ),
    );
    // Reads the balance file from disk.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }

  Future<void> frames(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(_frame);
    }
  }

  testWidgets('plays 60 steps in a second', (tester) async {
    final sim = FakeSim();
    await show(tester, sim);
    expect(find.text('well'), findsOneWidget);
    await tester.pump();
    final before = sim.state.step;
    await frames(tester, 60);
    expect(sim.state.step - before, 60);
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(microseconds: 11111));
    }
    expect(sim.state.step - before, inInclusiveRange(119, 120));
  });

  testWidgets('a long frame runs 5 steps and is not caught up', (tester) async {
    final sim = FakeSim();
    await show(tester, sim);
    await frames(tester, 3);
    final before = sim.state.step;
    await tester.pump(const Duration(seconds: 2));
    expect(sim.state.step - before, 5);
    await frames(tester, 1);
    expect(sim.state.step - before, 6);
  });

  testWidgets('events arrive after their own step, in slow frames too', (
    tester,
  ) async {
    final sim = ScriptedGameSim(
      Balance.parse(File('assets/config/balance.json').readAsStringSync()),
    );
    final kinds = <Type>{};
    var ended = false;
    await show(
      tester,
      sim,
      onEvents: (events) {
        expect(events, isNotEmpty);
        // Not while widgets are building.
        expect(
          tester.binding.schedulerPhase,
          SchedulerPhase.transientCallbacks,
        );
        final state = sim.state;
        for (final event in events) {
          kinds.add(event.runtimeType);
          switch (event) {
            case PaneBroken(:final paneId, :final releasedShards):
              final pane = state.panes.singleWhere((p) => p.id == paneId);
              expect(releasedShards.every(pane.isReleased), isTrue);
            case GemBroken(:final gemId):
              final gem = state.gems.singleWhere((g) => g.id == gemId);
              expect(gem.isBroken, isTrue);
            case PowerUpCollected(:final powerUpId):
              expect(
                state.powerUps
                    .singleWhere((p) => p.id == powerUpId)
                    .isCollected,
                isTrue,
              );
            case RunEnded():
              ended = true;
            default:
          }
        }
      },
    );
    for (var i = 0; i < 380 && !ended; i++) {
      await tester.pump(const Duration(milliseconds: 84));
    }
    expect(ended, isTrue);
    expect(kinds, hasLength(13));
    expect(renderer.tilt, greaterThan(0));
  });

  testWidgets('a lost focus pauses the run without a jump', (tester) async {
    final sim = FakeSim((state) {
      state
        ..previousCameraDepth = state.cameraDepth
        ..cameraDepth = state.step * 0.1;
      return const [];
    });
    await show(tester, sim);
    await frames(tester, 5);
    await tester.pump(const Duration(milliseconds: 9));
    final before = sim.state.step;
    final camera = renderer.camera;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(renderer.paused, isTrue);
    await tester.pump(const Duration(seconds: 10));
    expect(sim.state.step, before);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(renderer.paused, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(sim.state.step, before, reason: 'the first frame only starts');
    expect(renderer.camera, camera);
    await frames(tester, 1);
    expect(sim.state.step, before + 1);
  });

  testWidgets('stops in the background and goes on without a jump', (
    tester,
  ) async {
    final sim = FakeSim();
    await show(tester, sim);
    await frames(tester, 5);
    final binding = tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    final before = sim.state.step;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(renderer.paused, isTrue);
    await tester.pump(const Duration(seconds: 10));
    expect(sim.state.step, before);
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(renderer.paused, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(sim.state.step, before, reason: 'the first frame only starts');
    await frames(tester, 1);
    expect(sim.state.step, before + 1);
  });

  testWidgets('waits while its TickerMode is off', (tester) async {
    final sim = FakeSim();
    await show(tester, sim, ticking: false);
    await frames(tester, 10);
    expect(sim.state.step, 0);
    expect(renderer.paused, isTrue);
    await show(tester, sim);
    expect(renderer.paused, isFalse);
    await frames(tester, 5);
    expect(sim.state.step, inInclusiveRange(4, 5));
    expect(renderer.cleared, 1, reason: 'the scene is built once');
  });

  testWidgets('a TickerMode pause goes on from the same place', (tester) async {
    final sim = FakeSim((state) {
      state
        ..previousCameraDepth = state.cameraDepth
        ..cameraDepth = state.step * 0.1;
      return const [];
    });
    await show(tester, sim);
    await frames(tester, 9);
    await tester.pump(const Duration(milliseconds: 9));
    final step = sim.state.step;
    final camera = renderer.camera;
    expect(step, greaterThan(5));
    await show(tester, sim, ticking: false);
    expect(renderer.paused, isTrue);
    await tester.pump(const Duration(seconds: 30));
    expect(sim.state.step, step);
    expect(renderer.camera, camera);
    await show(tester, sim);
    expect(renderer.paused, isFalse);
    expect(sim.state.step, step);
    expect(renderer.camera, camera, reason: 'no time was added or lost');
    // Coming back from the background does not end the pause.
    await show(tester, sim, ticking: false);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await frames(tester, 5);
    expect(renderer.paused, isTrue);
    expect(sim.state.step, step);
  });

  testWidgets('events may rebuild the screen with a new run', (tester) async {
    late StateSetter rebuild;
    final next = FakeSim();
    GameSim sim = FakeSim(
      (state) => state.step == 3
          ? const [PowerUpUsed(kind: PowerUpKind.rain)]
          : const [],
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(),
        child: StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return WellView(
              sim: sim,
              seed: 0,
              renderer: renderer,
              onEvents: (_, _) => rebuild(() => sim = next),
            );
          },
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await frames(tester, 20);
    expect(next.state.step, greaterThan(5));
  });

  testWidgets('a new sim starts afresh', (tester) async {
    final first = FakeSim((state) {
      state
        ..previousCameraDepth = state.cameraDepth
        ..cameraDepth += 0.1;
      return const [];
    });
    await show(tester, first);
    await frames(tester, 30);
    expect(renderer.camera, greaterThan(2));
    final steps = first.state.step;
    final second = FakeSim();
    await show(tester, second);
    expect(renderer.camera, 0);
    await frames(tester, 10);
    expect(first.state.step, steps);
    expect(second.state.step, inInclusiveRange(9, 10));
    expect(renderer.cleared, 1);
  });

  testWidgets('a new sim leaves no shards and no started step behind', (
    tester,
  ) async {
    final balance = Balance.parse(
      File('assets/config/balance.json').readAsStringSync(),
    );
    int? shards;
    final first = ScriptedGameSim(balance);
    await show(tester, first, onFrame: (live) => shards = live);
    while (first.state.step < 200) {
      await frames(tester, 1);
    }
    expect(shards, greaterThan(0));
    // Stop most of the way to the next step.
    while (first.state.step < 210) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    await tester.pump(const Duration(milliseconds: 14));
    final next = FakeSim();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(),
        child: TickerMode(
          enabled: true,
          child: WellView(
            sim: next,
            seed: 0,
            onEvents: (_, _) {},
            onFrame: (live) => shards = live,
            renderer: renderer,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1));
    expect(shards, 0);
    await tester.pump(const Duration(milliseconds: 10));
    expect(next.state.step, 0);
    await tester.pump(const Duration(milliseconds: 7));
    expect(next.state.step, 1);
  });

  group('a tap', () {
    Future<TestGesture> touch(WidgetTester tester, Offset place, int finger) =>
        tester.startGesture(place, pointer: finger);

    testWidgets('throws once at the place touched, for every finger', (
      tester,
    ) async {
      final sim = FakeSim();
      await show(tester, sim);
      await frames(tester, 3);
      final a = await touch(tester, const Offset(100, 200), 1);
      // Before either finger lifts.
      final b = await touch(tester, const Offset(300, 400), 2);
      expect(renderer.lookedAt, const [Offset(100, 200), Offset(300, 400)]);
      expect(sim.aims, hasLength(2));
      final aim = sim.aims.first;
      expect(aim.x / aim.depth, closeTo(100, 1e-9));
      expect(aim.z / aim.depth, closeTo(200, 1e-9));
      await a.moveBy(const Offset(50, 50));
      await a.up();
      await b.up();
      await frames(tester, 3);
      expect(sim.aims, hasLength(2));
    });

    testWidgets('does nothing while the run waits or is broken', (
      tester,
    ) async {
      const place = Offset(100, 200);
      final sim = FakeSim(
        (state) => state.step == 20 ? throw StateError('rules') : const [],
      );
      await show(tester, sim, ticking: false);
      await tester.tapAt(place);
      expect(sim.aims, isEmpty);
      await show(tester, sim);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.tapAt(place);
      expect(sim.aims, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.tapAt(place);
      expect(sim.aims, hasLength(1));
      await frames(tester, 25);
      expect(tester.takeException(), isStateError);
      await tester.tapAt(place);
      expect(sim.aims, hasLength(1));
    });
  });

  testWidgets('after the end the glass goes on falling and taps do nothing', (
    tester,
  ) async {
    final live = <int>[];
    final sim = FakeSim((state) {
      if (state.step == 1) state.panes.add(FakePane(id: 1, depth: 2));
      if (state.step != 5) return const [];
      state.panes.single.released.addAll([0, 1]);
      state
        ..previousCameraDepth = 1.9
        ..cameraDepth = 2
        ..phase = RunPhase.ended;
      return const [
        PaneBroken(
          paneId: 1,
          type: PaneType.flat,
          releasedShards: [0, 1],
          cause: BreakCause.crash,
          depth: 2,
          x: 0,
          z: 0,
        ),
      ];
    });
    await show(tester, sim, onFrame: live.add);
    await frames(tester, 8);
    live.clear();
    // The walls are deeper, or above the camera.
    final shards = [
      for (final slot in renderer.slots)
        if (slot.visible && slot.depth >= 2 && slot.depth < 2.95)
          (slot, slot.depth),
    ];
    expect(shards, hasLength(2));
    await frames(tester, 48);
    expect(live, List.filled(48, 2));
    expect(renderer.camera, 2);
    for (final (slot, depth) in shards) {
      expect(slot.visible, isTrue);
      expect(slot.depth, greaterThan(depth + 3), reason: 'it fell');
    }
    await tester.tapAt(const Offset(400, 300));
    expect(sim.aims, isEmpty);
  });

  testWidgets('a pause is in the log of the run', (tester) async {
    final log = RunLog('test', write: (_) {});
    await show(tester, FakeSim(), log: log);
    await frames(tester, 5);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await frames(tester, 5);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await frames(tester, 5);
    // Frames have no numbers and no times in a test.
    final number = tester.binding.platformDispatcher.frameData.frameNumber;
    for (var i = 1; i <= 2; i++) {
      log.addFrame(number: number, finish: i * 16667, build: 1, raster: 1);
    }
    expect(log.line('ended'), endsWith('1 pauses'));
  });

  testWidgets('says when a step began, and logs the shake of its crash', (
    tester,
  ) async {
    const crash = Crashed(
      paneId: 1,
      type: PaneType.flat,
      ballsLost: 8,
      ballsLeft: 22,
    );
    final lines = <String>[];
    final log = RunLog('test', write: lines.add);
    late int inStep;
    int? began;
    final sim = FakeSim((state) {
      if (state.step != 2) return const [];
      inStep = Timeline.now;
      return const [crash];
    });
    final before = Timeline.now;
    await show(tester, sim, log: log, onStepBegan: (at) => began = at);
    while (began == null) {
      await frames(tester, 1);
    }
    expect(began, inInclusiveRange(before, inStep));
    // Frames have no numbers and no times in a test.
    log.addFrame(
      number: tester.binding.platformDispatcher.frameData.frameNumber,
      finish: began! + 21000,
      build: 1,
      raster: 1,
    );
    expect(lines.last, contains('shake drawn 21.0 ms after its step began'));
  });

  testWidgets('each step of a slow frame has its own start time', (
    tester,
  ) async {
    final inStep = <int>[];
    final began = <int>[];
    final sim = FakeSim((state) {
      inStep.add(Timeline.now);
      while (Timeline.now < inStep.last + 1000) {}
      return const [PowerUpUsed(kind: PowerUpKind.rain)];
    });
    await show(tester, sim, onStepBegan: began.add);
    await frames(tester, 3);
    inStep.clear();
    began.clear();
    await tester.pump(_frame * 2);
    expect(began, hasLength(2));
    expect(began[0], lessThanOrEqualTo(inStep[0]));
    expect(began[1], inInclusiveRange(inStep[0] + 1000, inStep[1]));
  });

  testWidgets('warms up before the first picture', (tester) async {
    await show(tester, FakeSim());
    expect(renderer.warmUps, 1);
  });

  group('after an error a new sim starts cleanly:', () {
    var failures = 0;
    SchedulerPhase? phase;
    setUp(() => failures = 0);

    void failed() {
      failures++;
      phase = TestWidgetsFlutterBinding.instance.schedulerPhase;
    }

    /// Steps, draws and passes on events, like any run.
    Future<void> expectPlays(WidgetTester tester) async {
      expect(failures, 1, reason: 'the app is told once');
      expect(
        phase,
        isNot(SchedulerPhase.persistentCallbacks),
        reason: 'must be allowed to rebuild the screen',
      );
      var events = 0;
      var frame = 0;
      final next = FakeSim((state) {
        state
          ..previousCameraDepth = state.cameraDepth
          ..cameraDepth = state.step * 0.1;
        return const [PowerUpUsed(kind: PowerUpKind.rain)];
      });
      await show(
        tester,
        next,
        onEvents: (_) => events++,
        onFrame: (_) => frame++,
      );
      expect(renderer.paused, isFalse);
      await frames(tester, 20);
      expect(tester.takeException(), isNull);
      expect(find.text('well'), findsOneWidget);
      expect(next.state.step, inInclusiveRange(18, 20));
      expect(events, next.state.step);
      expect(frame, greaterThan(18));
      expect(renderer.camera, greaterThan(1.5));
    }

    /// The broken run stays as it is, also after a trip to another app.
    Future<void> expectStopped(WidgetTester tester, GameSim sim) async {
      final step = sim.state.step;
      expect(renderer.paused, isTrue);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await frames(tester, 5);
      expect(tester.takeException(), isNull);
      expect(sim.state.step, step);
      expect(renderer.paused, isTrue);
    }

    testWidgets('onEvents threw', (tester) async {
      final sim = FakeSim(
        (state) => state.step == 5
            ? const [PowerUpUsed(kind: PowerUpKind.rain)]
            : const [],
      );
      await show(
        tester,
        sim,
        onEvents: (_) => throw StateError('app'),
        onFailed: failed,
      );
      await frames(tester, 10);
      expect(tester.takeException(), isStateError);
      expect(sim.state.step, 5);
      await expectStopped(tester, sim);
      await expectPlays(tester);
    });

    testWidgets('a pane without a model came into the run', (tester) async {
      final sim = FakeSim((state) {
        if (state.step == 5) {
          state.panes.add(FakePane(id: 1, depth: 50, pattern: 9));
        }
        return const [];
      });
      await show(tester, sim, onFailed: failed);
      await frames(tester, 10);
      expect(tester.takeException(), isStateError);
      expect(sim.state.step, 5);
      await expectStopped(tester, sim);
      await expectPlays(tester);
    });

    testWidgets('the first run could not be drawn at all', (tester) async {
      final sim = FakeSim();
      sim.state.panes.add(FakePane(id: 1, depth: 50, pattern: 9));
      await show(tester, sim, onFailed: failed);
      expect(tester.takeException(), isStateError);
      await expectStopped(tester, sim);
      await expectPlays(tester);
    });

    testWidgets('a picture could not be drawn', (tester) async {
      final sim = FakeSim();
      await show(tester, sim, onFailed: failed);
      await frames(tester, 5);
      renderer.onDrawFailed!();
      renderer.onDrawFailed!();
      await tester.pump();
      await expectStopped(tester, sim);
      await expectPlays(tester);
    });

    testWidgets('a later run could not be drawn at all', (tester) async {
      await show(tester, FakeSim());
      await frames(tester, 5);
      final sim = FakeSim();
      sim.state.panes.add(FakePane(id: 1, depth: 50, pattern: 9));
      await show(tester, sim, onFailed: failed);
      expect(tester.takeException(), isStateError);
      await expectStopped(tester, sim);
      await expectPlays(tester);
    });

    testWidgets('loading failed', (tester) async {
      renderer.fails = true;
      await show(tester, FakeSim(), onFailed: failed);
      expect(tester.takeException(), isStateError);
      renderer.fails = false;
      await expectPlays(tester);
    });
  });

  // Each state, and the ones on the way back from it.
  for (final (state, way) in [
    (AppLifecycleState.inactive, <AppLifecycleState>[]),
    (AppLifecycleState.hidden, [AppLifecycleState.inactive]),
    (
      AppLifecycleState.paused,
      [AppLifecycleState.hidden, AppLifecycleState.inactive],
    ),
    (AppLifecycleState.detached, <AppLifecycleState>[]),
  ]) {
    testWidgets('a view opened while the app is ${state.name} waits', (
      tester,
    ) async {
      final binding = tester.binding;
      addTearDown(
        () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
      );
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final sim = FakeSim();
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(),
          child: Builder(
            builder: (context) {
              // Changed only now, because a hidden app builds nothing.
              binding.handleAppLifecycleStateChanged(state);
              return WellView(
                sim: sim,
                seed: 0,
                onEvents: (_, _) {},
                renderer: renderer,
              );
            },
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      expect(renderer.cleared, 1, reason: 'loaded');
      expect(renderer.paused, isTrue);
      await frames(tester, 5);
      expect(sim.state.step, 0);
      way.forEach(binding.handleAppLifecycleStateChanged);
      expect(renderer.paused, isTrue);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await frames(tester, 5);
      expect(renderer.paused, isFalse);
      expect(sim.state.step, greaterThan(2));
    });
  }

  group('a run that begins in an open world', () {
    late BorrowedKits source;
    late KitLibrary kits;
    setUp(() {
      source = BorrowedKits({2, 3});
      kits = KitLibrary(source);
    });

    int shown(SceneFinish finish) => renderer.slots
        .where((slot) => slot.visible && slot.look?.finish == finish)
        .length;

    FakeSim runIn(int world) {
      final sim = FakeSim();
      sim.state
        ..world = world
        ..roomStartDepth = 720
        ..roomEndDepth = 858
        ..cameraDepth = 725
        ..previousCameraDepth = 725;
      return sim;
    }

    /// Files are read outside the time of the test.
    Future<void> read(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
    }

    testWidgets('waits for its kit, also in the same view', (tester) async {
      for (final world in [2, 3]) {
        final gate = Completer<void>();
        source.gate = gate.future;
        final sim = runIn(world);
        await show(tester, sim, kits: kits);
        await frames(tester, 5);
        expect(sim.state.step, 0, reason: 'world $world');
        expect(renderer.paused, isTrue);
        await tester.tapAt(const Offset(100, 100));
        expect(sim.aims, isEmpty);
        expect(
          tester.widgetList<ColoredBox>(find.byType(ColoredBox)).last.color,
          WorldLook.open(world).fog,
        );
        gate.complete();
        await read(tester);
        expect(shown(SceneFinish.land), greaterThan(5));
        expect(shown(SceneFinish.wall), 0);
        expect(find.byType(ColoredBox), findsNothing);
        await frames(tester, 5);
        expect(sim.state.step, greaterThan(3));
      }
    });

    testWidgets('of Endless has the worlds of its seed, behind the cover and '
        'in the scene', (tester) async {
      final everyKit = {for (var world = 1; world <= 24; world++) world};
      for (final open in [false, true]) {
        source = BorrowedKits(open ? everyKit : {2});
        kits = KitLibrary(source);
        final fogs = <Color>{};
        // The second run is in the same view.
        for (final seed in [7, 8]) {
          final world = EndlessWorld.of(seed, 1);
          final look = open ? world.place : world.walls;
          fogs.add(look.fog);
          final gate = Completer<void>();
          source.gate = gate.future;
          // A run begins at depth 0, with no world above it.
          final sim = runIn(0);
          sim.state
            ..roomStartDepth = 0
            ..roomEndDepth = 360
            ..cameraDepth = 5
            ..previousCameraDepth = 5;
          await show(tester, sim, kits: kits, seed: seed, key: ValueKey(open));
          if (open) {
            expect(
              tester.widget<ColoredBox>(find.byType(ColoredBox)).color,
              look.fog,
            );
          }
          gate.complete();
          await read(tester);
          expect(find.byType(ColoredBox), findsNothing);
          expect(renderer.fog, look.fog);
          expect(shown(SceneFinish.land), open ? greaterThan(5) : 0);
        }
        expect(fogs, hasLength(2));
      }
    });

    testWidgets('finds its kit in memory after any world', (tester) async {
      await show(tester, runIn(2), kits: kits);
      await read(tester);
      final kit = kits[2];
      expect(kit, isNotNull);
      for (final newView in [false, true]) {
        // The last run went on into another world.
        kits.want(renderer, {3});
        source.files.clear();
        source.gate = Completer<void>().future;
        if (newView) {
          await tester.pumpWidget(const SizedBox());
          expect(kits.loaded, {2});
        }
        await show(tester, runIn(2), kits: kits, key: ValueKey(newView));
        expect(kits[2], same(kit));
        expect(source.files.where((file) => file.startsWith('w02')), isEmpty);
        expect(shown(SceneFinish.land), greaterThan(5));
      }
      // The kit of world 3 never came.
      await tester.pump(KitLibrary.loadLimit);
      expect(tester.takeException(), isA<TimeoutException>());
    });

    testWidgets('lets go of the other kits when the view closes', (
      tester,
    ) async {
      final sim = runIn(2);
      await show(tester, sim, kits: kits);
      await read(tester);
      // Paused, because a last frame would free the kit by itself.
      await show(tester, sim, kits: kits, ticking: false);
      kits.want(renderer, {2, 3});
      await tester.runAsync(() => kits.settled(3));
      for (var i = 0; i < 9; i++) {
        kits.uploadOne(renderer);
      }
      expect(kits.loaded, {2, 3});
      await tester.pumpWidget(const SizedBox());
      expect(kits.loaded, {2});
    });

    testWidgets('is walled if its kit fails, and tries again', (tester) async {
      for (final newView in [false, true]) {
        source.broken.add(2);
        final sim = runIn(2);
        await show(tester, sim, kits: kits, key: ValueKey(newView));
        await read(tester);
        expect(tester.takeException(), isA<FileSystemException>());
        expect(shown(SceneFinish.wall), greaterThan(0));
        expect(shown(SceneFinish.land), 0);
        await frames(tester, 5);
        expect(sim.state.step, greaterThan(3));

        source.broken.clear();
        if (newView) await tester.pumpWidget(const SizedBox());
        final next = runIn(2);
        await show(tester, next, kits: kits, key: ValueKey(newView));
        await read(tester);
        expect(shown(SceneFinish.land), greaterThan(5));
        expect(shown(SceneFinish.wall), 0);
        // For the second time round.
        await show(tester, runIn(1), kits: kits, key: ValueKey(newView));
        expect(kits.loaded, isEmpty);
      }
    });

    testWidgets('begins within 1 s if its kit does not come', (tester) async {
      await show(tester, runIn(1), kits: kits);
      source.gate = Completer<void>().future;
      final sim = runIn(2);
      await show(tester, sim, kits: kits);
      await frames(tester, 58);
      expect(sim.state.step, greaterThan(0));
      expect(shown(SceneFinish.wall), greaterThan(0));
      // The read that never ends.
      await tester.pump(KitLibrary.loadLimit);
      expect(tester.takeException(), isA<TimeoutException>());
    });
  });

  testWidgets('does not shake when animations are turned off', (tester) async {
    const crash = Crashed(
      paneId: 1,
      type: PaneType.flat,
      ballsLost: 8,
      ballsLeft: 0,
    );
    List<GameEvent> crashes(FakeState state) =>
        state.step == 2 ? const [crash] : const [];
    await show(tester, FakeSim(crashes), still: true);
    await frames(tester, 20);
    expect(renderer.tilt, 0);
    await show(tester, FakeSim(crashes));
    await frames(tester, 20);
    expect(renderer.tilt, greaterThan(0));
  });

  testWidgets('reports a run with a pane it cannot draw, at the start', (
    tester,
  ) async {
    final sim = FakeSim();
    sim.state.panes.add(FakePane(id: 1, depth: 50, pattern: 9));
    await show(tester, sim);
    expect(tester.takeException(), isStateError);
    await frames(tester, 5);
    expect(sim.state.step, 0);
  });

  testWidgets('reports a failed start and does not play', (tester) async {
    renderer.fails = true;
    final sim = FakeSim();
    await show(tester, sim);
    expect(tester.takeException(), isStateError);
    await frames(tester, 5);
    expect(sim.state.step, 0);
    expect(find.text('well'), findsNothing);
  });
}

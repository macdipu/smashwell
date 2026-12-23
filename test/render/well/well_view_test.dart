// The widget with a fake renderer: time, background and new runs.
import 'dart:io';

import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/well_view.dart';
import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';

import 'fake_sim.dart';

class _Part implements SceneSlot {
  @override
  String get name => '';
  @override
  bool visible = false;
  @override
  double fade = 1;
  @override
  void moveTo({required double x, required double depth, required double z}) {}
  @override
  void turnTo({required double x, required double y, required double z}) {}
  @override
  void show(SceneModel model, SceneLook look, {int part = 0}) {}
}

class _Model implements SceneModel {
  @override
  List<String> get partNames => const [];
  @override
  int get triangleCount => 0;
  @override
  ({double x, double z}) originOf(int part) => (x: 0, z: 0);
}

class _Renderer implements SceneRenderer {
  bool fails = false;
  double camera = -1;
  double tilt = 0;
  int cleared = 0;

  @override
  bool paused = false;
  @override
  final SceneStats stats = SceneStats();
  @override
  Future<void> initialize() async {
    if (fails) throw StateError('no GPU');
  }

  @override
  Widget buildView() => const Text('well', textDirection: TextDirection.ltr);
  @override
  Future<SceneModel> loadModel(String assetPath) async => _Model();
  @override
  List<ScenePart> add(SceneModel model, SceneLook look) => [_Part()];
  @override
  List<ScenePart> addBatched(
    SceneModel model,
    SceneLook look, {
    int copies = 1,
  }) => List.generate(22, (_) => _Part());
  @override
  List<SceneSlot> addSlots(int count, SceneModel model, SceneLook look) =>
      List.generate(count, (_) => _Part());
  @override
  void clear() => cleared++;
  @override
  void placeCamera({required double depth, double fieldOfView = 60}) =>
      camera = depth;
  @override
  void tiltCamera({required double x, required double z}) =>
      tilt = tilt > x.abs() ? tilt : x.abs();
  @override
  void setFog({
    required Color color,
    required double start,
    required double end,
  }) {}
}

const _frame = Duration(microseconds: 16667);

void main() {
  late _Renderer renderer;
  setUp(() {
    renderer = _Renderer();
    // A file cached in one test never arrives in the next one.
    rootBundle.clear();
  });

  Future<void> show(
    WidgetTester tester,
    GameSim sim, {
    void Function(List<GameEvent>)? onEvents,
    bool ticking = true,
    bool still = false,
    void Function(int liveShards)? onFrame,
  }) async {
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: TickerMode(
          enabled: ticking,
          child: WellView(
            sim: sim,
            onEvents: onEvents ?? (_) {},
            onFrame: onFrame,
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
              renderer: renderer,
              onEvents: (_) => rebuild(() => sim = next),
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
            onEvents: (_) {},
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

  group('after an error a new sim starts cleanly:', () {
    /// Steps, draws and passes on events, like any run.
    Future<void> expectPlays(WidgetTester tester) async {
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
      await show(tester, sim, onEvents: (_) => throw StateError('app'));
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
      await show(tester, sim);
      await frames(tester, 10);
      expect(tester.takeException(), isStateError);
      expect(sim.state.step, 5);
      await expectStopped(tester, sim);
      await expectPlays(tester);
    });

    testWidgets('the first run could not be drawn at all', (tester) async {
      final sim = FakeSim();
      sim.state.panes.add(FakePane(id: 1, depth: 50, pattern: 9));
      await show(tester, sim);
      expect(tester.takeException(), isStateError);
      await expectStopped(tester, sim);
      await expectPlays(tester);
    });

    testWidgets('a later run could not be drawn at all', (tester) async {
      await show(tester, FakeSim());
      await frames(tester, 5);
      final sim = FakeSim();
      sim.state.panes.add(FakePane(id: 1, depth: 50, pattern: 9));
      await show(tester, sim);
      expect(tester.takeException(), isStateError);
      await expectStopped(tester, sim);
      await expectPlays(tester);
    });

    testWidgets('loading failed', (tester) async {
      renderer.fails = true;
      await show(tester, FakeSim());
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
              return WellView(sim: sim, onEvents: (_) {}, renderer: renderer);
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

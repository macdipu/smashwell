// The whole test app with a fake phone and a fake renderer.
import 'dart:ui' show AppLifecycleState, FrameTiming;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/render/engine_test/engine_test_run.dart';
import 'package:smashwell/render/engine_test/engine_test_screen.dart';
import 'package:smashwell/render/engine_test/test_device.dart';
import 'package:smashwell/render/scene_renderer.dart';

class _Part implements ScenePart {
  _Part(this.name);

  @override
  final String name;
  @override
  bool visible = true;
  @override
  double fade = 1;
  @override
  void moveTo({required double x, required double depth, required double z}) {}
  @override
  void turnTo({required double x, required double y, required double z}) {}
}

class _Model implements SceneModel {
  _Model(this.partNames);

  @override
  final List<String> partNames;
  @override
  int get triangleCount => 1;
}

class _Renderer implements SceneRenderer {
  Object? failure;
  final List<double> cameraDepths = [];

  @override
  bool paused = false;
  @override
  final SceneStats stats = SceneStats();

  @override
  Future<void> initialize() async {
    if (failure != null) throw StateError('$failure');
  }

  @override
  Widget buildView() => const SizedBox();
  @override
  Future<SceneModel> loadModel(String assetPath) async => _Model([
    for (var i = 0; i < (assetPath.contains('break') ? 22 : 1); i++) 'part_$i',
  ]);
  @override
  List<ScenePart> add(SceneModel model, SceneLook look) =>
      model.partNames.map(_Part.new).toList();
  @override
  List<ScenePart> addBatched(
    SceneModel model,
    SceneLook look, {
    int copies = 1,
  }) => throw UnimplementedError();
  @override
  void clear() {}
  @override
  void placeCamera({required double depth, double fieldOfView = 60}) =>
      cameraDepths.add(depth);
  @override
  void setFog({
    required Color color,
    required double start,
    required double end,
  }) {}
}

class _Device implements TestDevice {
  final List<bool> screenOn = [];
  final List<String> shared = [];
  int statusCalls = 0;
  int memoryCalls = 0;

  @override
  Future<DeviceInfo> describe() async => const DeviceInfo(
    model: 'Acme One',
    system: 'Android 11',
    chip: 'x',
    memoryMb: 2000,
    gpu: 'x',
    backend: 'x',
    refreshRates: [60],
    isEmulator: false,
  );
  @override
  Future<DeviceStatus> status() async {
    statusCalls++;
    return DeviceStatus(
      refreshRate: 60,
      heat: 'none',
      batteryCelsius: 30.0 + statusCalls,
      batteryPercent: 70,
      charging: false,
      batterySaver: false,
    );
  }

  @override
  Future<MemoryTotals> memory() async {
    memoryCalls++;
    return (total: 200, graphics: 50);
  }

  @override
  Future<void> keepScreenOn({required bool on}) async => screenOn.add(on);
  @override
  Future<void> share(String text) async => shared.add(text);
}

void main() {
  late _Renderer renderer;
  late _Device device;

  setUp(() {
    // It remembers files as futures, which never finish in the next test.
    rootBundle.clear();
    renderer = _Renderer();
    device = _Device();
  });

  Future<void> open(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(720, 1600)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: EngineTestScreen(
          renderer: renderer,
          device: device,
          newRun: () => EngineTestRun(warmUpSeconds: 2, measureSeconds: 120),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  /// Runs at 20 fps, and reports each frame like the engine does.
  Future<void> play(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds * 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      final now = tester.binding.currentSystemFrameTimeStamp.inMicroseconds;
      tester.binding.platformDispatcher.onReportTimings!([
        FrameTiming(
          vsyncStart: now,
          buildStart: now,
          buildFinish: now + 2000,
          rasterStart: now + 2000,
          rasterFinish: now + 7000,
          rasterFinishWallTime: now + 7000,
        ),
      ]);
    }
  }

  void lifecycle(WidgetTester tester, List<AppLifecycleState> states) =>
      states.forEach(tester.binding.handleAppLifecycleStateChanged);

  Finder shows(String text) => find.textContaining(text);

  testWidgets('a full run shows the display and ends with a report', (
    tester,
  ) async {
    await open(tester);
    expect(renderer.paused, isTrue);
    await tester.tap(shows('w01, light'));
    await tester.pump();
    await tester.tap(find.text('Start'));
    await play(tester, 1);
    expect(renderer.paused, isFalse);
    expect(device.screenOn, [true]);
    expect(shows('Warm-up: 0:0'), findsOneWidget);
    await play(tester, 61);
    expect(shows('Measuring: 1:'), findsOneWidget);
    expect(shows('Average fps: 20.0'), findsOneWidget);
    expect(shows('Lowest fps: 20'), findsOneWidget);
    expect(shows('Live shards: 60'), findsOneWidget);
    expect(find.textContaining(RegExp(r'Memory: [1-9]\d* MB')), findsOneWidget);
    expect(device.memoryCalls, 0, reason: 'slow, so not while measuring');
    await play(tester, 62);
    await tester.pumpAndSettle();

    expect(find.text('Test finished'), findsOneWidget);
    expect(renderer.paused, isTrue);
    expect(device.screenOn, [true, false]);
    // At the start, after minute 1 and after minute 2.
    expect(device.statusCalls, 3);

    await tester.tap(find.text('Share'));
    final text = device.shared.single;
    expect(text, contains('World look: w01, light'));
    expect(text, contains('Average fps: 20.0'));
    expect(text, contains('120 s measured'));
    expect(text, contains('Picture: 720 x 1600 px'));
    expect(text, contains('at least 60 live shards'));
    expect(
      text,
      contains(RegExp(r'\n1 \| 20\.0 .*\| 32\n2 \| 20\.0 .*\| 33\n')),
    );

    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await tester.tap(find.text('Copy'));
    expect(copied, text);

    await tester.tap(find.text('Run again'));
    await tester.pump();
    expect(find.text('Start'), findsOneWidget);
  });

  testWidgets('leaving the app starts the test again', (tester) async {
    await open(tester);
    await tester.tap(find.text('Start'));
    await play(tester, 40);
    expect(shows('Measuring'), findsOneWidget);
    lifecycle(tester, [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    await tester.pump(const Duration(minutes: 3));
    lifecycle(tester, [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await play(tester, 1);
    expect(shows('Warm-up'), findsOneWidget);
    expect(shows('Started again: 1'), findsOneWidget);
    expect(renderer.cameraDepths.last, lessThan(15));
    await play(tester, 123);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share'));
    expect(device.shared.single, contains('leaving the app: 1'));
    expect(device.shared.single, contains('Average fps: 20.0'));
    expect(device.shared.single, contains('Slowest frame: 50.0 ms'));
  });

  testWidgets('a phone that cannot start the test shows why', (tester) async {
    renderer.failure = 'no GPU context';
    await open(tester);
    expect(shows('no GPU context'), findsOneWidget);
    await tester.tap(find.text('Share'));
    expect(device.shared.single, contains('Phone: Acme One'));
  });
}

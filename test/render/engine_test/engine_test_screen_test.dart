// The whole test app with a fake phone and a fake renderer.
import 'dart:ui' show AppLifecycleState, FrameTiming, PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/render/engine_test/engine_test_run.dart';
import 'package:smashwell/render/engine_test/engine_test_screen.dart';
import 'package:smashwell/render/engine_test/test_device.dart';
import 'package:smashwell/render/land_mesh.dart';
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
  double size = 1;
  @override
  double? slope;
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
  @override
  ({double x, double up, double z}) originOf(int part) => (x: 0, up: 0, z: 0);
  @override
  double standOff({required double turn, required double free}) =>
      throw UnimplementedError();
  @override
  ({double height, double radius}) get reach => throw UnimplementedError();
  @override
  double? heightAt(double x, double z) => throw UnimplementedError();
}

class _Renderer implements SceneRenderer {
  @override
  SceneModel landShape(LandMesh mesh) => throw UnimplementedError();
  @override
  SceneModel sky() => throw UnimplementedError();
  @override
  void setDaylight(Daylight light) => throw UnimplementedError();
  @override
  SceneModel stars(int count) => throw UnimplementedError();
  @override
  SceneModel sparks(List<double> lengths) => throw UnimplementedError();
  @override
  SceneModel hangingLines(
    List<double> lengths, {
    required double radius,
    required double width,
    required List<double> directions,
  }) => throw UnimplementedError();
  @override
  SceneModel arcs({
    required double radius,
    required double width,
    required double span,
    required List<double> directions,
  }) => throw UnimplementedError();
  @override
  SceneModel ring({required double radius, required double width}) =>
      throw UnimplementedError();
  Object? failure;
  final List<double> cameraDepths = [];

  @override
  bool paused = false;
  @override
  final SceneStats stats = SceneStats()
    ..drawCalls = 190
    ..triangles = 50000;

  @override
  void Function()? onDrawFailed;
  @override
  void warmUp() {}
  @override
  void abandonLoading() {}
  @override
  ({double x, double z}) slopeAt(Offset point) => throw UnimplementedError();

  @override
  Future<void> initialize() async {
    if (failure != null) throw StateError('$failure');
  }

  @override
  Widget buildView() => const SizedBox();
  @override
  Future<SceneModel> loadModel(
    String assetPath, {
    bool openEnds = false,
  }) async => _Model([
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
  List<SceneSlot> addSlots(int count, SceneModel model, SceneLook look) =>
      throw UnimplementedError();
  @override
  Future<List<SceneModel>> readLand(List<Uint8List> files) =>
      throw UnimplementedError();
  @override
  void upload(SceneModel model, {int copies = 1}) => throw UnimplementedError();
  @override
  SceneModel halo(double radius) => throw UnimplementedError();
  @override
  SceneModel grain(double width) => throw UnimplementedError();
  @override
  SceneGroup addGroup(
    SceneModel model,
    SceneLook look, {
    required int copies,
  }) => throw UnimplementedError();
  @override
  void remove(Iterable<ScenePart> parts) => throw UnimplementedError();
  @override
  void clear() {}
  @override
  void tiltCamera({required double x, required double z}) {}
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
  double celsius = 30;
  bool batterySaver = false;
  bool charging = false;
  bool sharesScreen = false;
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
    return DeviceStatus(
      refreshRate: 60,
      heat: 'none',
      batteryCelsius: celsius,
      batteryPercent: 70,
      charging: charging,
      batterySaver: batterySaver,
      displayWidth: 720,
      displayHeight: 1600,
      sharesScreen: sharesScreen,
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
          commit: 'abc1234',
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
          // Each phase differs in its own way, so that a wrong one shows.
          buildFinish: now + 2000,
          rasterStart: now + 3000,
          rasterFinish: now + 7000 + i % 5 * 1000,
          rasterFinishWallTime: now + 7000 + i % 3 * 5000,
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
    device.celsius = 32;
    expect(device.memoryCalls, 0, reason: 'slow, so not while measuring');
    await play(tester, 2);
    device.celsius = 33;
    await play(tester, 60);
    await tester.pumpAndSettle();

    expect(find.text('Test finished'), findsOneWidget);
    expect(renderer.paused, isTrue);
    expect(device.screenOn, [true, false]);

    await tester.tap(find.text('Share'));
    final text = device.shared.single;
    expect(text, contains('World look: w01, light'));
    expect(text, contains('Average fps: 20.0'));
    expect(text, contains('120 s measured'));
    // Finish times alternate by 1 ms: four steps up, then one back.
    expect(text, contains('Slowest frame: 51.0 ms'));
    expect(text, contains('Average work: UI 2.0 ms, raster 6.0 ms'));
    expect(text, contains('190 to 190 draw calls, up to 50000 triangles'));
    expect(text, contains('- shorter than 5 minutes'));
    expect(text, isNot(contains('errors while running')));
    expect(text, isNot(contains('covered the app while')));
    expect(text, contains('Picture: 720 x 1600 px'));
    expect(text, contains('at least 60 live shards'));
    expect(
      text,
      contains(
        RegExp(
          r'\n1 \| 20\.0 .*\| 32 \| 60 \| no\n2 \| 20\.0 .*\| 33 \| 60 \| no\n',
        ),
      ),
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
    expect(device.shared.single, contains('Slowest frame: 51.0 ms'));
  });

  Future<String> finishAndShare(WidgetTester tester) async {
    await play(tester, 124);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share'));
    return device.shared.single;
  }

  testWidgets('something over the app is counted and spoils the run', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Start'));
    await play(tester, 10);
    lifecycle(tester, [AppLifecycleState.inactive, AppLifecycleState.resumed]);
    final text = await finishAndShare(tester);
    expect(text, contains('Covered by something while measuring: 1'));
    expect(text, contains('- something covered the app while measuring'));
    expect(text, contains('leaving the app: 0'));
  });

  testWidgets('errors while running are in the report', (tester) async {
    await open(tester);
    await tester.tap(find.text('Start'));
    await play(tester, 5);
    FlutterError.reportError(
      FlutterErrorDetails(exception: StateError('drawing broke')),
    );
    expect(tester.takeException(), isStateError);
    final onError = PlatformDispatcher.instance.onError!;
    expect(onError(StateError('nobody waited'), StackTrace.empty), isFalse);
    final text = await finishAndShare(tester);
    expect(text, contains('- errors while running'));
    expect(text, contains('Errors: 2\n'));
    expect(text, contains('drawing broke'));
    expect(text, contains('nobody waited'));
  });

  testWidgets('the start page warns about what would spoil a run', (
    tester,
  ) async {
    device
      ..batterySaver = true
      ..charging = true
      ..sharesScreen = true;
    await open(tester);
    expect(shows('A run now would not count'), findsOneWidget);
    expect(shows('- battery saver on'), findsOneWidget);
    expect(shows('- charger connected'), findsOneWidget);
    expect(shows('- not using the full screen'), findsOneWidget);
    expect(find.text('Start anyway'), findsOneWidget);
    // It notices when the owner puts things right.
    device
      ..batterySaver = false
      ..charging = false
      ..sharesScreen = false;
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(shows('would not count'), findsNothing);
    expect(find.text('Start'), findsOneWidget);
  });

  testWidgets('split screen for a moment is found in the report', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Start'));
    await play(tester, 70);
    tester.view.physicalSize = const Size(720, 800);
    await play(tester, 3);
    tester.view.physicalSize = const Size(720, 1600);
    final text = await finishAndShare(tester);
    expect(text, contains('Picture: 720 x 800 px'));
    expect(text, contains('- not using the full screen'));
  });

  testWidgets('a phone that cannot start the test shows why', (tester) async {
    renderer.failure = 'no GPU context';
    await open(tester);
    expect(shows('no GPU context'), findsOneWidget);
    await tester.tap(find.text('Share'));
    expect(device.shared.single, contains('Phone: Acme One'));
  });
}

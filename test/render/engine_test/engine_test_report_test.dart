// The expected text has long lines.
// ignore_for_file: lines_longer_than_80_chars
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/engine_test/engine_test_report.dart';
import 'package:smashwell/render/engine_test/engine_test_run.dart';
import 'package:smashwell/render/engine_test/frame_log.dart';
import 'package:smashwell/render/engine_test/test_device.dart';

FrameSummary _summary({double fps = 59.9, int? lowest = 57, double s = 60}) =>
    FrameSummary(
      seconds: s,
      frames: (fps * s).round(),
      averageFps: fps,
      lowestFps: lowest,
      onePercentWorstMs: 18.26,
      worstMs: 41,
      framesOver22Ms: 3,
      averageBuildMs: 4.04,
      averageRasterMs: 6.5,
    );

const _phone = DeviceInfo(
  model: 'Acme One (one)',
  system: 'Android 11 (API 30), arm64-v8a',
  chip: 'mt6765',
  memoryMb: 2800,
  gpu: 'PowerVR Rogue GE8320, OpenGL ES 3.2',
  backend: 'Impeller rendering backend (OpenGLES).',
  refreshRates: [60, 90],
  isEmulator: false,
);

DeviceStatus _status(
  double celsius,
  String heat, {
  bool charging = false,
  bool batterySaver = false,
  bool sharesScreen = false,
  double refreshRate = 60,
}) => DeviceStatus(
  refreshRate: refreshRate,
  heat: heat,
  batteryCelsius: celsius,
  batteryPercent: 80,
  charging: charging,
  batterySaver: batterySaver,
  displayWidth: 720,
  displayHeight: 1600,
  sharesScreen: sharesScreen,
);

SceneCount _scene({int shards = 60, int drawCalls = 200}) =>
    SceneCount()..add(shards: shards, drawCalls: drawCalls, triangles: 45000);

EngineTestReport _report({
  DeviceInfo device = _phone,
  String buildMode = 'release',
  double seconds = 300,
  String commit = 'abc1234',
  int focusLosses = 0,
  SceneCount? scene,
  int width = 720,
  int height = 1600,
  List<DeviceStatus?>? statuses,
  MemoryTotals? memory = (total: 210, graphics: 90),
  List<String> errors = const [],
}) => EngineTestReport(
  finishedAt: DateTime(2026, 12, 24, 9, 5, 7),
  buildMode: buildMode,
  commit: commit,
  runNumber: 1,
  world: 'w03, dark',
  device: device,
  width: width,
  height: height,
  warmUpSeconds: 10,
  interruptions: 1,
  focusLosses: focusLosses,
  panes: 10,
  scene: scene ?? _scene(),
  sceneByMinute: [_scene(), _scene()],
  total: _summary(s: seconds, lowest: 52),
  minutes: [_summary(), _summary(fps: 55.04, lowest: 52)],
  memoryByMinute: const [150 * 1024 * 1024, 151 * 1024 * 1024],
  statuses:
      statuses ??
      [_status(29, 'none'), _status(31.5, 'none'), _status(36, 'light')],
  memory: memory,
  errors: errors,
);

void main() {
  test('the text holds everything the owner sends back', () {
    expect('${_report()}', '''
SMASHWELL ENGINE TEST
Valid run for gate 1: yes
(Valid means it may be judged, not that the gate passed.)
Finished: 2026-12-24T09:05:07
Build: release, commit abc1234
Phone: Acme One (one)
System: Android 11 (API 30), arm64-v8a
Chip: mt6765, 2800 MB memory
GPU: PowerVR Rogue GE8320, OpenGL ES 3.2
Graphics: Impeller rendering backend (OpenGLES).
Picture: 720 x 1600 px
Display: 720 x 1600 px, 60 Hz (offers 60, 90)
World look: w03, dark
Run: 1 since the app opened, 10 s warm-up, 300 s measured
Started again after leaving the app: 1
Covered by something while measuring: 0
Battery: 80%, 29 to 36 C, charging no, saver no
Scene: 10 panes, at least 60 live shards, 200 to 200 draw calls, up to 45000 triangles

RESULT
Average fps: 59.9
Lowest fps in any second: 52
Slowest frame: 41.0 ms
99% of frames within: 18.3 ms
Frames over 22 ms: 3 of 17970
Average work: UI 4.0 ms, raster 6.5 ms
Memory after the run: 210 MB, of which graphics 90 MB

BY MINUTE
min | avg fps | lowest | 99% ms | worst ms | over 22 ms | UI ms | raster ms | shards | draws | process MB | heat | battery C | Hz | saver
1 | 59.9 | 57 | 18.3 | 41.0 | 3 | 4.0 | 6.5 | 60 | 200 | 150 | none | 31.5 | 60 | no
2 | 55.0 | 52 | 18.3 | 41.0 | 3 | 4.0 | 6.5 | 60 | 200 | 151 | light | 36 | 60 | no

Errors: none
END''');
  });

  test('a run that cannot count for gate 1 says so at the top', () {
    const emulator = DeviceInfo(
      model: 'sdk',
      system: '',
      chip: '',
      memoryMb: 0,
      gpu: '',
      backend: '',
      refreshRates: [],
      isEmulator: true,
    );
    final text =
        '${_report(device: emulator, buildMode: 'debug', seconds: 20, errors: ['boom'])}';
    expect(text.split('\n').sublist(1, 6), [
      'Valid run for gate 1: NO',
      '- emulator, not a phone',
      '- debug build, not release',
      '- shorter than 5 minutes',
      '- errors while running',
    ]);
    expect(text, isNot(contains('gate 1: yes')));
    expect(text, contains('Errors: 1\nboom\nEND'));
  });

  test('answers the phone did not give are marked, not made up', () {
    final text = '${_report(statuses: [null, null, null], memory: null)}';
    expect(text, contains('Display: ? px, ? Hz'));
    expect(text, contains('Memory after the run: unknown'));
    expect(text, contains('| 150 | ? | ? | ? | ?\n'));
    expect(text, contains('Valid run for gate 1: NO'));
  });

  test('each thing that spoils a run is named', () {
    final fine = _status(30, 'none');
    List<String> onePhone(DeviceStatus bad, int at) => _report(
      statuses: [
        for (var i = 0; i < 3; i++)
          if (i == at) bad else fine,
      ],
    ).problems;
    // At the start, in the middle or at the end.
    for (var at = 0; at < 3; at++) {
      expect(onePhone(_status(30, 'none', batterySaver: true), at), [
        'battery saver on',
      ]);
      expect(onePhone(_status(30, 'none', charging: true), at), [
        'charger connected',
      ]);
      expect(onePhone(_status(30, 'none', sharesScreen: true), at), [
        'not using the full screen',
      ]);
    }
    expect(_report(commit: '').problems, ['the build does not say its commit']);
    expect(_report(focusLosses: 1).problems, [
      'something covered the app while measuring',
    ]);
    expect(_report(scene: _scene(shards: 59)).problems, [
      'fewer than 60 live shards',
    ]);
    expect(_report(scene: _scene(drawCalls: 0)).problems, [
      'nothing was drawn',
    ]);
    expect(_report(scene: SceneCount()).problems, hasLength(2));
    expect(_report(statuses: [fine, null, fine]).problems, [
      'the phone did not always answer about battery and screen',
    ]);
    expect(_report(statuses: []).problems, hasLength(1));
    expect(_report(buildMode: 'profile').problems, [
      'profile build, not release',
    ]);
  });

  test('a run is long enough from exactly 300 s', () {
    expect(_report(seconds: 299.9).problems, ['shorter than 5 minutes']);
    expect(_report().problems, isEmpty);
  });

  test('a cut picture is flagged, but not bars and cut-outs', () {
    // A full screen with a cut-out of 50 dp, a status bar of 24 dp and three
    // buttons of 48 dp, on the 720 x 1600 display above at 2 pixels a dp.
    expect(_report(height: 1600 - 2 * (50 + 24 + 48)).problems, isEmpty);
    // The same on the shortest screen, 640 dp.
    const short = DeviceStatus(
      refreshRate: 60,
      heat: 'none',
      batteryCelsius: 30,
      batteryPercent: 50,
      charging: false,
      batterySaver: false,
      displayWidth: 720,
      displayHeight: 1280,
      sharesScreen: false,
    );
    expect(phoneProblems(short, width: 720, height: 1280 - 244), isEmpty);
    for (final (width, height) in [(720, 800), (720, 1100), (360, 1600)]) {
      expect(_report(width: width, height: height).problems, [
        'not using the full screen',
      ]);
    }
  });
}

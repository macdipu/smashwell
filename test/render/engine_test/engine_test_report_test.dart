// The expected text has long lines.
// ignore_for_file: lines_longer_than_80_chars
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/engine_test/engine_test_report.dart';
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

DeviceStatus _status(double celsius, String heat) => DeviceStatus(
  refreshRate: 60,
  heat: heat,
  batteryCelsius: celsius,
  batteryPercent: 80,
  charging: false,
  batterySaver: false,
);

EngineTestReport _report({
  DeviceInfo device = _phone,
  String buildMode = 'release',
  double seconds = 300,
  List<DeviceStatus?>? statuses,
  MemoryTotals? memory = (total: 210, graphics: 90),
  List<String> errors = const [],
}) => EngineTestReport(
  finishedAt: DateTime(2026, 12, 24, 9, 5, 7),
  buildMode: buildMode,
  commit: 'abc1234',
  runNumber: 1,
  world: 'w03, dark',
  device: device,
  width: 720,
  height: 1600,
  warmUpSeconds: 10,
  interruptions: 1,
  focusLosses: 0,
  panes: 10,
  fewestShards: 60,
  drawCalls: 200,
  triangles: 45000,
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
Finished: 2026-12-24T09:05:07
Build: release, commit abc1234
Phone: Acme One (one)
System: Android 11 (API 30), arm64-v8a
Chip: mt6765, 2800 MB memory
GPU: PowerVR Rogue GE8320, OpenGL ES 3.2
Graphics: Impeller rendering backend (OpenGLES).
Picture: 720 x 1600 px
Display: 60 Hz (offers 60, 90)
World look: w03, dark
Run: 1 since the app opened, 10 s warm-up, 300 s measured
Started again after leaving the app: 1
Covered by something while measuring: 0
Battery: 80%, 29 to 36 C, charging no, saver no
Scene: 10 panes, at least 60 live shards, 200 draw calls, 45000 triangles

RESULT
Average fps: 59.9
Lowest fps in any second: 52
Slowest frame: 41.0 ms
99% of frames within: 18.3 ms
Frames over 22 ms: 3 of 17970
Average work: UI 4.0 ms, raster 6.5 ms
Memory after the run: 210 MB, of which graphics 90 MB

BY MINUTE
min | avg fps | lowest | 99% ms | worst ms | over 22 ms | process MB | heat | battery C
1 | 59.9 | 57 | 18.3 | 41.0 | 3 | 150 | none | 31.5
2 | 55.0 | 52 | 18.3 | 41.0 | 3 | 151 | light | 36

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
    expect(
      text.split('\n')[1],
      'DOES NOT COUNT FOR GATE 1: emulator, not a phone, debug build, not '
      'release, shorter than 5 minutes, errors while running',
    );
    expect(text, contains('Errors: 1\nboom\nEND'));
  });

  test('answers the phone did not give are marked, not made up', () {
    final text = '${_report(statuses: [null, null, null], memory: null)}';
    expect(text, contains('Display: ? Hz'));
    expect(text, contains('Memory after the run: unknown'));
    expect(text, contains('| 150 | ? | ?\n'));
  });
}

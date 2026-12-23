import 'package:smashwell/render/engine_test/frame_log.dart';
import 'package:smashwell/render/engine_test/test_device.dart';

/// Everything the owner sends back after a run, as plain text.
class EngineTestReport {
  const EngineTestReport({
    required this.finishedAt,
    required this.buildMode,
    required this.commit,
    required this.runNumber,
    required this.world,
    required this.device,
    required this.width,
    required this.height,
    required this.warmUpSeconds,
    required this.interruptions,
    required this.focusLosses,
    required this.panes,
    required this.fewestShards,
    required this.drawCalls,
    required this.triangles,
    required this.total,
    required this.minutes,
    required this.memoryByMinute,
    required this.statuses,
    required this.memory,
    required this.errors,
  });

  final DateTime finishedAt;
  final String buildMode;
  final String commit;

  /// Runs since the app was opened. A later run starts on a warmer phone.
  final int runNumber;
  final String world;
  final DeviceInfo device;

  /// Size of the drawn picture in pixels.
  final int width;
  final int height;
  final int warmUpSeconds;
  final int interruptions;
  final int focusLosses;
  final int panes;
  final int? fewestShards;
  final int drawCalls;
  final int triangles;
  final FrameSummary total;
  final List<FrameSummary> minutes;

  /// Bytes, one for each minute.
  final List<int> memoryByMinute;

  /// At the start, then after each minute. Null where the phone did not answer.
  final List<DeviceStatus?> statuses;

  /// After the run. Null if the phone did not answer.
  final MemoryTotals? memory;
  final List<String> errors;

  /// Why this run says nothing about gate 1. Empty if it may count.
  List<String> get notForGate => [
    if (device.isEmulator) 'emulator, not a phone',
    if (buildMode != 'release') '$buildMode build, not release',
    if (total.seconds < 300) 'shorter than 5 minutes',
    if (errors.isNotEmpty) 'errors while running',
  ];

  @override
  String toString() {
    final notes = notForGate;
    final first = statuses.firstOrNull;
    final last = statuses.lastOrNull;
    final display = _change(first, last, (s) => _short(s.refreshRate));
    final percent = _change(first, last, (s) => '${s.batteryPercent}');
    final celsius = _change(first, last, (s) => _short(s.batteryCelsius));
    final charging = _change(first, last, (s) => _yes(s.charging));
    final saver = _change(first, last, (s) => _yes(s.batterySaver));
    final offers = device.refreshRates.map(_short).join(', ');
    final afterRun = switch (memory) {
      (:final total, :final graphics) =>
        '$total MB, of which graphics $graphics MB',
      null => 'unknown',
    };
    final text = StringBuffer()..writeln('SMASHWELL ENGINE TEST');
    if (notes.isNotEmpty) {
      text.writeln('DOES NOT COUNT FOR GATE 1: ${notes.join(', ')}');
    }
    text
      ..writeln('Finished: ${finishedAt.toIso8601String().substring(0, 19)}')
      ..writeln('Build: $buildMode, commit $commit')
      ..writeln('Phone: ${device.model}')
      ..writeln('System: ${device.system}')
      ..writeln('Chip: ${device.chip}, ${device.memoryMb} MB memory')
      ..writeln('GPU: ${device.gpu}')
      ..writeln('Graphics: ${device.backend}')
      ..writeln('Picture: $width x $height px')
      ..writeln('Display: $display Hz (offers $offers)')
      ..writeln('World look: $world')
      ..writeln(
        'Run: $runNumber since the app opened, $warmUpSeconds s warm-up, '
        '${_short(total.seconds)} s measured',
      )
      ..writeln('Started again after leaving the app: $interruptions')
      ..writeln('Covered by something while measuring: $focusLosses')
      ..writeln(
        'Battery: $percent%, $celsius C, charging $charging, saver $saver',
      )
      ..writeln(
        'Scene: $panes panes, at least ${fewestShards ?? '?'} live shards, '
        '$drawCalls draw calls, $triangles triangles',
      )
      ..writeln()
      ..writeln('RESULT')
      ..writeln('Average fps: ${total.averageFps.toStringAsFixed(1)}')
      ..writeln('Lowest fps in any second: ${total.lowestFps ?? '?'}')
      ..writeln('Slowest frame: ${_ms(total.worstMs)} ms')
      ..writeln('99% of frames within: ${_ms(total.onePercentWorstMs)} ms')
      ..writeln('Frames over 22 ms: ${total.framesOver22Ms} of ${total.frames}')
      ..writeln(
        'Average work: UI ${_ms(total.averageBuildMs)} ms, '
        'raster ${_ms(total.averageRasterMs)} ms',
      )
      ..writeln('Memory after the run: $afterRun')
      ..writeln()
      ..writeln('BY MINUTE')
      ..writeln(
        'min | avg fps | lowest | 99% ms | worst ms | over 22 ms | process MB '
        '| heat | battery C',
      );
    for (final (i, minute) in minutes.indexed) {
      final status = statuses.elementAtOrNull(i + 1);
      text.writeln(
        [
          i + 1,
          minute.averageFps.toStringAsFixed(1),
          minute.lowestFps ?? '?',
          _ms(minute.onePercentWorstMs),
          _ms(minute.worstMs),
          minute.framesOver22Ms,
          memoryByMinute[i] ~/ (1024 * 1024),
          status?.heat ?? '?',
          if (status == null) '?' else _short(status.batteryCelsius),
        ].join(' | '),
      );
    }
    text
      ..writeln()
      ..writeln('Errors: ${errors.isEmpty ? 'none' : errors.length}');
    errors.forEach(text.writeln);
    text.write('END');
    return text.toString();
  }

  static String _change(
    DeviceStatus? first,
    DeviceStatus? last,
    String Function(DeviceStatus) read,
  ) {
    final before = first == null ? '?' : read(first);
    final after = last == null ? '?' : read(last);
    return before == after ? before : '$before to $after';
  }

  static String _yes(bool value) => value ? 'yes' : 'no';

  static String _ms(double value) => value.toStringAsFixed(1);

  /// One decimal, or none if it would be 0.
  static String _short(double value) {
    final text = value.toStringAsFixed(1);
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }
}

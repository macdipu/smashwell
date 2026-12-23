import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/render/engine_test/engine_test_run.dart';

/// What the display shows. Null means not known yet.
class PerformanceNumbers {
  const PerformanceNumbers({
    this.phase = RunPhase.ready,
    this.secondsLeft = 0,
    this.averageFps,
    this.lowestFps,
    this.memoryBytes = 0,
    this.liveShards = 0,
    this.interruptions = 0,
  });

  final RunPhase phase;
  final double secondsLeft;
  final double? averageFps;
  final int? lowestFps;
  final int memoryBytes;
  final int liveShards;
  final int interruptions;
}

/// Average fps, lowest fps, memory and live shards, once a second.
class PerformanceDisplay extends StatelessWidget {
  const PerformanceDisplay({required this.numbers, super.key});

  final ValueListenable<PerformanceNumbers> numbers;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xCC000000),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: ValueListenableBuilder(
          valueListenable: numbers,
          builder: (context, now, _) => Text(
            [
              switch (now.phase) {
                RunPhase.warmUp => 'Warm-up: ${_time(now.secondsLeft)} left',
                RunPhase.measuring =>
                  'Measuring: ${_time(now.secondsLeft)} left',
                RunPhase.interrupted => 'Interrupted',
                RunPhase.ready || RunPhase.finished => 'Preparing the result',
              },
              'Average fps: ${now.averageFps?.toStringAsFixed(1) ?? '-'}',
              'Lowest fps: ${now.lowestFps ?? '-'}',
              'Memory: ${now.memoryBytes ~/ (1024 * 1024)} MB',
              'Live shards: ${now.liveShards}',
              if (now.interruptions > 0)
                'Started again: ${now.interruptions}, because the app was left',
            ].join('\n'),
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ),
    );
  }

  static String _time(double seconds) {
    final whole = seconds.ceil().clamp(0, 5999);
    return '${whole ~/ 60}:${(whole % 60).toString().padLeft(2, '0')}';
  }
}

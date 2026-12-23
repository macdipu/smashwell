import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/engine_test/frame_log.dart';

const _second = 1000000;

/// Adds frames at a steady rate, the first one step after [from].
void _steady(FrameLog log, {required int from, required int to, int fps = 60}) {
  for (var i = 1; from + i * _second / fps <= to; i++) {
    log.add(
      finish: from + (i * _second / fps).round(),
      build: 2000,
      raster: 5000,
    );
  }
}

/// Counts every window that starts at a multiple of [step].
int _slowLowest(List<int> frames, int from, int to, {int step = 1}) {
  var lowest = 1 << 30;
  for (var start = from; start + _second <= to; start += step) {
    final count = frames.where((f) => f > start && f <= start + _second).length;
    if (count < lowest) lowest = count;
  }
  return lowest;
}

void main() {
  test('a steady 60 fps gives 60 everywhere', () {
    final log = FrameLog();
    _steady(log, from: 0, to: 10 * _second);
    final summary = log.summary(0, 10 * _second);
    expect(summary.seconds, 10);
    expect(summary.frames, 600);
    expect(summary.averageFps, 60);
    // A window that starts just after a frame may hold 59, from rounding.
    expect(summary.lowestFps, inInclusiveRange(59, 60));
    expect(summary.worstMs, closeTo(16.667, 0.01));
    expect(summary.onePercentWorstMs, closeTo(16.667, 0.01));
    expect(summary.framesOver22Ms, 0);
    expect(summary.averageBuildMs, 2);
    expect(summary.averageRasterMs, 5);
  });

  test('one slow second shows in the lowest fps, not only the average', () {
    final log = FrameLog();
    _steady(log, from: 0, to: 4 * _second);
    _steady(log, from: 4 * _second, to: 5 * _second, fps: 30);
    _steady(log, from: 5 * _second, to: 10 * _second);
    final summary = log.summary(0, 10 * _second);
    expect(summary.averageFps, 57);
    expect(summary.lowestFps, 30);
    expect(summary.framesOver22Ms, 30);
    expect(summary.worstMs, closeTo(33.33, 0.01));
  });

  test('a freeze of over a second gives a lowest fps of 0', () {
    final log = FrameLog();
    _steady(log, from: 0, to: 2 * _second);
    _steady(log, from: 4 * _second, to: 6 * _second);
    expect(log.lowestFps(0, 6 * _second), 0);
    expect(log.summary(0, 6 * _second).worstMs, greaterThan(2000));
  });

  test('a freeze at the very end or start counts', () {
    final end = FrameLog();
    _steady(end, from: 0, to: 2 * _second);
    expect(end.lowestFps(0, 4 * _second), 0);
    final start = FrameLog();
    _steady(start, from: 2 * _second, to: 4 * _second);
    expect(start.lowestFps(0, 4 * _second), 0);
  });

  test('the lowest fps matches a slow count of all windows', () {
    final log = FrameLog();
    final frames = <int>[];
    var time = 0;
    // Uneven gaps from 8 to 48 ms, the same on every run.
    for (var i = 0; time < 5 * _second; i++) {
      time += 8000 + (i * 7919 + i * i * 31) % 41 * 1000;
      frames.add(time);
      log.add(finish: time, build: 0, raster: 0);
    }
    const from = 500000;
    const to = 5 * _second;
    // All times are whole milliseconds, so other starts give nothing new.
    expect(log.lowestFps(from, to), _slowLowest(frames, from, to, step: 1000));
  });

  test('frames outside the stretch are left out', () {
    final log = FrameLog();
    _steady(log, from: 0, to: 2 * _second, fps: 10);
    _steady(log, from: 2 * _second, to: 4 * _second);
    _steady(log, from: 4 * _second, to: 6 * _second, fps: 10);
    final summary = log.summary(2 * _second, 4 * _second);
    expect(summary.frames, 120);
    expect(summary.averageFps, 60);
    expect(summary.framesOver22Ms, 0);
  });

  test('a wait counts as slow from just over 22 ms', () {
    final log = FrameLog();
    var time = 0;
    for (final gap in [10000, 21999, 22000, 22001, 30000]) {
      time += gap;
      log.add(finish: time, build: 0, raster: 0);
    }
    expect(log.summary(0, time).framesOver22Ms, 2);
  });

  test('99% of frames are within the 99% time, and 1% are not', () {
    double onePercentWorst({required int slow}) {
      final log = FrameLog()..add(finish: 0, build: 0, raster: 0);
      var time = 0;
      for (var i = 0; i < 1000; i++) {
        time += i < slow ? 40000 : 16000;
        log.add(finish: time, build: 0, raster: 0);
      }
      return log.summary(0, time).onePercentWorstMs;
    }

    expect(onePercentWorst(slow: 10), 16);
    expect(onePercentWorst(slow: 11), 40);
  });

  test('a freeze across the end counts as the slowest frame', () {
    final log = FrameLog();
    _steady(log, from: 0, to: 2 * _second);
    log.add(finish: 5 * _second, build: 0, raster: 0);
    final summary = log.summary(0, 3 * _second);
    expect(summary.worstMs, 3000);
    // It finished later, so it is not one of this stretch's frames.
    expect(summary.frames, 120);
    expect(summary.framesOver22Ms, 0);
    expect(log.summary(3 * _second, 5 * _second).worstMs, 3000);
  });

  test('empty and short stretches do not fail', () {
    final log = FrameLog();
    expect(log.lastFinish, isNull);
    final empty = log.summary(0, 0);
    expect(empty.frames, 0);
    expect(empty.averageFps, 0);
    expect(empty.lowestFps, isNull);
    expect(empty.worstMs, 0);
    _steady(log, from: 0, to: _second ~/ 2);
    expect(log.lowestFps(0, _second ~/ 2), isNull);
  });

  test('it grows past its first size and can be cleared', () {
    final log = FrameLog();
    _steady(log, from: 0, to: 600 * _second, fps: 120);
    expect(log.length, 72000);
    expect(log.averageFps(0, 600 * _second), 120);
    log.clear();
    expect(log.length, 0);
    expect(log.lastFinish, isNull);
  });
}

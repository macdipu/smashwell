import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/analytics/frame_rates.dart';

/// A frame that was on the screen at [finish], in microseconds.
FrameTiming timing(int number, int finish) => FrameTiming(
  vsyncStart: finish - 10000,
  buildStart: finish - 9000,
  buildFinish: finish - 6000,
  rasterStart: finish - 5000,
  rasterFinish: finish,
  rasterFinishWallTime: finish,
  frameNumber: number,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FrameRates rates;
  late int clock;

  setUp(() {
    rates = FrameRates();
    clock = 5000000;
  });
  tearDown(() => rates.stop());

  void play(int from, int to) {
    for (var number = from; number < to; number++) {
      rates.frame(number);
    }
  }

  void time(int from, int to, {int gap = 20000}) =>
      PlatformDispatcher.instance.onReportTimings!([
        for (var number = from; number < to; number++)
          timing(number, clock += gap),
      ]);

  test('gives the average and the fewest frames in any second', () {
    play(1, 200);
    time(1, 101);
    time(101, 126, gap: 40000);
    time(126, 200);
    final (:average, :lowest) = rates.result!;
    // 198 gaps in 1.98 + 1 + 1.48 s.
    expect(average, closeTo(198 / 4.46, 0.01));
    expect(lowest, 25);
  });

  test('leaves out a pause and the frames before the run', () {
    time(1, 50, gap: 100000);
    play(50, 150);
    rates.pause();
    play(180, 280);
    time(50, 150);
    // The panel over the run, with a long wait in it.
    time(150, 180, gap: 500000);
    time(180, 280);
    final (:average, :lowest) = rates.result!;
    expect(average, closeTo(50, 0.3));
    expect(lowest, greaterThanOrEqualTo(49));
  });

  test('a pause is left out also when the frame after it is timed alone', () {
    play(1, 101);
    time(1, 101);
    clock += 60000000;
    rates.pause();
    // Back before Flutter drew the panel, so no number is missing.
    play(101, 102);
    time(101, 102);
    play(102, 211);
    time(102, 211);
    final (:average, :lowest) = rates.result!;
    expect(average, closeTo(50, 0.3));
    expect(lowest, greaterThanOrEqualTo(49));
  });

  test('a pause is left out also when no times come for the frame after '
      'it', () {
    play(1, 101);
    time(1, 101);
    clock += 60000000;
    rates.pause();
    play(110, 211);
    time(111, 211);
    expect(rates.result!.average, closeTo(50, 0.3));
    expect(rates.result!.lowest, greaterThanOrEqualTo(49));
  });

  test('numbers that Flutter leaves out are slow frames, not pauses', () {
    for (var number = 1; number < 200; number += 3) {
      play(number, number + 1);
      time(number, number + 1, gap: 60000);
    }
    expect(rates.result!.average, closeTo(1000 / 60, 0.01));
    expect(rates.result!.lowest, 16);
  });

  test('frames without times yet are left out', () {
    play(1, 200);
    time(1, 101);
    expect(rates.result!.average, closeTo(50, 0.01));
  });

  test('has no result without a whole second', () {
    expect(rates.result, isNull);
    play(1, 100);
    expect(rates.result, isNull);
    time(1, 40);
    expect(rates.result, isNull);
  });
}

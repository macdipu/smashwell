import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/well/frame_clock.dart';

void main() {
  for (final (name, frames) in [
    ('60 Hz', [16667]),
    ('90 Hz', [11111]),
    ('120 Hz', [8333]),
    ('uneven', [16667, 9000, 33400, 11111, 25000, 400, 70000]),
  ]) {
    test('$name: steps and the part between them add up to the time', () {
      final clock = FrameClock();
      var steps = 0;
      var time = 0;
      for (var i = 0; i < 5000; i++) {
        final frame = frames[i % frames.length];
        time += frame;
        steps += clock.advance(Duration(microseconds: frame));
        expect(clock.alpha, inInclusiveRange(0, 0.9999999));
        expect((steps + clock.alpha) / 60, closeTo(time / 1e6, 1e-9));
      }
    });
  }

  test('runs at most 5 steps in a frame and forgets the rest', () {
    final clock = FrameClock();
    expect(clock.advance(const Duration(seconds: 10)), 5);
    expect(clock.alpha, 0);
    expect(clock.advance(Duration.zero), 0);
    expect(clock.advance(const Duration(microseconds: 16667)), 1);
  });

  test('reset drops the started step', () {
    final clock = FrameClock()..advance(const Duration(milliseconds: 10));
    expect(clock.alpha, closeTo(0.6, 1e-9));
    clock.reset();
    expect(clock.alpha, 0);
    expect(clock.advance(const Duration(milliseconds: 10)), 0);
  });
}

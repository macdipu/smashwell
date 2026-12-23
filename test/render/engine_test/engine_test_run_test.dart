import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/engine_test/engine_test_run.dart';

const _second = 1000000;

/// A clock that starts at an odd time, like a phone that has been on for days.
const _origin = 987654321000;

/// Plays frames like Flutter does: a tick each frame, reports up to a second
/// late.
class _Player {
  _Player(this.run);

  final EngineTestRun run;
  int now = _origin;
  final List<int> _late = [];

  void play(double seconds, {int fps = 60}) {
    final frames = (seconds * fps).round();
    for (var i = 0; i < frames; i++) {
      now += _second ~/ fps;
      run
        ..tick(now)
        ..countScene(shards: 60, drawCalls: 190, triangles: 50000)
        ..sampleMemory(100);
      _late.add(now + 9000);
      if (_late.length >= fps) report();
    }
  }

  void report() {
    for (final finish in _late) {
      run.addFrame(finish: finish, build: 1000, raster: 2000);
    }
    _late.clear();
  }
}

void main() {
  late EngineTestRun run;
  late _Player player;

  setUp(() {
    run = EngineTestRun(warmUpSeconds: 2, measureSeconds: 120);
    player = _Player(run);
  });

  test('the real run is 5 minutes after a 10 second warm-up', () {
    final real = EngineTestRun();
    expect(real.measureSeconds, 300);
    expect(real.warmUpSeconds, 10);
    expect(real.minutes, 5);
  });

  test('a full run counts only the measured stretch', () {
    run.start();
    player.play(1.5, fps: 10); // A slow warm-up must not show.
    expect(run.phase, RunPhase.warmUp);
    expect(run.averageSoFar, isNull);
    expect(run.lowestSoFar, isNull);
    expect(run.currentMinute, isNull);
    player.play(1.5);
    expect(run.phase, RunPhase.measuring);
    expect(run.currentMinute, 0);
    player.play(125);
    expect(run.phase, RunPhase.finished);
    expect(run.summary.seconds, 120);
    expect(run.summary.averageFps, closeTo(60, 0.1));
    expect(run.summary.lowestFps, greaterThanOrEqualTo(59));
    expect(run.summary.framesOver22Ms, 0);
    expect(run.summaryByMinute, hasLength(2));
    expect(run.scene.fewestShards, 60);
    expect(run.scene.mostDrawCalls, 190);
    expect(run.scene.mostTriangles, 50000);
    expect(run.peakMemoryByMinute, [100, 100]);
  });

  test('a slow second minute shows in its own row', () {
    run.start();
    player
      ..play(62)
      ..play(65, fps: 40);
    final [first, second] = run.summaryByMinute;
    expect(first.averageFps, closeTo(60, 0.1));
    expect(second.averageFps, closeTo(40, 0.1));
    expect(run.summary.averageFps, closeTo(50, 0.1));
    expect(run.summary.lowestFps, inInclusiveRange(39, 40));
  });

  test('the live lowest fps agrees with the final one', () {
    run.start();
    player.play(30);
    expect(run.lowestSoFar, greaterThanOrEqualTo(59));
    player.play(1, fps: 20);
    for (var i = 0; i < 80; i++) {
      player.play(1);
      expect(run.lowestSoFar, isNotNull);
    }
    player.report();
    final live = run.lowestSoFar;
    expect(live, inInclusiveRange(20, 21));
    expect(run.averageSoFar, greaterThan(58));
    expect(run.log.lowestFps(_origin + 5 * _second, run.log.lastFinish!), live);
  });

  test('leaving the app starts the run again and leaves no trace of the '
      'break in the numbers', () {
    run.start();
    player.play(50);
    run
      ..interrupt()
      ..interrupt();
    expect(run.phase, RunPhase.interrupted);
    expect(run.interruptions, 1);
    // Frames of the old run still arrive, and an hour goes by.
    player
      ..report()
      ..now += 3600 * _second;
    expect(run.resume(), isTrue);
    expect(run.phase, RunPhase.warmUp);
    expect(run.sceneSeconds, 0);
    run.addFrame(finish: _origin + _second, build: 0, raster: 0);
    player.play(1);
    expect(run.phase, RunPhase.warmUp);
    // This one is older than the new start, and must be ignored.
    player.report();
    final frames = run.log.length;
    expect(frames, greaterThan(0));
    run.addFrame(finish: _origin + 2 * _second, build: 0, raster: 0);
    expect(run.log.length, frames);
    player.play(125);
    expect(run.phase, RunPhase.finished);
    expect(run.interruptions, 1);
    expect(run.summary.averageFps, closeTo(60, 0.1));
    expect(run.summary.lowestFps, greaterThanOrEqualTo(59));
    expect(run.summary.worstMs, lessThan(17));
  });

  test('one frame with too few shards shows, in its own minute', () {
    run
      ..start()
      ..tick(_origin)
      // The warm-up does not count.
      ..countScene(shards: 0, drawCalls: 0, triangles: 0);
    expect(run.scene.isEmpty, isTrue);
    player.play(70);
    run.countScene(shards: 59, drawCalls: 150, triangles: 40000);
    player.play(60);
    expect(run.phase, RunPhase.finished);
    expect(run.scene.fewestShards, 59);
    expect(run.scene.fewestDrawCalls, 150);
    expect(run.scene.mostDrawCalls, 190);
    expect(run.sceneByMinute.map((minute) => minute.fewestShards), [60, 59]);
  });

  test('a freeze at the end counts, and the length stays the same', () {
    run.start();
    player
      ..play(112)
      ..report();
    // Asked early, the time without frames is still part of the stretch.
    expect(run.summary.seconds, 120);
    expect(run.summary.averageFps, closeTo(110 * 60 / 120, 0.1));
    expect(run.summary.lowestFps, 0);
    player.now += 15 * _second;
    run.addFrame(finish: player.now, build: 0, raster: 0);
    expect(run.phase, RunPhase.finished);
    expect(run.summary.seconds, 120);
    expect(run.summary.averageFps, closeTo(110 * 60 / 120, 0.1));
    expect(run.summary.lowestFps, 0);
    expect(run.summary.worstMs, greaterThan(14900));
  });

  test('resume and interrupt do nothing outside a run', () {
    expect(run.resume(), isFalse);
    run.interrupt();
    expect(run.phase, RunPhase.ready);
    run.start();
    player.play(125);
    run.interrupt();
    expect(run.phase, RunPhase.finished);
    expect(run.resume(), isFalse);
    run.start();
    expect(run.phase, RunPhase.warmUp);
    expect(run.interruptions, 0);
  });

  test('focus losses count only while measuring', () {
    run
      ..start()
      ..loseFocus();
    player.play(3);
    run.loseFocus();
    expect(run.focusLosses, 1);
    expect(run.phase, RunPhase.measuring);
  });
}

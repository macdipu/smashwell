import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/run_log.dart';
import 'package:smashwell_core/smashwell_core.dart';

import 'fake_sim.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> lines;
  late RunLog log;
  late FakeState state;
  late int clock;

  setUp(() {
    lines = [];
    log = RunLog('seed 7', write: lines.add);
    state = FakeState();
    clock = 5000000;
  });

  void play(int from, int to) {
    for (var number = from; number < to; number++) {
      state
        ..step = state.step + 1
        ..cameraDepth = state.step / 15;
      log.frame(
        number: number,
        state: state,
        stats: SceneStats()..drawCalls = number,
        liveShards: 3,
      );
    }
  }

  void time(int from, int to, {int gap = 16667}) {
    for (var number = from; number < to; number++) {
      clock += gap;
      log.addFrame(number: number, finish: clock, build: 2000, raster: 8000);
    }
  }

  test('reports average, lowest and slowest frame', () {
    play(100, 400);
    time(100, 250);
    time(250, 251, gap: 100000);
    time(251, 400);
    final line = log.line('ended');
    expect(
      line,
      contains('SMASHWELL RUN seed 7: ended at 20.0 m, room 1, 5.0 s'),
    );
    expect(line, contains('average 59.0 fps, lowest 54, first second 59'));
    expect(line, contains('slowest frame 100.0 ms'));
    expect(line, contains('1 of 299 frames over 22 ms'));
    expect(line, contains('UI 2.0 ms, raster 8.0 ms'));
    expect(line, contains('most draw calls 399'));
    expect(line, contains('debug build'));
    expect(line, contains('0 pauses'));
  });

  test('a slow first second shows', () {
    play(100, 400);
    time(100, 110, gap: 100000);
    time(110, 400);
    expect(log.line('ended'), contains('first second 14'));
  });

  test('frames outside the run and pauses do not count', () {
    play(100, 200);
    log.paused();
    play(260, 400);
    time(90, 200);
    // Other frames were drawn during the pause, slowly.
    time(200, 260, gap: 300000);
    time(260, 420);
    final line = log.line('ended');
    expect(line, contains('average 60.0 fps, lowest 59'));
    expect(line, contains('0 of 239 frames over 22 ms'));
    expect(line, contains('1 pauses'));
  });

  test('counts what happened', () {
    log.events(const [
      BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 29),
      BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 28),
      GemMissed(gemId: 1, kind: GemKind.amber),
      Crashed(paneId: 1, type: PaneType.flat, ballsLost: 8, ballsLeft: 20),
    ]);
    expect(
      log.line('ended'),
      allOf(
        contains('2 throws, 0 gems, 1 missed, 1 crashes'),
        endsWith('no frame times'),
      ),
    );
  });

  testWidgets('writes one line, after the last frame times are in', (
    tester,
  ) async {
    play(1, 200);
    lines.clear();
    log
      ..end('ended', state)
      ..end('left', state);
    time(1, 199);
    expect(lines, isEmpty);
    time(199, 200);
    expect(lines.single, contains('ended at'));
    expect(lines.single, contains('of 198 frames'));
    expect(lines.single, isNot(contains('not timed')));
    time(200, 210);
    await tester.pump(const Duration(seconds: 3));
    expect(lines, hasLength(1));
  });

  testWidgets('does not wait for ever for the last frame times', (
    tester,
  ) async {
    play(1, 200);
    time(1, 180);
    lines.clear();
    log.end('ended', state);
    await tester.pump(const Duration(seconds: 1));
    expect(lines, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(lines.single, contains('last 20 frames not timed'));
  });

  testWidgets('writes at once when the app is left after the end', (
    tester,
  ) async {
    play(1, 200);
    time(1, 180);
    lines.clear();
    log.end('ended', state);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(lines, isEmpty, reason: 'still on the screen');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(lines.single, contains('ended at'));
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 3));
    expect(lines, hasLength(1));
  });

  test('a run without a picture is written at once', () {
    log.end('FAILED', state);
    expect(lines.single, contains('FAILED at 0.0 m'));
  });

  test('the end is that of the last step, not of the last picture', () {
    play(1, 200);
    state
      ..step = 1005
      ..cameraDepth = 67.02
      ..room = 3;
    log.end('ended', state);
    time(1, 200);
    expect(lines.last, contains('ended at 67.0 m, room 3, 16.8 s'));
  });

  test('says how long the first picture took', () {
    play(1, 3);
    expect(lines.single, matches(r'seed 7: first picture after \d+ ms'));
  });
}

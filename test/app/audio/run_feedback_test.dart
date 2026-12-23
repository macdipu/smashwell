// The sounds on a simulation: what passes through, and what may go wrong.
import 'dart:async';
import 'dart:developer' show Timeline;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/audio/run_feedback.dart';
import 'package:smashwell/app/screens/room_runs.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_sim.dart' show FakeSim;
import 'fakes.dart' hide FakeState;

const _throw = BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 20);

/// Notes when it was stepped and what else it was asked for.
class _TimedSim extends FakeSim {
  _TimedSim() : super((_) => const [_throw]);

  final calls = <String>[];
  int began = 0;
  int done = 0;

  @override
  List<GameEvent> step() {
    began = Timeline.now;
    final watch = Stopwatch()..start();
    while (watch.elapsedMilliseconds < 3) {}
    done = Timeline.now;
    return super.step();
  }

  @override
  void usePowerUp() => calls.add('power');
  @override
  void continueRun() => calls.add('continue');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakePlayer player;
  late FakeVibrator vibrator;
  late FeedbackService service;
  late RunFeedback feedback;
  late List<String> printed;
  late void Function() restorePrint;

  setUp(() {
    player = FakePlayer();
    vibrator = FakeVibrator();
    service = FeedbackService(player: player, vibrator: vibrator, lowBalls: 5);
    feedback = RunFeedback(service);
    printed = [];
    final before = debugPrint;
    debugPrint = (line, {wrapWidth}) => printed.add(line!);
    restorePrint = () => debugPrint = before;
    addTearDown(() {
      restorePrint();
      player.breaks = false;
      service.dispose();
    });
  });

  test('a run passes through unchanged', () {
    final inner = _TimedSim();
    final sim = feedback.around(inner);
    expect(sim.state, same(inner.state));
    expect(sim.step(), const [_throw]);
    expect(inner.state.step, 1);
    final aim = Aim(x: 0.1, depth: 1, z: 0.2);
    sim
      ..throwBall(aim)
      ..usePowerUp()
      ..continueRun();
    expect(inner.aims, [aim]);
    expect(inner.calls, ['power', 'continue']);
  });

  test('the seed of a real run is still known', () {
    final runs = RoomRuns(
      Balance.parse(File('assets/config/balance.json').readAsStringSync()),
      [
        for (final pattern in WellModels.flatPatterns)
          ShardLayout.parse(
            File('assets/models/glass_flat_break_0$pattern.json')
                .readAsStringSync(),
          ),
      ],
      File(RoomRuns.roomPath).readAsStringSync(),
    );
    expect(runs.seedOf(feedback.around(runs.start(42))), 42);
  });

  test('the delay counts from just before the step', () async {
    await feedback.load();
    feedback.runStarted();
    final inner = _TimedSim();
    final before = Timeline.now;
    feedback.around(inner).step();
    final from = player.from.single;
    expect(from.step, 1);
    expect(from.at.inMicroseconds, inInclusiveRange(before, inner.began));
    expect(inner.done - inner.began, greaterThanOrEqualTo(3000));
  });

  test('steps without events are not passed on', () async {
    await feedback.load();
    feedback.runStarted();
    feedback.around(FakeSim()).step();
    expect(player.played, isEmpty);
  });

  test('an error in the sounds is logged, and the run goes on', () async {
    await feedback.load();
    feedback.runStarted();
    player.breaks = true;
    final sim = feedback.around(_TimedSim());
    expect(sim.step(), const [_throw]);
    expect(sim.step(), const [_throw]);
    expect(sim.state.step, 2);
    feedback
      ..runOver()
      ..runStarted();
    expect(printed, isNotEmpty);
    expect(printed, everyElement(contains('Bad state: sound')));

    player.breaks = false;
    sim.step();
    expect(player.played, hasLength(1));
  });

  group('loading', () {
    test('makes no sound before the first run', () async {
      await feedback.load();
      expect(player.loaded, isNotEmpty);
      expect(player.started, isFalse);
      feedback.runStarted();
      expect(player.started, isTrue);
    });

    testWidgets('is not waited for longer than the limit', (tester) async {
      player.loading = Completer();
      var ready = false;
      unawaited(feedback.load().then((_) => ready = true));
      await tester.pump(RunFeedback.loadLimit - _ms);
      expect(ready, isFalse);
      await tester.pump(_ms);
      expect(ready, isTrue);
      expect(printed.single, contains('still loading'));

      // They play as soon as they are there, also in the middle of a run.
      feedback.runStarted();
      expect(player.started, isFalse);
      player.loading!.complete();
      await tester.pump();
      expect(player.started, isTrue);
      feedback.around(_TimedSim()).step();
      expect(player.played, hasLength(1));
      // A widget test checks this before it is torn down.
      restorePrint();
    });

    test('may fail', () async {
      player.loading = Completer()..future.ignore();
      final ready = feedback.load();
      player.loading!.completeError(StateError('load'));
      await ready;
      expect(printed.single, contains('Bad state: load'));
    });
  });
}

const _ms = Duration(milliseconds: 1);

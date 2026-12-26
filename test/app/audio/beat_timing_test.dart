// The run and what the music is told of it, together, for over 5 minutes. How
// the music follows that is in BeatTimingTest.kt.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/audio/music_service.dart';
import 'package:smashwell/render/well/frame_clock.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_sim.dart' show FakeState;
import '../../render/well/obstacle_room.dart';
import 'fakes.dart' show FakeMusic;

const double _microsPerStep = 1000000 / stepsPerSecond;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final hertz in [60, 90, 120]) {
    test('for over 5 minutes at $hertz Hz, late frames, pauses and changes of '
        'world keep the music told within a step of the panes', () async {
      final play = _Play(hertz);
      await play.start();
      for (var part = 0; part < 4; part++) {
        for (var i = 0; i < 80 * hertz; i++) {
          // Some take 2 to 5 times as long, up to 83 ms. No step is lost.
          final late = play.random.nextInt(40) == 0;
          play.frame(late ? 1 + play.random.nextInt(4 * hertz ~/ 60) : 0);
          expect(play.off.abs(), lessThan(1.001 * _microsPerStep));
        }
        play.pause();
      }
      expect(play.sim.state.step, greaterThan(5 * 60 * stepsPerSecond));
      expect(play.worlds, {1, 2, 3});
      expect(play.panes, greaterThan(10000));
    });
  }

  test('a frame that loses only one step leaves the music within a step of '
      'the run', () async {
    final play = _Play(90);
    await play.start();
    for (var stall = 0; stall < 100; stall++) {
      for (var i = 0; i < 20 + stall % 7; i++) {
        play.frame(0);
      }
      // 0.1 s, of which the run makes up 5 steps.
      play.frame(8);
      expect(play.off.abs(), lessThan(1.001 * _microsPerStep));
    }
  });

  testWidgets('the game tells the music when the frame is due, not when it is '
      'called', (tester) async {
    final player = FakeMusic();
    final music = MusicService(player: player, worlds: 24);
    addTearDown(music.dispose);
    music.prepare();
    await tester.pump();
    final state = FakeState();
    Future<Duration> frame(Duration after) async {
      late Duration due;
      tester.binding.scheduleFrameCallback((_) {
        due = tester.binding.currentSystemFrameTimeStamp;
        music.onFrame(state);
      });
      await tester.pump(after);
      return due;
    }

    final first = await frame(const Duration(milliseconds: 20));
    expect(player.syncs.single, (step: 0, at: first));
    state.step = 30;
    final second = await frame(const Duration(milliseconds: 500));
    expect(second - first, const Duration(milliseconds: 500));
    expect(player.syncs.last, (step: 30, at: second));
  });

  test('a frame that loses steps tells the music at once', () async {
    final play = _Play(60);
    await play.start();
    for (var stall = 0; stall < 30; stall++) {
      for (var i = 0; i < 100 + stall; i++) {
        play.frame(0);
      }
      final told = play.player.syncs.length;
      // 0.3 s, of which the run makes up 5 steps.
      play.frame(17);
      expect(play.player.syncs, hasLength(told + 1));
      expect(play.off.abs(), lessThan(1.001 * _microsPerStep));
    }
  });
}

/// Frames, steps and music as in the game, but in a time of its own.
class _Play {
  _Play(this.hertz);

  final int hertz;
  final random = math.Random(1);
  final player = FakeMusic();
  final clock = FrameClock();
  final worlds = <int>{};

  /// How many whole rotating panes were looked at.
  int panes = 0;

  /// The run stands still in a pause, but this goes on.
  double _time = 0;
  int _last = 0;

  late final MusicService music = MusicService(
    player: player,
    worlds: 24,
    frameTime: () => Duration(microseconds: _last),
  );

  late final GameSim sim = _sim();

  GameSim _sim() {
    final balance = rooms.balance;
    return WellGameSim(
      balance,
      seed: 1,
      glass: rooms.glass,
      rooms: (index) => RoomPlan(
        world: 1 + index ~/ 5,
        depth: 180,
        speed: 6,
        panes: [rooms.rotating(150)],
      ),
    );
  }

  /// With so many balls that crashes do not end the run.
  static final rooms = ObstacleRooms(
    Balance.parse(
      jsonEncode({
        ...jsonDecode(File('assets/config/balance.json').readAsStringSync())
            as Map<String, dynamic>,
        'startBalls': 1000000,
      }),
    ),
  );

  Future<void> start() async {
    addTearDown(music.dispose);
    music.prepare();
    await pumpEventQueue();
    music.onFrame(sim.state);
  }

  /// A frame that comes this many frames too late.
  void frame(int late) {
    _time += (1 + late) * 1000000 / hertz;
    final now = _time.round();
    final steps = clock.advance(Duration(microseconds: now - _last));
    _last = now;
    for (var i = 0; i < steps; i++) {
      music.onEvents(sim.step());
    }
    worlds.add(sim.state.world);
    music.onFrame(sim.state);
    _lookAtPanes();
  }

  /// They are drawn between the last two steps, as in WellScene.
  void _lookAtPanes() {
    if (sim.state.step == 0) return;
    final drawn = sim.state.step - 1 + clock.alpha;
    for (final pane in sim.state.panes) {
      if (!pane.isWhole) continue;
      final way = pane.angle - pane.previousAngle;
      final angle = pane.previousAngle + way * clock.alpha;
      final wanted = drawn % 150 / 150 * 2 * math.pi;
      expect(math.cos(angle - wanted), closeTo(1, 1e-12));
      panes++;
    }
  }

  void pause() {
    music.paused = true;
    _time += 7654321;
    _last = _time.round();
    music.paused = false;
    music.onFrame(sim.state);
  }

  /// Microseconds from the run to where the music goes on by what it was told.
  /// It counts the parts of a step, and lost steps not at all.
  double get off {
    final (:step, :at) = player.syncs.last;
    final music = step * _microsPerStep + _last - at.inMicroseconds;
    return music - (sim.state.step + clock.alpha) * _microsPerStep;
  }
}

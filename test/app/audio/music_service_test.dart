import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/audio/music_service.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_sim.dart' show FakeState;
import 'fakes.dart' show FakeMusic;

const _crash = Crashed(
  paneId: 1,
  type: PaneType.flat,
  ballsLost: 8,
  ballsLeft: 20,
);
const _end = RunEnded(depth: 100, world: 1, room: 1, steps: 600);

class _Rig {
  _Rig({Set<int> loops = shippedLoops, Set<String> missing = const {}})
    : player = FakeMusic(missing: missing) {
    service = MusicService(
      player: player,
      worlds: 24,
      loops: loops,
      frameTime: () => time,
    );
    addTearDown(service.dispose);
  }

  final FakeMusic player;
  late final MusicService service;
  Duration time = Duration.zero;
  final state = FakeState();

  /// Plays [count] frames of one step, and returns what the player was asked.
  List<String> frames(int count) {
    for (var i = 0; i < count; i++) {
      state.step++;
      time += const Duration(microseconds: 16667);
      service.onFrame(state);
    }
    return player.take();
  }

  /// With the first loop loaded and playing.
  Future<void> play() async {
    service.prepare();
    await pumpEventQueue();
    frames(1);
    expect(player.playing, 'music_w01');
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('every shipped loop has its file, and every file is shipped', () {
    final files = {
      for (final file in Directory('assets/audio').listSync())
        if (file.path.contains('music_')) file.uri.pathSegments.last,
    };
    expect(files, {
      for (final loop in shippedLoops) 'music_w${'$loop'.padLeft(2, '0')}.ogg',
    });
  });

  test('plays from the first frame of a run, at its place', () async {
    final rig = _Rig();
    rig.service.prepare();
    await pumpEventQueue();
    expect(rig.player.take(), ['load music_w01']);
    rig.state.step = 90;
    expect(rig.frames(1), ['start music_w01 at 91']);
    expect(rig.player.level, MusicService.level);
    expect(rig.player.syncs.single, (step: 91, at: rig.time));
  });

  test('tells the place of the run twice a second', () async {
    final rig = _Rig();
    await rig.play();
    expect(rig.frames(300), isEmpty);
    expect(rig.player.syncs, hasLength(11));
    final (:step, :at) = rig.player.syncs.last;
    expect(step, 301);
    expect(at, rig.time);
  });

  test('starts while the loop is still loading', () async {
    final rig = _Rig()..player.loading = Completer();
    rig.service.prepare();
    expect(rig.frames(30), ['load music_w01', 'start music_w01 at 1']);
    rig.player.loading!.complete();
    await pumpEventQueue();
    expect(rig.frames(30), isEmpty);
  });

  test('without prepare, the first run loads it once', () async {
    final rig = _Rig();
    expect(rig.frames(5), ['load music_w01', 'start music_w01 at 1']);
    await pumpEventQueue();
    expect(rig.frames(1), isEmpty);
  });

  group('a loop that does not load', () {
    test('is silent if it started already', () async {
      final rig = _Rig(missing: {'music_w01'})..player.loading = Completer();
      expect(rig.frames(5), ['load music_w01', 'start music_w01 at 1']);
      rig.player.loading!.complete();
      await pumpEventQueue();
      expect(rig.player.take(), ['stop in 0']);
      expect(rig.frames(100), isEmpty);
    });

    test('is tried once in each run', () async {
      final rig = _Rig(missing: {'music_w01'});
      rig.service.prepare();
      await pumpEventQueue();
      rig.player.take();
      expect(rig.frames(100), isEmpty);
      rig.service.leaveRun(ended: true);
      await pumpEventQueue();
      expect(rig.player.take(), ['load music_w01']);
      expect(rig.frames(100), isEmpty);
    });

    test('leaves the loop of the world before', () async {
      final rig = _Rig(missing: {'music_w02'});
      await rig.play();
      rig.state.world = 2;
      rig.frames(5);
      await pumpEventQueue();
      expect(rig.frames(100), isEmpty);
      expect(rig.player.playing, 'music_w01');
    });
  });

  group('a new world', () {
    test('fades over in 2 s once its loop is ready, and frees the old '
        'one', () async {
      final rig = _Rig();
      await rig.play();
      rig.state.world = 2;
      expect(rig.frames(3), ['load music_w02']);
      expect(rig.player.playing, 'music_w01');
      await pumpEventQueue();
      expect(rig.frames(100), [
        'change to music_w02 in 2000',
        'unload music_w01',
      ]);
      expect(rig.player.loaded, {'music_w02'});
      rig.service.leaveRun(ended: false);
      await pumpEventQueue();
      expect(rig.player.take(), [
        'stop in 0',
        'unload music_w02',
        'load music_w01',
      ]);
      expect(rig.player.loaded, {'music_w01'});
      rig.state.world = 1;
      expect(rig.frames(1), ['start music_w01 at 105']);
    });

    for (final fails in [false, true]) {
      test('after a pause has the last loop while its own '
          '${fails ? 'does not load' : 'loads'}', () async {
        final rig = _Rig(missing: {if (fails) 'music_w02'});
        await rig.play();
        if (!fails) rig.player.loading = Completer();
        rig.state.world = 2;
        rig.frames(1);
        await pumpEventQueue();
        rig.service
          ..paused = true
          ..paused = false;
        rig.player.take();
        expect(rig.frames(100), ['start music_w01 at 3']);
        if (fails) return;
        rig.player.loading!.complete();
        await pumpEventQueue();
        expect(rig.frames(1).first, 'change to music_w02 in 2000');
        expect(rig.player.loaded, {'music_w02'});
      });
    }

    test('that the player leaves while its loop loads keeps only the first '
        'one', () async {
      final rig = _Rig();
      await rig.play();
      rig.player.loading = Completer();
      rig.state.world = 2;
      rig.frames(1);
      rig.player.take();
      rig.service.leaveRun(ended: false);
      expect(rig.player.take(), ['stop in 0', 'unload music_w02']);
      rig.player.loading!.complete();
      await pumpEventQueue();
      expect(rig.player.loaded, {'music_w01'});
    });

    test('frees the old loop if its own gets ready in a pause', () async {
      final rig = _Rig();
      await rig.play();
      final loading = rig.player.loading = Completer();
      rig.state.world = 2;
      rig.frames(1);
      rig.service.paused = true;
      loading.complete();
      await pumpEventQueue();
      rig.service.paused = false;
      rig.player.take();
      expect(rig.frames(50), ['start music_w02 at 3', 'unload music_w01']);
      expect(rig.player.loaded, {'music_w02'});
    });

    test('keeps the old loop that gets ready only now', () async {
      final rig = _Rig();
      final first = rig.player.loading = Completer();
      rig.frames(1);
      final second = rig.player.loading = Completer();
      rig.state.world = 2;
      rig.frames(1);
      first.complete();
      await pumpEventQueue();
      expect(rig.player.loaded, {'music_w01'});
      rig.service
        ..paused = true
        ..paused = false;
      rig.player.take();
      expect(rig.frames(1), ['start music_w01 at 3']);
      second.complete();
      await pumpEventQueue();
      expect(rig.frames(1), [
        'change to music_w02 in 2000',
        'unload music_w01',
      ]);
    });

    test('loads only its own loop when music is switched on', () async {
      final rig = _Rig()
        ..state.world = 2
        ..frames(1);
      await pumpEventQueue();
      rig.service.on = false;
      rig.player.take();
      rig.service.on = true;
      expect(rig.frames(1), ['load music_w02', 'start music_w02 at 2']);
    });

    for (final (loops, world, file) in [
      (shippedLoops, 1, 'music_w01'),
      (shippedLoops, 2, 'music_w02'),
      (shippedLoops, 3, 'music_w03'),
      (shippedLoops, 24, 'music_w12'),
      (shippedLoops, 0, 'music_w00'),
      ({0, 1, 2}, 0, 'music_w00'),
      ({0, 1, 2}, 9, 'music_w02'),
      ({0, 4}, 3, 'music_w00'),
      ({1, 12}, 11, 'music_w01'),
      ({1, 12}, 12, 'music_w12'),
    ]) {
      test('$world has $file if there are $loops', () async {
        final rig = _Rig(loops: loops)
          ..state.world = world
          ..frames(1);
        await pumpEventQueue();
        rig.frames(1);
        expect(rig.player.playing, file);
      });
    }

    test('without any loop at all is silent', () {
      for (final loops in [
        <int>{},
        {5},
      ]) {
        final rig = _Rig(loops: loops)..service.prepare();
        expect(rig.frames(10), isEmpty);
      }
    });
  });

  group('the loop of the next world', () {
    test('loads in room 5, plays from the border on, and the old one is '
        'freed', () async {
      final rig = _Rig();
      await rig.play();
      for (var room = 1; room <= 4; room++) {
        rig.state.room = room;
        rig.frames(2);
        expect(rig.player.held, {'music_w01'});
      }
      rig.player.take();
      rig.state.room = 5;
      expect(rig.frames(50), ['load music_w02']);
      await pumpEventQueue();
      rig.state.room = 6;
      expect(rig.frames(50), isEmpty);
      expect(rig.player.held, {'music_w01', 'music_w02'});
      rig.state
        ..world = 2
        ..room = 1;
      expect(rig.frames(50), [
        'change to music_w02 in 2000',
        'unload music_w01',
      ]);
      expect(rig.player.held, {'music_w02'});
    });

    test('never makes three, from world 1 into Endless', () async {
      final rig = _Rig();
      await rig.play();
      for (final world in [for (var w = 1; w <= 24; w++) w, 0]) {
        rig.state.world = world;
        for (var room = 1; room <= roomsPerWorld; room++) {
          rig.state.room = room;
          rig.frames(1);
          expect(rig.player.held.length, lessThanOrEqualTo(2));
          await pumpEventQueue();
          rig.frames(1);
          final own = world > 12 ? 12 : world;
          final next = switch (world) {
            0 => 0,
            < 12 => world + 1,
            24 => 0,
            _ => 12,
          };
          String name(int loop) => 'music_w${'$loop'.padLeft(2, '0')}';
          expect(rig.player.playing, name(own), reason: '$world $room');
          expect(rig.player.held, {
            name(own),
            if (room >= 5) name(next),
          }, reason: '$world $room');
        }
      }
    });

    for (final ready in [false, true]) {
      for (final (name, leave) in <(String, void Function(MusicService))>[
        ('restarts', (service) => service.leaveRun(ended: false)),
        (
          'ends',
          (service) => service
            ..onEvents(const [_end])
            ..leaveRun(ended: true),
        ),
      ]) {
        test('is gone if the run $name while it is '
            '${ready ? 'ready' : 'loading'}', () async {
          final rig = _Rig();
          await rig.play();
          final loading = rig.player.loading = Completer();
          if (ready) loading.complete();
          rig.state.room = 5;
          rig.frames(1);
          await pumpEventQueue();
          expect(rig.player.held, {'music_w01', 'music_w02'});
          leave(rig.service);
          expect(rig.player.held, {'music_w01'});
          if (!ready) loading.complete();
          await pumpEventQueue();
          expect(rig.player.held, {'music_w01'});
          rig.state.room = 1;
          rig.frames(2);
          expect(rig.player.playing, 'music_w01');
          expect(rig.player.held, {'music_w01'});
        });
      }
    }

    test('stays over a pause, and is not heard early', () async {
      final rig = _Rig();
      await rig.play();
      rig.state.room = 6;
      rig.frames(1);
      await pumpEventQueue();
      rig.service.paused = true;
      rig.service.paused = false;
      rig.player.take();
      expect(rig.frames(2), ['start music_w01 at 3']);
      expect(rig.player.held, {'music_w01', 'music_w02'});
    });

    test('is not heard early if that of this world does not load', () async {
      final rig = _Rig(missing: {'music_w01'})
        ..state.room = 5
        ..frames(1);
      await pumpEventQueue();
      rig.frames(1);
      await pumpEventQueue();
      rig.frames(5);
      expect(rig.player.held, {'music_w02'});
      expect(rig.player.playing, isNull);
    });

    test('waits until that of this world is there', () async {
      final rig = _Rig();
      await rig.play();
      final own = rig.player.loading = Completer();
      rig.state.world = 2;
      rig.frames(1);
      rig.state.room = 5;
      rig.frames(2);
      expect(rig.player.held, {'music_w01', 'music_w02'});
      rig.player.loading = null;
      own.complete();
      await pumpEventQueue();
      rig.frames(2);
      await pumpEventQueue();
      expect(rig.player.playing, 'music_w02');
      expect(rig.player.held.length, lessThanOrEqualTo(2));
      rig.frames(1);
      await pumpEventQueue();
      expect(rig.player.held, {'music_w02', 'music_w03'});
    });

    test('goes with the switch', () async {
      final rig = _Rig();
      await rig.play();
      rig.state.room = 5;
      rig.frames(1);
      await pumpEventQueue();
      rig.service.on = false;
      expect(rig.player.held, isEmpty);
    });
  });

  test('a calm room is 4 dB quieter', () async {
    final rig = _Rig();
    await rig.play();
    rig.state.room = 3;
    expect(rig.frames(50), ['level -16.0 in 1000']);
    rig.service.paused = true;
    rig.service.paused = false;
    rig.player.take();
    rig.frames(1);
    expect(rig.player.level, -16, reason: 'also after a pause');
    rig.state.room = 4;
    expect(rig.frames(50), ['level -12.0 in 1000']);
  });

  test('every room 3 is calm, but not in Endless', () async {
    final rig = _Rig();
    await rig.play();
    for (var world = 1; world <= 24; world++) {
      rig.state.world = world;
      for (var room = 1; room <= roomsPerWorld; room++) {
        rig.state.room = room;
        rig.frames(1);
        await pumpEventQueue();
        rig.frames(1);
        expect(rig.player.level, room == 3 ? -16 : -12, reason: '$world $room');
      }
    }
    rig.state
      ..world = 0
      ..room = 3;
    rig.frames(2);
    expect(rig.player.level, -12);
  });

  test('a crash lowers the music by 6 dB for half a second', () async {
    final rig = _Rig();
    await rig.play();
    rig.service.onEvents(const [_crash]);
    expect(rig.player.take(), ['dip -6.0 for 500']);
    rig.service
      ..on = false
      ..onEvents(const [_crash]);
    expect(rig.player.take(), ['stop in 0', 'unload music_w01']);
  });

  group('the end of a run', () {
    test('fades out in 2 s, and the frames after it start nothing', () async {
      final rig = _Rig();
      await rig.play();
      rig.service.onEvents(const [_crash, _end]);
      expect(rig.player.take(), ['dip -6.0 for 500', 'stop in 2000']);
      expect(rig.frames(48), isEmpty);
      rig.service.leaveRun(ended: true);
      expect(rig.player.take(), isEmpty, reason: 'fades on at game over');
      rig.state.step = 0;
      expect(rig.frames(1), ['start music_w01 at 1']);
    });

    test('that still fades out can be silenced at once', () async {
      for (final silence in <void Function(MusicService)>[
        (service) => service.paused = true,
        (service) => service.leaveRun(ended: false),
        (service) => service.on = false,
        (_) => binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed),
      ]) {
        final rig = _Rig();
        await rig.play();
        rig.service.onEvents(const [_end]);
        rig.player.take();
        silence(rig.service);
        expect(rig.player.take(), contains('stop in 0'));
      }
    });

    test('by a breakdown or by the player is silent at once', () async {
      final rig = _Rig();
      await rig.play();
      rig.service.leaveRun(ended: false);
      expect(rig.player.take(), ['stop in 0']);
    });
  });

  test('is silent while the run is paused, and goes on at its place', () async {
    final rig = _Rig();
    await rig.play();
    for (var i = 0; i < 3; i++) {
      rig.service.paused = true;
      expect(rig.player.take(), ['stop in 0']);
      // A frame that was on its way.
      expect(rig.frames(1), isEmpty);
      rig.service.paused = false;
      expect(rig.player.take(), isEmpty, reason: 'only with the next frame');
      expect(rig.frames(1), ['start music_w01 at ${rig.state.step}']);
    }
  });

  group('leaving the app', () {
    void leave() =>
        binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    void back() =>
        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tearDown(back);

    test('is silent at once, whatever the run does', () async {
      final rig = _Rig();
      await rig.play();
      leave();
      expect(rig.player.take(), ['stop in 0']);
      expect(rig.frames(3), isEmpty);
      back();
      expect(rig.player.take(), isEmpty);
      expect(rig.frames(1), ['start music_w01 at 5']);
    });

    test('while it loads', () async {
      final rig = _Rig()
        ..player.loading = Completer()
        ..frames(1);
      leave();
      rig.player.loading!.complete();
      await pumpEventQueue();
      expect(rig.player.playing, isNull);
      back();
      rig.frames(1);
      expect(rig.player.playing, 'music_w01');
    });

    test('while it fades to a new world or out', () async {
      final rig = _Rig();
      await rig.play();
      rig.state.world = 2;
      rig.frames(1);
      await pumpEventQueue();
      rig.frames(1);
      rig.player.take();
      leave();
      expect(rig.player.take(), ['stop in 0']);
      back();
      expect(rig.frames(1).single, startsWith('start music_w02'));
    });
  });

  group('the switch', () {
    test('ends and frees the music, and it comes back in the run', () async {
      final rig = _Rig();
      await rig.play();
      rig.service.on = false;
      expect(rig.player.take(), ['stop in 0', 'unload music_w01']);
      expect(rig.frames(100), isEmpty);
      rig.service.on = true;
      await pumpEventQueue();
      expect(rig.frames(1), ['load music_w01', 'start music_w01 at 102']);
    });

    test('off, nothing is ever loaded', () async {
      final rig = _Rig()..service.on = false;
      rig.service.prepare();
      rig.frames(5);
      rig.service.leaveRun(ended: true);
      await pumpEventQueue();
      expect(rig.player.take(), isEmpty);
    });

    test('off while it loads gives that up at once', () async {
      final rig = _Rig()..player.loading = Completer();
      expect(rig.frames(1), ['load music_w01', 'start music_w01 at 1']);
      rig.service.on = false;
      expect(rig.player.take(), ['stop in 0', 'unload music_w01']);
      rig.player.loading!.complete();
      await pumpEventQueue();
      expect(rig.player.loaded, isEmpty);
      expect(rig.frames(1), isEmpty);
    });

    test('off and on while it loads begins again, and the first load changes '
        'nothing', () async {
      final rig = _Rig();
      final first = rig.player.loading = Completer();
      rig.service
        ..prepare()
        ..on = false;
      final second = rig.player.loading = Completer();
      rig.service.on = true;
      expect(rig.player.take(), [
        'load music_w01',
        'unload music_w01',
        'load music_w01',
      ]);
      first.complete();
      await pumpEventQueue();
      expect(rig.frames(1), ['start music_w01 at 1']);
      second.complete();
      await pumpEventQueue();
      expect(rig.player.loaded, {'music_w01'});
      expect(rig.frames(50), isEmpty);
    });

    test('off and on while it is paused stays silent', () async {
      final rig = _Rig();
      await rig.play();
      rig.service
        ..paused = true
        ..on = false
        ..on = true;
      await pumpEventQueue();
      expect(rig.player.playing, isNull);
      rig.service.paused = false;
      rig.frames(1);
      expect(rig.player.playing, 'music_w01');
    });
  });

  test('after the end of the app nothing plays or loads', () async {
    final rig = _Rig()..player.loading = Completer();
    rig.service
      ..prepare()
      ..dispose();
    rig.player.loading!.complete();
    await pumpEventQueue();
    expect(rig.player.loaded, isEmpty);
    rig.player.take();
    expect(rig.frames(3), isEmpty);
  });
}

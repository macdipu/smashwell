// Which loops the rooms of Endless play, with a decoder that takes its time.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/audio/music_service.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_sim.dart' show FakeState;
import 'fakes.dart' show FakeMusic;

/// A room of Endless: 360 m at 12 m/s.
const _roomSeconds = 30;
const int _roomSteps = _roomSeconds * stepsPerSecond;

String _name(int loop) => 'music_w${'$loop'.padLeft(2, '0')}';

/// Another loop in each room, which is the most work.
int _allDifferent(int room) => 1 + (room * 5) % 12;

/// Loads take [seconds] of the simulated time.
class _SlowMusic extends FakeMusic {
  _SlowMusic(this.seconds, {super.missing});

  double seconds;
  int now = 0;
  final _due = <(int, Completer<void>)>[];
  (String, int)? _leaving;

  /// Also with the loop that is still fading out.
  Set<String> get inMemory => {
    ...held,
    if (_leaving case (final file, final end) when now < end) file,
  };

  @override
  Future<bool> load(String file) {
    final done = loading = Completer();
    _due.add((now + (seconds * stepsPerSecond).round(), done));
    return super.load(file);
  }

  @override
  void change(String file, {required Duration fade}) {
    _leaving = (playing!, now + fade.inSeconds * stepsPerSecond);
    super.change(file, fade: fade);
  }

  @override
  void stop({Duration fade = Duration.zero}) {
    _leaving = null;
    super.stop(fade: fade);
  }

  void finishAll() {
    for (final (_, load) in _due) {
      load.complete();
    }
    _due.clear();
  }

  Future<void> tick() async {
    now++;
    final done = [..._due.where((load) => load.$1 <= now)];
    if (done.isEmpty) return;
    _due.removeWhere(done.contains);
    for (final (_, load) in done) {
      load.complete();
    }
    await pumpEventQueue();
  }
}

/// Something that began to be heard: in which room, how many seconds after its
/// start, and which loop.
typedef _Heard = ({int room, double after, String file});

class _Run {
  _Run(
    double seconds, {
    int Function(int room) ground = _allDifferent,
    Set<String> missing = const {},
  }) : player = _SlowMusic(seconds, missing: missing) {
    service = MusicService(
      player: player,
      worlds: 24,
      frameTime: () =>
          Duration(microseconds: player.now * 1000000 ~/ stepsPerSecond),
    )..groundOfEndless = ground;
    addTearDown(service.dispose);
  }

  final _SlowMusic player;
  late final MusicService service;
  final state = FakeState()
    ..fallSpeed = 12
    ..roomEndDepth = 360;
  final heard = <_Heard>[];
  int mostLoads = 0;
  int mostHeld = 0;
  int silentSteps = 0;

  /// Goes on from the start of [room] for [steps], which may be more than it.
  Future<void> play(int world, int room, {int steps = _roomSteps}) async {
    state
      ..world = world
      ..room = room
      ..roomStartDepth = state.roomEndDepth
      ..roomEndDepth = state.roomEndDepth + 360;
    await goOn(steps);
  }

  Future<void> goOn(int steps) async {
    for (var i = 0; i < steps; i++) {
      final into = state.cameraDepth < state.roomStartDepth
          ? 0
          : state.cameraDepth - state.roomStartDepth;
      state
        ..step += 1
        ..cameraDepth = state.roomStartDepth + into + 0.2;
      final before = player.playing;
      service.onFrame(state);
      if (player.playing case final file? when file != before) {
        final after = (state.cameraDepth - state.roomStartDepth) / 12;
        heard.add((room: state.room, after: after, file: file));
      }
      if (player.playing == null) silentSteps++;
      _measure();
      await player.tick();
      _measure();
    }
  }

  void _measure() {
    final (loads, held) = (player.loadingNow.length, player.inMemory.length);
    if (loads > mostLoads) mostLoads = loads;
    if (held > mostHeld) mostHeld = held;
  }

  /// The last two rooms of world 24 and [rooms] of Endless.
  Future<void> fall(int rooms) async {
    final fast = player.seconds;
    player.seconds = 0;
    await play(24, 4, steps: 3 * stepsPerSecond);
    player.seconds = fast;
    heard.clear();
    silentSteps = 0;
    await play(24, 5);
    await play(24, 6);
    for (var room = 1; room <= rooms; room++) {
      await play(0, room);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('room 1 plays w00, and each later one the loop of its ground', () async {
    // Worlds 13 to 24 have no loop yet.
    const grounds = {2: 5, 3: 13, 4: 24, 5: 12, 6: 1};
    final run = _Run(10, ground: (room) => grounds[room] ?? 20);
    await run.fall(7);
    expect(
      [for (final (:room, after: _, :file) in run.heard) (room, file)],
      [
        (1, _name(0)),
        (2, _name(5)),
        (3, _name(0)),
        (5, _name(12)),
        (6, _name(1)),
        (7, _name(0)),
      ],
    );
    for (final (:room, :after, :file) in run.heard) {
      expect(after, lessThan(0.1), reason: '$file in room $room');
    }
  });

  test('without the grounds, Endless plays w00', () async {
    final run = _Run(10)..service.groundOfEndless = null;
    await run.fall(5);
    expect(run.heard.single.file, _name(0));
  });

  test('fades over in 2 s at the place of the run', () async {
    final run = _Run(10);
    await run.fall(1);
    run.player.take();
    run.player.syncs.clear();
    await run.play(0, 2, steps: 60);
    expect(run.player.take(), [
      'change to ${_name(_allDifferent(2))} in 2000',
      'unload ${_name(0)}',
    ]);
    expect(run.player.syncs.last.step, closeTo(run.state.step, 30));
  });

  test('loads the next loop from the start of the room before, once the old '
      'one is gone', () async {
    final run = _Run(10);
    await run.fall(2);
    run.player.take();
    await run.play(0, 3, steps: 2 * stepsPerSecond - 1);
    expect(run.player.loadingNow, isEmpty);
    await run.goOn(5);
    expect(run.player.loadingNow, {_name(_allDifferent(4))});
  });

  // What docs/audio.md says that a player hears.
  for (final seconds in [1.0, 10.0, 20.0, 27.0, 31.0, 40.0, 55.0, 80.0]) {
    test('a decoder that needs $seconds s runs one load at a time, and '
        'changes are heard', () async {
      const rooms = 60;
      final run = _Run(seconds);
      await run.fall(rooms);
      expect(run.mostLoads, 1);
      expect(run.mostHeld, 2);
      expect(run.silentSteps, 0);
      final inEndless = run.heard.skip(1);
      for (final (:room, after: _, :file) in inEndless) {
        expect(file, _name(_allDifferent(room)), reason: 'room $room');
      }
      final right = {for (final heard in inEndless) heard.room};
      final latest = [for (final heard in inEndless) heard.after]
          .reduce((a, b) => a > b ? a : b);
      printOnFailure('$seconds s: ${right.length} rooms, $latest s late');
      final (least, late) = switch (seconds) {
        < 28 => (rooms - 1, 0.1),
        31 => (50, 15.1),
        40 => (39, 12.1),
        55 => (29, 0.1),
        _ => (19, 12.1),
      };
      expect(right.length, greaterThanOrEqualTo(least));
      expect(latest, lessThanOrEqualTo(late));
    });
  }

  test('a decoder that gets slower and faster is followed', () async {
    final run = _Run(10);
    await run.fall(4);
    run.player.seconds = 55;
    for (var room = 5; room <= 20; room++) {
      await run.play(0, room);
    }
    final slow = run.heard.where((heard) => heard.room > 8);
    expect(slow.length, greaterThanOrEqualTo(5));
    run
      ..player.seconds = 10
      ..heard.clear();
    for (var room = 21; room <= 40; room++) {
      await run.play(0, room);
    }
    expect(run.heard.where((heard) => heard.room > 24), hasLength(16));
    expect((run.mostLoads, run.mostHeld, run.silentSteps), (1, 2, 0));
  });

  test('a loop that comes after its room is freed and never heard', () async {
    final run = _Run(10);
    await run.fall(1);
    // Nothing told the service that this one takes so long.
    run.player.seconds = 65;
    await run.play(0, 2);
    await run.play(0, 3);
    await run.play(0, 4);
    await run.play(0, 5);
    expect(run.heard.map((heard) => heard.file), isNot(contains(_name(4))));
    expect(run.player.held.length, lessThanOrEqualTo(2));
    expect(run.mostLoads, 1);
    expect(run.silentSteps, 0);
  });

  for (final pauses in [false, true]) {
    test('a loop that is ready in the last step of its room does not stay '
        'beside two others${pauses ? ', also after a pause' : ''}', () async {
      final run = _Run(10);
      await run.fall(1);
      // This load begins 2 s into room 2 and ends with room 3.
      run.player.seconds = 58;
      await run.play(0, 2, steps: 300);
      run.player.seconds = 10;
      await run.goOn(_roomSteps - 300);
      await run.play(0, 3);
      expect(run.player.held, {_name(11), _name(4)});
      if (pauses) {
        run.service
          ..paused = true
          ..paused = false;
      }
      await run.play(0, 4);
      await run.play(0, 5);
      await run.play(0, 6);
      expect((run.mostLoads, run.mostHeld, run.silentSteps), (1, 2, 0));
      // The next load was expected to take as long, so it was for room 6.
      expect(run.heard.last.room, 6);
      expect(run.heard.last.file, _name(_allDifferent(6)));
    });
  }

  test('a loop that does not load leaves the one before', () async {
    final missing = _name(_allDifferent(3));
    final run = _Run(10, missing: {missing});
    await run.fall(5);
    expect([for (final heard in run.heard) heard.room], [1, 2, 4, 5]);
    expect(run.silentSteps, 0);
    expect(
      run.player.take().where((call) => call == 'load $missing'),
      hasLength(1),
    );
  });

  test('a pause in a room whose loop was left out goes on with the one '
      'heard before', () async {
    final run = _Run(55);
    await run.fall(4);
    expect(run.heard.last.room, 3);
    run.service
      ..paused = true
      ..paused = false;
    await run.goOn(1);
    expect(run.player.playing, _name(_allDifferent(3)));
  });

  test('switched on in the middle, it is heard while it loads, also in the '
      'next room and after a pause', () async {
    final run = _Run(55);
    await run.fall(4);
    run.service.on = false;
    expect(run.player.held, isEmpty);
    await run.play(0, 5, steps: 600);
    run.service.on = true;
    await run.goOn(_roomSteps - 600);
    await run.play(0, 6, steps: 60);
    // Its room is over, but nothing else is there.
    final first = run.player.playing;
    expect(first, isNotNull);
    expect(run.player.loadingNow, {first});
    run.service
      ..paused = true
      ..paused = false;
    await run.goOn(1);
    expect(run.player.playing, first);
    expect(run.mostLoads, 1);
    await run.goOn(_roomSteps - 61);
    for (var room = 7; room <= 10; room++) {
      await run.play(0, room);
    }
    expect((run.mostLoads, run.mostHeld), (1, 2));
    expect(run.heard.last.room, greaterThan(6));
  });

  test('the time that music was off does not count as loading', () async {
    final run = _Run(10);
    await run.fall(2);
    run.service.on = false;
    for (var room = 3; room <= 12; room++) {
      await run.play(0, room);
    }
    run.service.on = true;
    run.heard.clear();
    for (var room = 13; room <= 18; room++) {
      await run.play(0, room);
    }
    expect(
      [for (final heard in run.heard) heard.room],
      [13, 14, 15, 16, 17, 18],
    );
  });

  test('a load that fails says nothing about the next one', () async {
    // 55 s each, but the one that fails does so at once.
    final run = _Run(55, missing: {_name(_allDifferent(3))});
    await run.fall(1);
    expect(run.player.loadingNow, {_name(_allDifferent(3))});
    run.player.seconds = 0;
    run.player.finishAll();
    await pumpEventQueue();
    run.player.seconds = 55;
    run.heard.clear();
    await run.play(0, 2);
    await run.play(0, 3);
    await run.play(0, 4);
    expect(run.heard.single.room, 4);
    expect(run.heard.single.after, lessThan(0.1));
    expect(run.mostLoads, 1);
  });

  test('leaving the run while a loop loads gives it up', () async {
    final run = _Run(31);
    await run.fall(4);
    await run.play(0, 5, steps: 300);
    expect(run.player.loadingNow, isNotEmpty);
    run.service.leaveRun(ended: false);
    expect(run.player.held, {_name(1)});
    expect(run.player.loadingNow, {_name(1)});

    // On Home.
    for (var i = 0; i < 40 * stepsPerSecond; i++) {
      await run.player.tick();
    }

    // The next run gets into Endless as well, with its own rooms.
    run.state
      ..step = 0
      ..cameraDepth = 0
      ..roomEndDepth = 0;
    run.heard.clear();
    await run.fall(5);
    final (:room, :after, :file) = run.heard.first;
    expect((room, file), (1, _name(0)));
    expect(after, closeTo(0, 0.1));
    expect(run.heard.length, greaterThanOrEqualTo(4));
    expect(run.mostHeld, 2);
  });
}

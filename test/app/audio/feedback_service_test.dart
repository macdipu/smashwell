import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/audio/sound_player.dart';
import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';

import 'fakes.dart';

final _balance = Balance.parse(
  File('assets/config/balance.json').readAsStringSync(),
);

const _throw = BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 20);
const _crash = Crashed(
  paneId: 1,
  type: PaneType.flat,
  ballsLost: 8,
  ballsLeft: 20,
);

PaneBroken _break([BreakCause cause = BreakCause.ball]) => PaneBroken(
  paneId: 1,
  type: PaneType.flat,
  cause: cause,
  releasedShards: const [1],
  x: 0,
  depth: 10,
  z: 0,
);

GemBroken _gem(int streak) => GemBroken(
  gemId: 1,
  kind: GemKind.amber,
  ballsGained: 3,
  ballsLeft: 20,
  streak: streak,
  x: 0,
  depth: 10,
  z: 0,
);

class _Rig {
  _Rig({
    Map<Sfx, int> files = shippedFiles,
    Set<String> missing = const {},
    int seed = 1,
  }) : player = FakePlayer(missing: missing) {
    service = FeedbackService(
      player: player,
      vibrator: vibrator,
      lowBalls: _balance.lowBalls,
      files: files,
      random: Random(seed),
      now: () => time,
    );
    addTearDown(service.dispose);
  }

  final FakePlayer player;
  final vibrator = FakeVibrator();
  late final FeedbackService service;
  Duration time = Duration.zero;

  /// Sends [events] long after the ones before, and returns the new sounds.
  List<String> send(
    List<GameEvent> events, {
    int afterMs = 1000,
    int balls = 20,
    RunPhase phase = RunPhase.playing,
  }) {
    time += Duration(milliseconds: afterMs);
    final before = player.played.length;
    service.onEvents(events, FakeState(ballCount: balls, phase: phase));
    return player.files.sublist(before);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Lets the loading of the other pitches finish. Works in every test zone.
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.value();
    }
  }

  Future<_Rig> ready({
    Map<Sfx, int> files = shippedFiles,
    Set<String> missing = const {},
    int seed = 1,
  }) async {
    final rig = _Rig(files: files, missing: missing, seed: seed);
    await rig.service.preload();
    await settle();
    return rig;
  }

  /// Plays the whole scripted run. Each line is a step, its sounds without the
  /// number of a freely chosen file, and its vibration.
  Future<List<String>> playScript(Map<Sfx, int> files) async {
    final rig = await ready(files: files);
    final sim = ScriptedGameSim(_balance);
    final log = <String>[];
    while (sim.state.phase != RunPhase.ended) {
      final events = sim.step();
      if (events.isEmpty) continue;
      rig.time = Duration(
        microseconds: sim.state.step * 1000000 ~/ stepsPerSecond,
      );
      final (sounds, felt) = (
        rig.player.played.length,
        rig.vibrator.felt.length,
      );
      rig.service.onEvents(events, sim.state);
      final names = [
        for (final file in rig.player.files.skip(sounds))
          file
              .replaceFirst('sfx_', '')
              .replaceFirst(RegExp(r'(?<=throw|break|crack|crash)_\d\d$'), ''),
        for (final vibration in rig.vibrator.felt.skip(felt)) vibration.name,
      ];
      if (names.isNotEmpty) log.add('${sim.state.step} ${names.join(' ')}');
    }
    return log;
  }

  /// The throws that fill the end of the script.
  final burst = [
    for (var step = 1396; step <= 1492; step += 8) '$step throw',
    for (var step = 1566; step < 1718; step += 8) '$step throw',
    '1718 throw low_01', // Five balls left.
  ];

  // Written by hand from the script and the table in docs/audio.md.
  test('the scripted run gives every sound and vibration', () async {
    expect(await playScript(shippedFiles), [
      '120 throw',
      '134 gem_01 light',
      '180 throw',
      '194 break light',
      '240 throw',
      '254 gem_02 light',
      '300 throw',
      '314 break light',
      '330 throw',
      '360 throw',
      '374 gem_03 light',
      '420 throw', // Collecting the power-up at 434 is silent.
      '480 throw',
      '494 break light',
      '540 throw',
      '551 gem_04 light',
      '600 power_01 medium', // Feather used.
      '660 throw',
      '667 crack light',
      '690 throw',
      '695 break light',
      '732 throw',
      '739 gem_05 light',
      '780 throw',
      '788 gem_06 light',
      '828 throw',
      '840 break light',
      '900 throw',
      '914 gem_07 light',
      '960 throw',
      '974 streak_01 gem_08 medium', // Also streak level 1.
      '1020 throw',
      '1034 break light',
      '1152 throw', // The gem missed at 1200 is silent.
      '1206 throw',
      '1220 break light',
      '1320 crash strong', // The rest of the pane breaks without a sound.
      '1350 throw',
      '1361 gem_01 light', // The crash ended the streak.
      '1370 throw',
      '1380 throw',
      '1388 throw',
      '1392 break light',
      ...burst,
      '1800 crash strong',
    ]);
  });

  test('later sounds use the file for their level or type', () async {
    final rig = await ready();
    expect(
      [
        for (final level in [1, 2, 3])
          ...rig.send([StreakLevelChanged(level: level, ballsPerThrow: 2)]),
        for (final kind in PowerUpKind.values)
          ...rig.send([PowerUpUsed(kind: kind)]),
      ],
      [
        'sfx_streak_01',
        'sfx_streak_02',
        'sfx_streak_03',
        'sfx_power_01',
        'sfx_power_02',
        'sfx_power_03',
      ],
    );
    expect(
      rig.send([const StreakLevelChanged(level: 0, ballsPerThrow: 1)]),
      isEmpty,
    );
  });

  test('every file in assets/audio is used, and none is missing', () {
    final wanted = {
      for (final MapEntry(key: sfx, value: count) in shippedFiles.entries)
        for (var i = 1; i <= count; i++) '${sfx.file(i)}.ogg',
    };
    final made = {
      for (final file in Directory('assets/audio').listSync())
        if (file.uri.pathSegments.last case final name
            when Sfx.values.any((sfx) => name.startsWith('sfx_${sfx.id}_')))
          name,
    };
    expect(wanted, made);
    expect(shippedFiles.keys, unorderedEquals(Sfx.values));
  });

  test('a file is not repeated, and pitch varies by up to 6%', () async {
    final rig = await ready();
    for (final event in [_break(), _throw, _crash]) {
      rig.player.played.clear();
      for (var i = 0; i < 300; i++) {
        rig.send([event]);
      }
      final files = rig.player.files;
      expect(files, hasLength(300));
      for (var i = 1; i < files.length; i++) {
        expect(files[i], isNot(files[i - 1]));
      }
      expect(files.toSet(), hasLength(event is PaneBroken ? 6 : 2));
      final pitches = {for (final s in rig.player.played) s.clip.pitch};
      expect(pitches, hasLength(3));
      expect(pitches, everyElement(inInclusiveRange(0.94, 1.06)));
    }
  });

  group('the screens', () {
    test('play each sound in tune, without vibration', () async {
      final rig = await ready();
      for (var i = 0; i < 20; i++) {
        MenuSound.values.forEach(rig.service.playMenu);
      }
      expect(rig.player.files.take(3), [
        'sfx_menu_01',
        'sfx_menu_02',
        'sfx_menu_03',
      ]);
      expect({for (final sound in rig.player.played) sound.clip.pitch}, {1.0});
      expect(rig.vibrator.felt, isEmpty);
      expect({for (final step in rig.player.from) step.step}, {0});
    });

    test('give way to the run, and a record only to a crash', () async {
      final rig = await ready();
      MenuSound.values.forEach(rig.service.playMenu);
      final [tap, back, record] = [
        for (final sound in rig.player.played) sound.priority,
      ];
      rig.player.played.clear();
      rig
        ..send([_throw, _gem(1), _break()])
        ..send([_crash]);
      final run = [for (final sound in rig.player.played) sound.priority];
      expect(run, everyElement(greaterThan(tap)));
      expect(back, tap);
      expect(run.where((priority) => priority > record), hasLength(1));
      expect(run.last, greaterThan(record));
    });

    testWidgets('a pause looks anew at other apps, when it begins and when it '
        'ends', (tester) async {
      final rig = await ready();
      rig.service.paused = true;
      expect(rig.player.restarts, 1);
      rig.service.paused = false;
      expect(rig.player.restarts, 2);
      expect(rig.player.started, isTrue);
      // The output that is off stays off.
      rig.service
        ..soundOn = false
        ..paused = true
        ..paused = false;
      expect(rig.player.restarts, 2);
      expect(rig.player.started, isFalse);
    });

    test('a record that still sounds ends when a run starts', () async {
      final rig = await ready();
      rig.service
        ..playMenu(MenuSound.tap)
        ..startRun();
      expect(rig.player.ended, isEmpty, reason: 'only a record');
      rig.service
        ..playMenu(MenuSound.record)
        ..startRun()
        ..startRun();
      expect(rig.player.ended, ['sfx_menu_03']);
    });

    testWidgets('are heard while a run is paused, but not behind another app', (
      tester,
    ) async {
      final rig = await ready();
      rig.service
        ..paused = true
        ..playMenu(MenuSound.tap);
      expect(rig.player.files, ['sfx_menu_01']);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      rig.service.playMenu(MenuSound.tap);
      expect(rig.player.started, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(rig.player.started, isTrue);
      rig.service
        ..soundOn = false
        ..playMenu(MenuSound.tap);
      expect(rig.player.files, hasLength(1));
    });

    test('are silent until their own file is there', () async {
      final rig = _Rig()..player.loading = Completer();
      final ready = rig.service.preload();
      rig.service.playMenu(MenuSound.tap);
      final first = rig.player.loading!;
      rig.player.loading = Completer();
      first.complete();
      await ready;
      rig.service
        ..playMenu(MenuSound.back)
        ..playMenu(MenuSound.tap);
      expect(rig.player.files, ['sfx_menu_01']);
      rig.player.loading!.complete();
      await settle();
      expect(rig.player.files, hasLength(1), reason: 'none comes late');
      rig.service.playMenu(MenuSound.back);
      expect(rig.player.files.last, 'sfx_menu_02');
    });
  });

  test('chimes and chords stay in tune, and rise up to the eighth', () async {
    final rig = await ready();
    final chimes = [
      for (final streak in [1, 2, 7, 8, 9, 30]) ...rig.send([_gem(streak)]),
    ];
    expect(chimes, [
      'sfx_gem_01',
      'sfx_gem_02',
      'sfx_gem_07',
      'sfx_gem_08',
      'sfx_gem_08',
      'sfx_gem_08',
    ]);
    rig.send([const StreakLevelChanged(level: 2, ballsPerThrow: 3)]);
    expect(rig.player.played.map((s) => s.clip.pitch), everyElement(1.0));
  });

  test('many hits at once make one sound of each kind', () async {
    final rig = await ready();
    final sounds = rig.send([
      _throw,
      _break(),
      _gem(3),
      _break(),
      _gem(4),
      _break(),
    ]);
    expect(sounds, hasLength(3));
    expect(sounds.first, 'sfx_gem_04');
    expect(rig.vibrator.felt, [Vibration.light]);
  });

  test('hits in the next few steps join the first one', () async {
    final rig = await ready();
    expect(rig.send([_break()]), hasLength(1));
    expect(rig.send([_break()], afterMs: 17), isEmpty);
    expect(rig.send([_break()], afterMs: 17), isEmpty);
    expect(rig.send([_break()], afterMs: 17), hasLength(1));
    expect(rig.send([_gem(1)], afterMs: 0), hasLength(1));
    expect(rig.send([_gem(2)], afterMs: 17), hasLength(1));
  });

  test('every throw is one sound, also right after another', () async {
    final rig = await ready();
    expect(rig.send([_throw]), hasLength(1));
    expect(rig.send([_throw], afterMs: 17), hasLength(1));
    // Late steps are played in one frame.
    expect(rig.send([_throw], afterMs: 0), hasLength(1));
  });

  test('a crash plays no normal break, and matters most', () async {
    final rig = await ready();
    expect(
      rig.send([_crash, _break(BreakCause.crash)]).single,
      startsWith('sfx_crash_'),
    );
    rig.send([_throw, _break(), _gem(1)]);
    final [crash, gem, glass, ball] = rig.player.played;
    expect(crash.priority, greaterThan(gem.priority));
    expect(gem.priority, greaterThan(glass.priority));
    expect(glass.priority, greaterThan(ball.priority));
  });

  // For a second after a crash, glass in the way breaks without a Crashed.
  test('glass that shatters at no cost sounds like a normal break', () async {
    final rig = await ready()
      ..send([_crash, _break(BreakCause.crash)]);
    expect(
      rig.send([_break(BreakCause.crash)]).single,
      startsWith('sfx_break_'),
    );
    expect(rig.vibrator.felt, [Vibration.strong, Vibration.light]);
  });

  test('a weaker vibration does not cut off a stronger one', () async {
    final rig = await ready()
      ..send([_crash])
      ..send([_break()], afterMs: 50);
    expect(rig.vibrator.felt, [Vibration.strong]);
    rig.send([_break()], afterMs: 30);
    expect(rig.vibrator.felt, [Vibration.strong, Vibration.light]);
    rig.send([_crash], afterMs: 5);
    expect(rig.vibrator.felt.last, Vibration.strong);
  });

  test('sound and vibration are switched off separately', () async {
    final rig = await ready();
    expect(rig.player.started, isTrue);
    rig.service.soundOn = false;
    expect(rig.player.started, isFalse);
    expect(rig.send([_break()]), isEmpty);
    expect(rig.vibrator.felt, hasLength(1));

    rig.service
      ..soundOn = true
      ..vibrationOn = false;
    expect(rig.player.started, isTrue);
    expect(rig.send([_break()]), hasLength(1));
    expect(rig.vibrator.felt, hasLength(1));
  });

  test('switched off before loading, it stays off', () async {
    final rig = _Rig()..service.soundOn = false;
    await rig.service.preload();
    expect(rig.player.loaded, isNotEmpty);
    expect(rig.player.started, isFalse);
  });

  test('missing files are skipped, and the others still play', () async {
    final rig = await ready(
      missing: {'sfx_break_01', 'sfx_break_02', 'sfx_gem_02'},
    );
    final breaks = {
      for (var i = 0; i < 100; i++) ...rig.send([_break()]),
    };
    expect(breaks, {
      'sfx_break_03',
      'sfx_break_04',
      'sfx_break_05',
      'sfx_break_06',
    });
    expect(rig.send([_gem(2)]), isEmpty);
    expect(rig.vibrator.felt, hasLength(101));
  });

  test('sound starts once each kind has one file', () async {
    final rig = _Rig()..player.loading = Completer();
    final ready = rig.service.preload();
    expect(
      rig.player.loads.single,
      unorderedEquals(<SoundClip>[
        (file: 'sfx_throw_01', pitch: 1),
        (file: 'sfx_break_01', pitch: 1),
        (file: 'sfx_gem_01', pitch: 1),
        (file: 'sfx_crash_01', pitch: 1),
        (file: 'sfx_low_01', pitch: 1),
        (file: 'sfx_crack_01', pitch: 1),
        (file: 'sfx_streak_01', pitch: 1),
        (file: 'sfx_power_01', pitch: 1),
        (file: 'sfx_menu_01', pitch: 1),
      ]),
    );

    final first = rig.player.loading!;
    rig.player.loading = Completer();
    first.complete();
    await ready;
    expect(rig.player.started, isTrue);
    expect(rig.send([_throw, _break(), _gem(1)]), hasLength(3));

    // The other files come before the other pitches.
    expect(rig.player.loads.last, hasLength(21));
    expect(rig.player.loads.last.map((clip) => clip.pitch).toSet(), {1.0});
    rig.player.loading!.complete();
    await settle();
    expect(rig.player.loads.last, hasLength(26));
    expect(rig.player.loaded, hasLength(56));
    for (var i = 0; i < 100; i++) {
      rig.send([_break()]);
    }
    expect({for (final s in rig.player.played) s.clip.pitch}, hasLength(3));
  });

  test('disposed while loading the rest, it loads no more', () async {
    final rig = _Rig()..player.loading = Completer();
    final ready = rig.service.preload();
    final first = rig.player.loading!;
    rig.player.loading = Completer();
    first.complete();
    await ready;
    rig.service.dispose();
    rig.player.loading!.complete();
    await settle();
    expect(rig.player.loads, hasLength(2));
    expect(rig.player.started, isFalse);
  });

  test('disposed while loading, it never starts', () async {
    final rig = _Rig()..player.loading = Completer();
    final ready = rig.service.preload();
    rig.service.dispose();
    rig.player.loading!.complete();
    await ready;
    await settle();
    expect(rig.player.started, isFalse);
    expect(rig.player.loads, hasLength(1));
  });

  testWidgets('after dispose nothing plays, vibrates or starts', (
    tester,
  ) async {
    final rig = await ready();
    rig.send([_throw], balls: 3);
    final stops = rig.player.stops;
    rig.service.dispose();
    expect(rig.player.stops, stops + 1);
    expect(rig.player.started, isFalse);

    final (played, felt) = (rig.player.played.length, rig.vibrator.felt.length);
    rig.time += const Duration(seconds: 5);
    await tester.pump(const Duration(seconds: 5));
    rig
      ..send([_throw, _break()], balls: 3)
      ..service.soundOn = true
      ..service.paused = false
      ..time += const Duration(seconds: 5);
    await tester.pump(const Duration(seconds: 5));
    expect(rig.player.started, isFalse);
    expect(rig.player.played, hasLength(played));
    expect(rig.vibrator.felt, hasLength(felt));
  });

  testWidgets('made behind another app, it waits', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    final rig = await ready();
    expect(rig.player.started, isFalse);
    expect(rig.send([_break()]), isEmpty);
    expect(rig.vibrator.felt, isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(rig.player.started, isTrue);
  });

  test('every vibration has a strength that Android takes', () {
    for (final vibration in Vibration.values) {
      expect(vibration.strength, inInclusiveRange(1, 255));
      expect(vibration.milliseconds, greaterThan(0));
    }
  });

  test('the time of the step goes along for the log', () async {
    final rig = await ready();
    rig.service.onEvents([_break()], FakeState(), stepBegan: 1234);
    expect(rig.player.from.single, (
      step: 7,
      at: const Duration(microseconds: 1234),
    ));
  });

  test('before loading there is vibration but no sound', () {
    final rig = _Rig();
    expect(rig.send([_break()]), isEmpty);
    expect(rig.vibrator.felt, [Vibration.light]);
  });

  testWidgets('silent while paused or not in front', (tester) async {
    final rig = await ready();
    void state(AppLifecycleState next) =>
        tester.binding.handleAppLifecycleStateChanged(next);

    final stops = rig.player.stops;
    rig.service.paused = true;
    expect(rig.player.stops, stops + 1);
    expect(rig.player.started, isTrue, reason: 'awake for the panel');
    expect(rig.send([_break()]), isEmpty);
    expect(rig.vibrator.felt, isEmpty);

    state(AppLifecycleState.inactive);
    rig.service.paused = false;
    expect(rig.player.started, isFalse);

    state(AppLifecycleState.resumed);
    expect(rig.player.started, isTrue);
    expect(rig.send([_break()]), hasLength(1));

    state(AppLifecycleState.inactive);
    expect(rig.player.started, isFalse);
    final felt = rig.vibrator.felt.length;
    rig.send([_break()]);
    expect(rig.vibrator.felt, hasLength(felt));
    state(AppLifecycleState.resumed);
  });

  testWidgets('the heartbeat repeats while balls are low', (tester) async {
    final rig = await ready();
    int beats() => rig.player.files.where((f) => f == 'sfx_low_01').length;
    Future<void> wait(int seconds) async {
      for (var i = 0; i < seconds; i++) {
        rig.time += const Duration(seconds: 1);
        await tester.pump(const Duration(seconds: 1));
      }
    }

    rig.send([_throw], balls: 6);
    await wait(3);
    expect(beats(), 0);

    rig
      ..send([_throw], balls: 5)
      ..send([_throw], balls: 4);
    expect(beats(), 1);
    await wait(3);
    expect(beats(), 4);

    rig.service.paused = true;
    await wait(3);
    expect(beats(), 4);
    rig.service.paused = false;
    await wait(1);
    expect(beats(), 6);

    // Entering a world changes nothing while balls are low.
    rig.send([
      const WorldEntered(world: 2),
      const RoomEntered(world: 2, room: 1),
    ], balls: 4);
    await wait(2);
    expect(beats(), 8);

    rig.send([_gem(1)], balls: 7);
    await wait(3);
    expect(beats(), 8);

    rig.send([_crash, _break(BreakCause.crash)], balls: 5);
    expect(beats(), 9);
    rig.send(
      [const RunEnded(depth: 1, world: 1, room: 1, steps: 9)],
      balls: 0,
      phase: RunPhase.ended,
    );
    await wait(3);
    expect(beats(), 9);

    rig.send([_throw], balls: 5);
    expect(beats(), 10);
    // A run that was left, and the first step of the next one.
    rig.send([const WorldEntered(world: 1)], balls: 30);
    await wait(3);
    expect(beats(), 10);
  });

  testWidgets('leaving a run before its end stops all sounds', (tester) async {
    final rig = await ready();
    int beats() => rig.player.files.where((f) => f == 'sfx_low_01').length;
    // The run breaks down, so it never sends RunEnded.
    rig.send([_throw], balls: 3);
    expect(beats(), 1);
    final stops = rig.player.stops;
    rig.service.leaveRun(ended: false);
    expect(rig.player.stops, stops + 1);
    expect(rig.player.started, isTrue, reason: 'awake for the next run');
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 3));
    expect(beats(), 1);
    // The next run can be low on balls too.
    rig.send([_throw], balls: 3);
    expect(beats(), 2);
    rig.service.dispose();
  });

  for (final ended in [false, true]) {
    testWidgets('a run left while paused leaves no heartbeat, ended: $ended', (
      tester,
    ) async {
      final rig = await ready();
      int beats() => rig.player.files.where((f) => f == 'sfx_low_01').length;
      rig.send([_throw], balls: 3);
      expect(beats(), 1);
      rig.service.paused = true;
      final stops = rig.player.stops;
      rig.service.leaveRun(ended: ended);
      expect(rig.service.paused, isFalse);
      expect(rig.player.stops, stops, reason: 'the tap that left it is heard');
      expect(rig.player.started, isTrue, reason: 'awake for the next run');
      await tester.pump(const Duration(seconds: 3));
      expect(beats(), 1);
      rig.service.dispose();
    });
  }

  testWidgets('after a run ended, its last sounds play out', (tester) async {
    final rig = await ready();
    rig.send([_throw], balls: 3);
    final stops = rig.player.stops;
    final played = rig.player.played.length;
    rig.service.leaveRun(ended: true);
    await tester.pump(const Duration(seconds: 3));
    expect(rig.player.stops, stops);
    expect(rig.player.started, isTrue);
    expect(rig.player.played, hasLength(played), reason: 'no heartbeat');
    rig.service.dispose();
  });

  /// Every repeating timer that [work] starts.
  List<Timer> timersOf(void Function() work) {
    final timers = <Timer>[];
    runZoned(
      work,
      zoneSpecification: ZoneSpecification(
        createPeriodicTimer: (self, parent, zone, period, callback) {
          final timer = parent.createPeriodicTimer(zone, period, callback);
          timers.add(timer);
          return timer;
        },
      ),
    );
    return timers;
  }

  test('no timer runs without a heartbeat file', () async {
    final rig = await ready(files: {...shippedFiles, Sfx.low: 0});
    expect(timersOf(() => rig.send([_throw], balls: 1)), isEmpty);
  });

  test('dispose ends the heartbeat timer', () async {
    final rig = await ready();
    final timer = timersOf(() => rig.send([_throw], balls: 1)).single;
    expect(timer.isActive, isTrue);
    rig.service.dispose();
    expect(timer.isActive, isFalse);
  });
}

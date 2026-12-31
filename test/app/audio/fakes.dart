import 'dart:async';

import 'package:smashwell/app/audio/music_player.dart';
import 'package:smashwell/app/audio/sound_player.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Writes down what it is asked to do.
class FakePlayer implements SoundPlayer {
  FakePlayer({this.missing = const {}});

  /// Files that do not load.
  final Set<String> missing;
  final loaded = <SoundClip>{};
  final played = <({SoundClip clip, int priority})>[];
  final from = <StepTime>[];
  bool started = false;

  /// Makes [play] and [stop] throw.
  bool fails = false;

  /// Each load waits here, if set.
  Completer<void>? loading;
  final loads = <List<SoundClip>>[];
  int stops = 0;
  int restarts = 0;

  /// The files that were asked to fade out.
  final ended = <String>[];

  List<String> get files => [for (final sound in played) sound.clip.file];

  /// Those of the screens, and those of the run.
  List<String> get menuFiles => [...files.where(_isMenu)];
  List<String> get runFiles => [...files.where((file) => !_isMenu(file))];
  static bool _isMenu(String file) => file.startsWith('sfx_menu_');

  @override
  Future<Set<SoundClip>> load(List<SoundClip> clips) async {
    loads.add(clips);
    await loading?.future;
    final ready = clips.where((clip) => !missing.contains(clip.file)).toSet();
    loaded.addAll(ready);
    return ready;
  }

  @override
  void start() => started = true;

  @override
  void stop() {
    if (fails) throw StateError('stop');
    started = false;
    stops++;
  }

  /// Counts as a stop too, because it ends every sound.
  @override
  void restart() {
    if (fails) throw StateError('restart');
    started = true;
    stops++;
    restarts++;
  }

  @override
  void end(SoundClip clip) {
    if (fails) throw StateError('end');
    ended.add(clip.file);
  }

  @override
  void play(SoundClip clip, {required int priority, required StepTime from}) {
    if (fails) throw StateError('play');
    played.add((clip: clip, priority: priority));
    this.from.add(from);
  }
}

class FakeVibrator implements Vibrator {
  final felt = <Vibration>[];

  @override
  void vibrate(Vibration vibration, {required StepTime from}) =>
      felt.add(vibration);
}

/// Only what the service reads.
class FakeState implements GameState {
  FakeState({this.ballCount = 20, this.phase = RunPhase.playing});

  @override
  final int ballCount;
  @override
  final RunPhase phase;
  @override
  int get step => 7;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Writes down what it is asked to do, as short lines.
class FakeMusic implements MusicPlayer {
  FakeMusic({this.missing = const {}});

  /// Files that do not load.
  final Set<String> missing;
  final calls = <String>[];
  final syncs = <StepTime>[];

  /// What can be played now, and what plays.
  final loaded = <String>{};
  final _loadingNow = <String, Object>{};

  /// What is being decoded.
  Set<String> get loadingNow => {..._loadingNow.keys};

  /// What takes memory: all that is loaded or loading.
  Set<String> get held => {...loaded, ..._loadingNow.keys};
  String? playing;
  double level = 0;

  /// Each load waits here, if set.
  Completer<void>? loading;

  /// Makes every call but [load] throw.
  bool fails = false;

  /// The calls since the last time this was asked.
  List<String> take() {
    final taken = [...calls];
    calls.clear();
    return taken;
  }

  void _note(String call) {
    if (fails) throw StateError(call);
    calls.add(call);
  }

  @override
  Future<bool> load(String file) async {
    calls.add('load $file');
    final load = _loadingNow[file] = Object();
    await loading?.future;
    if (!identical(_loadingNow[file], load)) return false;
    _loadingNow.remove(file);
    return !missing.contains(file) && loaded.add(file);
  }

  @override
  void unload(String file) {
    _note('unload $file');
    if (!loaded.remove(file) && _loadingNow.remove(file) == null) {
      throw StateError('$file is not loaded');
    }
  }

  @override
  void start(String file, {required StepTime from, required double level}) {
    _note('start $file at ${from.step}');
    if (!loaded.contains(file) && !_loadingNow.containsKey(file)) {
      throw StateError('$file is not there');
    }
    playing = file;
    this.level = level;
    syncs.add(from);
  }

  @override
  void change(String file, {required Duration fade}) {
    _note('change to $file in ${fade.inMilliseconds}');
    if (!loaded.contains(file)) throw StateError('$file is not loaded');
    if (playing == null) throw StateError('nothing plays');
    playing = file;
  }

  @override
  void sync(StepTime from) {
    if (playing == null) throw StateError('nothing plays');
    syncs.add(from);
  }

  @override
  void setLevel(double level, {required Duration fade}) {
    _note('level $level in ${fade.inMilliseconds}');
    this.level = level;
  }

  @override
  void dip(double change, {required Duration time}) =>
      _note('dip $change for ${time.inMilliseconds}');

  @override
  void stop({Duration fade = Duration.zero}) {
    _note('stop in ${fade.inMilliseconds}');
    playing = null;
  }
}

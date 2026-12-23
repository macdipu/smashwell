import 'dart:async';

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

  /// Each load waits here, if set.
  Completer<void>? loading;
  final loads = <List<SoundClip>>[];
  int stops = 0;

  /// Playing, starting and stopping throw.
  bool breaks = false;
  void _mayBreak() {
    if (breaks) throw StateError('sound');
  }

  List<String> get files => [for (final sound in played) sound.clip.file];

  @override
  Future<Set<SoundClip>> load(List<SoundClip> clips) async {
    loads.add(clips);
    await loading?.future;
    final ready = clips.where((clip) => !missing.contains(clip.file)).toSet();
    loaded.addAll(ready);
    return ready;
  }

  @override
  void start() {
    _mayBreak();
    started = true;
  }

  @override
  void stop() {
    _mayBreak();
    started = false;
    stops++;
  }

  @override
  void play(SoundClip clip, {required int priority, required StepTime from}) {
    _mayBreak();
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

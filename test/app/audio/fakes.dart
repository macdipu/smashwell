import 'package:smashwell/app/audio/sound_player.dart';

/// Writes down what it is asked to do.
class FakePlayer implements SoundPlayer {
  FakePlayer({this.missing = const {}});

  /// Files that do not load.
  final Set<String> missing;
  final loaded = <SoundClip>{};
  final played = <({SoundClip clip, int priority})>[];
  bool started = false;
  int stops = 0;

  List<String> get files => [for (final sound in played) sound.clip.file];

  @override
  Future<Set<SoundClip>> load(List<SoundClip> clips) async {
    loaded.addAll(clips.where((clip) => !missing.contains(clip.file)));
    return loaded;
  }

  @override
  void start() => started = true;

  @override
  void stop() {
    started = false;
    stops++;
  }

  @override
  void play(SoundClip clip, {required int priority}) =>
      played.add((clip: clip, priority: priority));
}

class FakeVibrator implements Vibrator {
  final felt = <Vibration>[];

  @override
  void vibrate(Vibration vibration) => felt.add(vibration);
}

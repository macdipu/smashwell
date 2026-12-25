/// One sound file at one pitch. A pitch of 1 is the file as it is.
typedef SoundClip = ({String file, double pitch});

/// When a simulation step began: its number in the run, and the time on the
/// clock of `Timeline.now`. Only for logs that measure the delay.
typedef StepTime = ({int step, Duration at});

/// Plays short sounds from `assets/audio/`.
abstract interface class SoundPlayer {
  /// Gets more [clips] ready and returns those of them that can be played.
  /// Never throws.
  Future<Set<SoundClip>> load(List<SoundClip> clips);

  /// Keeps the sound output awake, so that the next sound is not late.
  void start();

  /// Ends every sound and lets the output sleep.
  void stop();

  /// Ends every sound and keeps the output awake. Looks anew at what other apps
  /// play. During a call or a short interruption, all stays quiet until it is
  /// over.
  void restart();

  /// Fades out a clip that still plays, in a moment.
  void end(SoundClip clip);

  /// Plays a loaded clip at once. At most 8 play at the same time: a new one
  /// ends the oldest of the lowest [priority], or is not played if all the
  /// others matter more.
  void play(SoundClip clip, {required int priority, required StepTime from});
}

/// From weak to strong. The numbers are only felt, so they are not balance
/// values. A phone without strength control uses the time alone.
enum Vibration {
  light(milliseconds: 20, strength: 90),
  medium(milliseconds: 35, strength: 160),
  strong(milliseconds: 70, strength: 255);

  Vibration({required this.milliseconds, required this.strength});

  final int milliseconds;

  /// 1 to 255.
  final int strength;
}

abstract interface class Vibrator {
  /// Replaces a vibration that is still running. Does nothing on a phone that
  /// cannot vibrate.
  void vibrate(Vibration vibration, {required StepTime from});
}

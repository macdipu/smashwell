import 'package:smashwell/app/audio/sound_player.dart' show StepTime;

/// Plays the music loops from `assets/audio/`, one at a time.
///
/// All loops have the same length, tempo and beats. A loop is always heard at
/// the place of the simulation: its first beat is the first step of the run.
/// Levels are in decibels, and 0 is the file as it is.
abstract interface class MusicPlayer {
  /// Gets [file] ready, which may take some seconds. Returns whether all of it
  /// can be played. Never throws.
  Future<bool> load(String file);

  /// Frees the memory of [file], or gives up loading it. Then [load] returns
  /// false. If it is playing, it goes on to its end.
  void unload(String file);

  /// Plays a loop that is loaded, or that is loading and comes in as soon as it
  /// can. The place in it belongs to [from]. Ends anything that still plays.
  void start(String file, {required StepTime from, required double level});

  /// Fades over to another loaded loop, at the same place.
  void change(String file, {required Duration fade});

  /// Tells where the run is now. If the music is too far from it, it jumps to
  /// the right place just before the next beat.
  void sync(StepTime from);

  /// Changes the level to stay.
  void setLevel(double level, {required Duration fade});

  /// Changes the level by [change] for a while.
  void dip(double change, {required Duration time});

  /// Fades out and ends. With no [fade] it is silent at once.
  void stop({Duration fade = Duration.zero});
}

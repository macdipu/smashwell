import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:smashwell/app/audio/sound_player.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The kinds of game sound, from the first to be dropped to the last.
enum Sfx {
  throwBall('throw'),
  low('low'),
  crack('crack'),
  breakGlass('break'),
  gem('gem', tuned: true),
  streak('streak', tuned: true),
  power('power'),
  crash('crash');

  Sfx(this.id, {this.tuned = false});

  final String id;

  /// In tune with the music, so its pitch is never varied.
  final bool tuned;

  /// The name of file [number], counted from 1.
  String file(int number) => 'sfx_${id}_${'$number'.padLeft(2, '0')}';
}

/// How many files each sound has in `assets/audio/`. A sound with 0 is silent.
/// When T039a adds files, change only the number here.
const Map<Sfx, int> shippedFiles = {
  Sfx.throwBall: 2,
  Sfx.low: 0,
  Sfx.crack: 0,
  Sfx.breakGlass: 6,
  Sfx.gem: 8,
  Sfx.streak: 0,
  Sfx.power: 0,
  Sfx.crash: 2,
};

/// Plays the sound and vibration for game events, by the table in
/// `docs/audio.md`. Plays nothing while the app is not in front.
class FeedbackService {
  FeedbackService({
    required this._player,
    required this._vibrator,
    required this._lowBalls,
    this._files = shippedFiles,
    Random? random,
    Duration Function()? now,
  }) : _random = random ?? Random(),
       _now = now ?? _stopwatch() {
    _inFront = switch (WidgetsBinding.instance.lifecycleState) {
      null || AppLifecycleState.resumed => true,
      _ => false,
    };
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _inFront = state == AppLifecycleState.resumed;
        _update();
      },
    );
  }

  static Duration Function() _stopwatch() {
    final watch = Stopwatch()..start();
    return () => watch.elapsed;
  }

  /// Each pitch is a loaded copy of the file, so more of them make the start
  /// slower.
  static const _pitches = [0.94, 1.0, 1.06];

  /// Balls of one throw hit within a few steps of each other. Hits closer
  /// than this are heard as one.
  static const _joinedHits = Duration(milliseconds: 40);
  static const _heartbeat = Duration(seconds: 1);

  final SoundPlayer _player;
  final Vibrator _vibrator;
  final int _lowBalls;
  final Map<Sfx, int> _files;

  /// Not the game's own generator, so sounds never change a room.
  final Random _random;
  final Duration Function() _now;
  late final AppLifecycleListener _lifecycle;

  Set<SoundClip> _loaded = const {};
  final Map<Sfx, Duration> _playedAt = {};
  final Map<Sfx, int> _lastNumber = {};
  Vibration? _vibration;
  Duration _vibrationEnd = Duration.zero;
  Timer? _heartbeatTimer;
  bool _ballsLow = false;

  bool _inFront = true;
  bool _soundOn = true;
  bool _paused = false;

  bool vibrationOn = true;

  bool get soundOn => _soundOn;
  set soundOn(bool value) {
    _soundOn = value;
    _update();
  }

  /// Set while the run is paused. Ends all sounds.
  bool get paused => _paused;
  set paused(bool value) {
    _paused = value;
    _update();
  }

  bool get _audible => _soundOn && _inFront && !_paused;

  /// Loads every sound. Wait for this before the first run. It never throws:
  /// a file that does not load is only silent.
  Future<void> preload() async {
    final wanted = [
      for (final MapEntry(key: sfx, value: count) in _files.entries)
        for (var number = 1; number <= count; number++)
          for (final pitch in sfx.tuned ? const [1.0] : _pitches)
            (file: sfx.file(number), pitch: pitch),
    ];
    _loaded = await _player.load(wanted);
    if (_loaded.length < wanted.length) {
      debugPrint(
        'Sounds not loaded: ${wanted.toSet().difference(_loaded).join(', ')}',
      );
    }
    _update();
  }

  /// Call right after the step that made [events].
  void onEvents(List<GameEvent> events) {
    // One sound of each kind for a step, however many things were hit. The
    // value is the file number, or null to choose one.
    final sounds = <Sfx, int?>{};
    Vibration? vibration;
    void feel(Vibration next) {
      if (next.index > (vibration?.index ?? -1)) vibration = next;
    }

    for (final event in events) {
      switch (event) {
        case BallThrown(:final ballsLeft):
          sounds[Sfx.throwBall] = null;
          _ballsLow = ballsLeft <= _lowBalls;
        case PaneCracked():
          sounds[Sfx.crack] = null;
          feel(Vibration.light);
        case PaneBroken(:final cause):
          // The Crashed in this step has its own sound. Without one, just
          // after a crash, the glass shatters at no cost.
          if (cause == BreakCause.crash && events.any((e) => e is Crashed)) {
            break;
          }
          sounds[Sfx.breakGlass] = null;
          feel(Vibration.light);
        case GemBroken(:final streak, :final ballsLeft):
          sounds[Sfx.gem] = min(streak, _files[Sfx.gem] ?? 0);
          feel(Vibration.light);
          _ballsLow = ballsLeft <= _lowBalls;
        case StreakLevelChanged(:final level):
          if (level == 0) break;
          sounds[Sfx.streak] = level;
          feel(Vibration.medium);
        case Crashed(:final ballsLeft):
          sounds[Sfx.crash] = null;
          feel(Vibration.strong);
          _ballsLow = ballsLeft <= _lowBalls;
        case PowerUpUsed(:final kind):
          // The files are in the order of the enum.
          sounds[Sfx.power] = kind.index + 1;
          feel(Vibration.medium);
        case WorldEntered():
        case RunEnded():
          // The next throw, gem or crash starts the heartbeat again.
          _ballsLow = false;
        case GemMissed():
        case PowerUpCollected():
        case PowerUpEnded():
        case RoomEntered():
          break;
      }
    }

    // What matters most goes first.
    for (final sfx in Sfx.values.reversed) {
      if (sounds.containsKey(sfx)) _play(sfx, sounds[sfx]);
    }
    if (vibration case final felt?) _vibrate(felt);
    _updateHeartbeat();
  }

  void _play(Sfx sfx, [int? number]) {
    if (!_audible) return;
    final now = _now();
    if (!sfx.tuned) {
      final last = _playedAt[sfx];
      if (last != null && now - last < _joinedHits) return;
    }
    final chosen = number ?? _choose(sfx);
    final clips = [
      for (final pitch in sfx.tuned ? const [1.0] : _pitches)
        if ((file: sfx.file(chosen), pitch: pitch) case final clip
            when _loaded.contains(clip))
          clip,
    ];
    if (clips.isEmpty) return;
    _playedAt[sfx] = now;
    _player.play(clips[_random.nextInt(clips.length)], priority: sfx.index);
  }

  /// A file that loaded, and not the last one unless it is the only one. 0 if
  /// there is none.
  int _choose(Sfx sfx) {
    final numbers = [
      for (var number = 1; number <= (_files[sfx] ?? 0); number++)
        if (_loaded.any((clip) => clip.file == sfx.file(number))) number,
    ];
    if (numbers.length > 1) numbers.remove(_lastNumber[sfx]);
    if (numbers.isEmpty) return 0;
    return _lastNumber[sfx] = numbers[_random.nextInt(numbers.length)];
  }

  void _vibrate(Vibration next) {
    if (!vibrationOn || !_inFront || _paused) return;
    final now = _now();
    // A new vibration ends the one before it, so a weaker one must not.
    final running = now < _vibrationEnd ? _vibration : null;
    if (running != null && running.index >= next.index) return;
    _vibration = next;
    _vibrationEnd = now + Duration(milliseconds: next.milliseconds);
    _vibrator.vibrate(next);
  }

  void _update() {
    // Not started before the sounds are there.
    if (_audible && _loaded.isNotEmpty) {
      _player.start();
    } else {
      _player.stop();
    }
    _updateHeartbeat();
  }

  void _updateHeartbeat() {
    final beat = _ballsLow && _audible && (_files[Sfx.low] ?? 0) > 0;
    if (!beat) {
      _heartbeatTimer?.cancel();
      _heartbeatTimer = null;
    } else if (_heartbeatTimer == null) {
      _play(Sfx.low);
      _heartbeatTimer = Timer.periodic(_heartbeat, (_) => _play(Sfx.low));
    }
  }

  void dispose() {
    _lifecycle.dispose();
    _heartbeatTimer?.cancel();
    _player.stop();
  }
}

import 'dart:async';
import 'dart:developer';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:smashwell/app/audio/sound_player.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The kinds of game sound, from the first to be dropped to the last.
enum Sfx {
  menu('menu', tuned: true),
  throwBall('throw'),
  low('low'),
  crack('crack'),
  breakGlass('break'),
  gem('gem', tuned: true),
  streak('streak', tuned: true),
  power('power', tuned: true),
  crash('crash');

  Sfx(this.id, {this.tuned = false});

  final String id;

  /// In tune with the music, so its pitch is never varied.
  final bool tuned;

  /// The name of file [number], counted from 1.
  String file(int number) => 'sfx_${id}_${'$number'.padLeft(2, '0')}';
}

/// How many files each sound has in `assets/audio/`. A sound with 0 is silent.
const Map<Sfx, int> shippedFiles = {
  Sfx.menu: 3,
  Sfx.throwBall: 2,
  Sfx.low: 1,
  Sfx.crack: 2,
  Sfx.breakGlass: 6,
  Sfx.gem: 8,
  Sfx.streak: 3,
  Sfx.power: 3,
  Sfx.crash: 2,
};

/// What the screens play, in the order of the files of [Sfx.menu].
enum MenuSound { tap, back, record }

/// Runs [use]. The game never depends on its sounds or on analytics, so an
/// error in them is only reported.
void guardFeedback(VoidCallback use) {
  try {
    use();
  } on Object catch (error, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'smashwell feedback',
      ),
    );
  }
}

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
       _now = now ?? (() => Duration(microseconds: Timeline.now)) {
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

  /// Each pitch but 1 is a copy of the file that takes time to make.
  static const _pitches = [0.94, 1.0, 1.06];

  /// Balls of one throw hit within a few steps of each other. Hits on glass
  /// closer than this are heard as one.
  static const _joinedHits = Duration(milliseconds: 40);
  static const Set<Sfx> _joined = {Sfx.crack, Sfx.breakGlass};
  static const _heartbeat = Duration(seconds: 1);

  final SoundPlayer _player;
  final Vibrator _vibrator;
  final int _lowBalls;
  final Map<Sfx, int> _files;

  /// Not the game's own generator, so sounds never change a room.
  final Random _random;
  final Duration Function() _now;
  late final AppLifecycleListener _lifecycle;

  final Set<SoundClip> _loaded = {};
  final Map<Sfx, Duration> _playedAt = {};
  final Map<Sfx, int> _lastNumber = {};
  Vibration? _vibration;
  Duration _vibrationEnd = Duration.zero;
  StepTime _step = (step: 0, at: Duration.zero);
  Timer? _heartbeatTimer;

  /// Played since the last run began.
  SoundClip? _recordClip;
  bool _ballsLow = false;

  bool _inFront = true;
  bool _soundOn = true;
  bool _paused = false;
  bool _disposed = false;

  bool vibrationOn = true;

  bool get soundOn => _soundOn;
  set soundOn(bool value) {
    _soundOn = value;
    _update();
  }

  /// Set while the run is paused. Ends all sounds of the run. Those of the
  /// screens can still be heard, for the panel of the pause.
  bool get paused => _paused;
  set paused(bool value) {
    _paused = value;
    // Also after the pause, to look anew at what other apps play.
    _endSounds();
  }

  bool get _awake => _inFront && !_disposed;
  bool get _active => _awake && !_paused;
  bool get _audible => _active && _soundOn;

  /// Not before the sounds are there.
  bool get _mayPlay => _awake && _soundOn && _loaded.isNotEmpty;

  /// Loads the first file of each sound. Wait for this before the first run.
  /// It never throws: a file that does not load is only silent.
  ///
  /// The other files follow in the background, and then the other pitches.
  /// All of them together take a few times as long.
  Future<void> preload() async {
    await _load([
      for (final MapEntry(key: sfx, value: count) in _files.entries)
        if (count > 0) (file: sfx.file(1), pitch: 1),
    ]);
    if (_disposed) return;
    _update();
    unawaited(_loadRest());
  }

  Future<void> _loadRest() async {
    await _load([
      for (final MapEntry(key: sfx, value: count) in _files.entries)
        for (var number = 2; number <= count; number++)
          (file: sfx.file(number), pitch: 1),
    ]);
    if (_disposed) return;
    _update();
    await _load([
      for (final MapEntry(key: sfx, value: count) in _files.entries)
        if (!sfx.tuned)
          for (var number = 1; number <= count; number++)
            if (_loaded.contains((file: sfx.file(number), pitch: 1.0)))
              for (final pitch in _pitches)
                if (pitch != 1) (file: sfx.file(number), pitch: pitch),
    ]);
  }

  Future<void> _load(List<SoundClip> clips) async {
    if (clips.isEmpty) return;
    final loaded = await _player.load(clips);
    _loaded.addAll(loaded);
    if (loaded.length < clips.length && !_disposed) {
      debugPrint(
        'Sounds not loaded: ${clips.toSet().difference(loaded).join(', ')}',
      );
    }
  }

  /// Call right after the step that made [events], with the [state] after it.
  ///
  /// [stepBegan] is `Timeline.now` from just before the step. The log measures
  /// the delay from it, or from this call without it.
  void onEvents(List<GameEvent> events, GameState state, {int? stepBegan}) {
    _step = (
      step: state.step,
      at: stepBegan == null ? _now() : Duration(microseconds: stepBegan),
    );
    // One sound of each kind for a step, however many things were hit. The
    // value is the file number, or null to choose one.
    final sounds = <Sfx, int?>{};
    Vibration? vibration;
    void feel(Vibration next) {
      if (next.index > (vibration?.index ?? -1)) vibration = next;
    }

    for (final event in events) {
      switch (event) {
        case BallThrown():
          sounds[Sfx.throwBall] = null;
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
        case GemBroken(:final streak):
          sounds[Sfx.gem] = min(streak, _files[Sfx.gem] ?? 0);
          feel(Vibration.light);
        case StreakLevelChanged(:final level):
          if (level == 0) break;
          sounds[Sfx.streak] = level;
          feel(Vibration.medium);
        case Crashed():
          sounds[Sfx.crash] = null;
          feel(Vibration.strong);
        case PowerUpUsed(:final kind):
          // The files are in the order of the enum.
          sounds[Sfx.power] = kind.index + 1;
          feel(Vibration.medium);
        case BallExploded():
        case GemMissed():
        case PowerUpCollected():
        case PowerUpEnded():
        case RoomEntered():
        case RoomEnded():
        case WorldEntered():
        case RunEnded():
          break;
      }
    }

    // What matters most goes first.
    for (final sfx in Sfx.values.reversed) {
      if (sounds.containsKey(sfx)) _play(sfx, sounds[sfx]);
    }
    if (vibration case final felt?) _vibrate(felt);
    _ballsLow = state.phase == RunPhase.playing && state.ballCount <= _lowBalls;
    _updateHeartbeat();
  }

  /// Call when a run leaves the screen. Ends the heartbeat until balls are low
  /// again. If the run [ended] by the rules, its last sounds play out. If it
  /// broke down or was left, they end at once.
  ///
  /// This also ends a pause. Do not set [paused] to false before it, or the
  /// heartbeat of the old run beats once more.
  void leaveRun({required bool ended}) {
    final wasPaused = _paused;
    _ballsLow = false;
    _paused = false;
    _updateHeartbeat();
    // The pause has ended the sounds of the run. What may play now is the tap
    // that left it.
    if (ended || wasPaused) return;
    _endSounds();
  }

  /// Call when a run appears. A record that still sounds must not go on into
  /// it. The last crash may.
  void startRun() {
    if (_recordClip case final clip?) _player.end(clip);
    _recordClip = null;
  }

  /// Plays a sound of the screens. It can be heard while a run is paused, and
  /// has no vibration.
  void playMenu(MenuSound sound) {
    if (!_awake || !_soundOn) return;
    final clip = (file: Sfx.menu.file(sound.index + 1), pitch: 1.0);
    if (!_loaded.contains(clip)) return;
    if (sound == MenuSound.record) _recordClip = clip;
    _player.play(
      clip,
      // A record comes once, over the end of a run. A tap matters least.
      priority: (sound == MenuSound.record ? Sfx.power : Sfx.menu).index,
      // No step of a run has the number 0.
      from: (step: 0, at: _now()),
    );
  }

  void _play(Sfx sfx, [int? number]) {
    if (!_audible) return;
    final now = _now();
    if (_joined.contains(sfx)) {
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
    _player.play(
      clips[_random.nextInt(clips.length)],
      priority: sfx.index,
      from: _step,
    );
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
    if (!vibrationOn || !_active) return;
    final now = _now();
    // A new vibration ends the one before it, so a weaker one must not.
    final running = now < _vibrationEnd ? _vibration : null;
    if (running != null && running.index >= next.index) return;
    _vibration = next;
    _vibrationEnd = now + Duration(milliseconds: next.milliseconds);
    _vibrator.vibrate(next, from: _step);
  }

  /// The output stays awake, so that the next sound is not late.
  void _endSounds() {
    if (_mayPlay) {
      _player.restart();
    } else {
      _player.stop();
    }
    _updateHeartbeat();
  }

  void _update() {
    if (_mayPlay) {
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
      _heartbeatTimer = Timer.periodic(_heartbeat, (_) {
        _step = (step: _step.step, at: _now());
        _play(Sfx.low);
      });
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _lifecycle.dispose();
    _update();
  }
}

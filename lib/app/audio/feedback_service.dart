import 'dart:async';
import 'dart:collection';
import 'dart:developer';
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

  /// How long sounds may go on after [endRun]. The longest sound takes 1.45 s
  /// at its lowest pitch.
  static const ringOut = Duration(milliseconds: 1500);

  final SoundPlayer _player;
  final Vibrator _vibrator;
  final int _lowBalls;
  final Map<Sfx, int> _files;

  /// Not the game's own generator, so sounds never change a room.
  final Random _random;
  final Duration Function() _now;
  late final AppLifecycleListener _lifecycle;

  final Set<SoundClip> _loaded = {};

  /// The other pitches of each file that are still to be loaded.
  final Queue<List<SoundClip>> _copies = Queue();
  bool _loadingCopies = false;
  final Map<Sfx, Duration> _playedAt = {};
  final Map<Sfx, int> _lastNumber = {};
  Vibration? _vibration;
  Duration _vibrationEnd = Duration.zero;
  StepTime _step = (step: 0, at: Duration.zero);
  Timer? _heartbeatTimer;
  bool _ballsLow = false;
  Timer? _ringOut;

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

  /// Set while no run is played, or it is paused. Ends all sounds.
  bool get paused => _paused;
  set paused(bool value) {
    _ringOut?.cancel();
    _paused = value;
    _update();
  }

  /// Call when a run is over. The sounds that play now go on to their end, and
  /// then the service is [paused].
  void endRun() {
    if (_disposed) return;
    _ballsLow = false;
    _updateHeartbeat();
    _ringOut?.cancel();
    _ringOut = Timer(ringOut, () => paused = true);
  }

  bool get _active => _inFront && !_paused && !_disposed;
  bool get _audible => _active && _soundOn;

  /// Loads the first file of each sound. Wait for this before the first run.
  /// It never throws: a file that does not load is only silent.
  ///
  /// The other files follow in the background. The other pitches are work for
  /// the phone, so they load only while [paused], when no frame can be late.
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
    _copies.addAll([
      for (final MapEntry(key: sfx, value: count) in _files.entries)
        if (!sfx.tuned)
          for (var number = 1; number <= count; number++)
            if (_loaded.contains((file: sfx.file(number), pitch: 1.0)))
              [
                for (final pitch in _pitches)
                  if (pitch != 1) (file: sfx.file(number), pitch: pitch),
              ],
    ]);
    await _loadCopies();
  }

  /// One file at a time, so that little is left to do when a run starts.
  Future<void> _loadCopies() async {
    if (_loadingCopies) return;
    _loadingCopies = true;
    while (_copies.isNotEmpty && _paused && _inFront && !_disposed) {
      await _load(_copies.removeFirst());
    }
    _loadingCopies = false;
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
        case GemMissed():
        case PowerUpCollected():
        case PowerUpEnded():
        case RoomEntered():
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

  void _update() {
    // Not started before the sounds are there.
    if (_audible && _loaded.isNotEmpty) {
      _player.start();
    } else {
      _player.stop();
    }
    _updateHeartbeat();
    unawaited(_loadCopies());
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
    _ringOut?.cancel();
    _lifecycle.dispose();
    _update();
  }
}

import 'dart:async';
import 'dart:developer';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:smashwell/app/audio/music_player.dart';
import 'package:smashwell/app/audio/sound_player.dart' show StepTime;
import 'package:smashwell_core/smashwell_core.dart';

/// The worlds whose loop is in `assets/audio/`. T039b adds the others here.
const Set<int> shippedLoops = {1, 2};

/// Plays the loop of the running world, by `docs/audio.md`.
///
/// Music plays only while a run goes on: it starts with a frame of the run,
/// and never by itself. So it is silent on every other screen, while the run is
/// paused, and in the countdown.
class MusicService {
  MusicService({
    required this._player,
    this._loops = shippedLoops,
    this._isCalm = _neverCalm,
    Duration Function()? now,
  }) : _now = now ?? (() => Duration(microseconds: Timeline.now)) {
    _inFront = switch (WidgetsBinding.instance.lifecycleState) {
      null || AppLifecycleState.resumed => true,
      _ => false,
    };
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _inFront = state == AppLifecycleState.resumed;
        if (!_inFront) _stop();
      },
    );
  }

  /// How much quieter the music is than its files, which are louder than the
  /// effects. Judge it by ear on a phone.
  static const level = -12.0;

  /// On top of [level].
  static const calmLevel = -4.0;
  static const Duration calmFade = Duration(seconds: 1);
  static const crashLevel = -6.0;
  static const crashTime = Duration(milliseconds: 500);

  static const worldFade = Duration(seconds: 2);
  static const endFade = Duration(seconds: 2);

  /// Half a second. The player corrects the music once in a bar of 2.5 s.
  static const int _syncSteps = stepsPerSecond ~/ 2;

  static bool _neverCalm(GameState state) => false;

  final MusicPlayer _player;
  final Set<int> _loops;

  /// Whether the camera is in a calm room.
  final bool Function(GameState state) _isCalm;
  final Duration Function() _now;
  late final AppLifecycleListener _lifecycle;

  final Set<String> _loaded = {};
  final Set<String> _loading = {};

  /// Not tried again before the next run.
  final Set<String> _failed = {};

  /// What plays now, or null.
  String? _playing;
  bool _calm = false;
  int _syncedStep = 0;

  bool _on = true;
  bool _inFront = true;
  bool _paused = false;
  bool _ended = false;
  bool _disposed = false;

  bool get on => _on;
  set on(bool value) {
    if (value == _on) return;
    _on = value;
    if (value) {
      prepare();
    } else {
      _stop();
      _keepOnly(null);
    }
  }

  /// Set while the run stands still. The music goes on with the next frame of
  /// the run after it.
  bool get paused => _paused;
  set paused(bool value) {
    _paused = value;
    if (value) _stop();
  }

  /// The loop for [world], or null without any. 0 is Endless. A world without
  /// its own loop has that of the last world before it that has one.
  String? _fileOf(int world) {
    final best = _loops.contains(world)
        ? world
        : _loops.fold(
            0,
            (best, loop) => world == 0 || loop < world ? max(best, loop) : best,
          );
    if (!_loops.contains(best)) return null;
    return 'music_w${'$best'.padLeft(2, '0')}';
  }

  /// Loads the loop that every run starts with. Call it when nothing else has
  /// to be loaded, because it keeps the phone busy for a while. Without it the
  /// loop loads in the first run, and the music starts late.
  void prepare() {
    _failed.clear();
    if (_fileOf(1) case final file?) unawaited(_load(file));
  }

  Future<void> _load(String file) async {
    if (!_on || _disposed) return;
    if (_loaded.contains(file) || _failed.contains(file)) return;
    if (!_loading.add(file)) return;
    final ready = await _player.load(file);
    _loading.remove(file);
    if (!ready) {
      _failed.add(file);
    } else if (_on && !_disposed) {
      _loaded.add(file);
    } else {
      _player.unload(file);
    }
  }

  /// A loop takes 11.5 MB.
  void _keepOnly(String? file) {
    for (final other in _loaded.difference({file})) {
      _loaded.remove(other);
      _player.unload(other);
    }
  }

  /// Call after the steps of each frame in which the run goes on, with the
  /// [state] after them.
  void onFrame(GameState state) {
    if (!_on || !_inFront || _paused || _ended || _disposed) return;
    final file = _fileOf(state.world);
    if (file == null) return;
    final calm = _isCalm(state);
    if (!_loaded.contains(file)) {
      // Until it is ready, the loop of the world before goes on.
      unawaited(_load(file));
    } else if (_playing == null) {
      _syncedStep = state.step;
      _player.start(
        file,
        from: _place(state),
        level: _levelIn(calm: calm),
      );
      _calm = calm;
      _playing = file;
      _keepOnly(file);
    } else if (_playing != file) {
      _player.change(file, fade: worldFade);
      _playing = file;
      _keepOnly(file);
    }
    if (_playing == null) return;
    if (calm != _calm) {
      _calm = calm;
      _player.setLevel(_levelIn(calm: calm), fade: calmFade);
    }
    if (state.step - _syncedStep >= _syncSteps) {
      _syncedStep = state.step;
      _player.sync(_place(state));
    }
  }

  StepTime _place(GameState state) => (step: state.step, at: _now());

  static double _levelIn({required bool calm}) =>
      calm ? level + calmLevel : level;

  /// Call right after the step that made [events].
  void onEvents(List<GameEvent> events) {
    for (final event in events) {
      if (event is Crashed && _playing != null) {
        _player.dip(crashLevel, time: crashTime);
      }
      if (event is RunEnded) {
        _ended = true;
        _stop(fade: endFade);
      }
    }
  }

  /// Call when a run leaves the screen. If the run [ended] by the rules, its
  /// music goes on fading out. Otherwise it is silent at once.
  ///
  /// This also ends a pause.
  void leaveRun({required bool ended}) {
    if (!ended) _stop();
    _ended = false;
    _paused = false;
    // The run may have ended in another world.
    prepare();
  }

  void _stop({Duration fade = Duration.zero}) {
    // Also while it fades out and [_playing] is null.
    if (_playing == null && fade > Duration.zero) return;
    _playing = null;
    _player.stop(fade: fade);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _lifecycle.dispose();
    _stop();
    _keepOnly(null);
  }
}

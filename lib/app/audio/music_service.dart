import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:smashwell/app/audio/music_player.dart';
import 'package:smashwell/app/audio/sound_player.dart' show StepTime;
import 'package:smashwell_core/smashwell_core.dart';

/// The worlds whose loop is in `assets/audio/`. World 0 is Endless.
const Set<int> shippedLoops = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12};

/// Plays the loop of the running world, by `docs/audio.md`.
///
/// Music plays only while a run goes on: it starts with a frame of the run,
/// and never by itself. So it is silent on every other screen, while the run is
/// paused, and in the countdown.
class MusicService {
  MusicService({
    required this._player,
    required this._worlds,
    this._loops = shippedLoops,
    Duration Function()? frameTime,
  }) : _frameTime =
           frameTime ??
           (() => WidgetsBinding.instance.currentSystemFrameTimeStamp) {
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

  /// Half a second. The player compares once in a beat of 0.6 s.
  static const int _syncSteps = stepsPerSecond ~/ 2;

  /// If the run is this much behind its place, it lost a step in a slow frame.
  /// It is less than 1 because of rounding. Parts of a step may reach it too,
  /// but then the player is only told once more.
  static const _lostSteps = 0.9;

  final MusicPlayer _player;

  /// How many worlds there are before Endless.
  final int _worlds;
  final Set<int> _loops;

  /// When the frame of now is due, on the clock of Android's sound. The steps
  /// of the run follow it. The time of the call would be later by the work done
  /// before, which a busy phone changes from frame to frame.
  final Duration Function() _frameTime;
  late final AppLifecycleListener _lifecycle;

  /// The world whose kit gives the ground of a room of Endless, for the run on
  /// the screen. Set it for each run. Without it, all rooms have the loop of
  /// Endless.
  int Function(int room)? groundOfEndless;

  final Set<String> _loaded = {};

  /// Each load has its own object, because the same file may load again after
  /// the first time was given up.
  final Map<String, Object> _loading = {};

  /// Not tried again before the next run.
  final Set<String> _failed = {};

  /// What the run needs now. Other loops but [_next] are freed.
  String? _wanted;

  /// The loop of the next world, from room 5 on. Null before that, or if this
  /// world has the same. In Endless it is that of [_nextRoom].
  String? _next;

  /// The room of Endless that [_next] is for. 0 before Endless.
  int _nextRoom = 0;

  /// The last step of the run that this was told.
  int _step = 0;

  /// How many steps of the run the last load took. Less than it really took if
  /// the run stood still, so at worst one loop comes too late after that.
  int _loadSteps = 0;

  /// The step in which the loop before is silent and free.
  int _fadeEnd = 0;

  /// What plays now, or null.
  String? _playing;

  /// Whether music may still be fading out after a run.
  bool _fading = false;
  bool _calm = false;

  /// The place that the player was told last.
  StepTime _told = (step: 0, at: Duration.zero);

  bool _on = true;
  bool _inFront = true;
  bool _paused = false;
  bool _ended = false;
  bool _disposed = false;

  bool get on => _on;
  set on(bool value) {
    if (value == _on) return;
    _on = value;
    _next = null;
    if (value) {
      _wanted ??= _fileOf(1);
      _loadWanted();
    } else {
      _stop();
      _dropAllBut(null);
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
  /// loop loads in the first run, and the music starts a little later.
  void prepare() {
    _wanted = _fileOf(1);
    _loadWanted();
  }

  void _loadWanted() {
    _failed.clear();
    if (_wanted case final file?) unawaited(_load(file));
  }

  Future<void> _load(String file) async {
    if (!_on || _disposed) return;
    if (_loaded.contains(file) || _failed.contains(file)) return;
    if (_loading.containsKey(file)) return;
    final load = _loading[file] = Object();
    final began = _step;
    final ready = await _player.load(file);
    if (!identical(_loading[file], load)) return;
    _loading.remove(file);
    // It may be left from the run before.
    if (ready) _loadSteps = max(0, _step - began);
    if (!ready) {
      _failed.add(file);
      // It may have started already.
      if (_playing == file) _stop();
    } else if (file == _wanted || file == _next || file == _playing) {
      _loaded.add(file);
    } else {
      _player.unload(file);
    }
  }

  /// Also keeps [_next]. A loop takes 11.5 MB.
  void _keepOnly(String? file) {
    for (final other in _loaded.difference({file, _next})) {
      _loaded.remove(other);
      _player.unload(other);
    }
  }

  /// Also gives up loading the others, which stops the decoder.
  void _dropAllBut(String? file) {
    _keepOnly(file);
    for (final other in {..._loading.keys}.difference({file, _next})) {
      _loading.remove(other);
      _player.unload(other);
    }
  }

  /// Call after the steps of each frame in which the run goes on, with the
  /// [state] after them.
  void onFrame(GameState state) {
    final inEndless = state.world == 0;
    final file = inEndless ? _fileInEndless(state.room) : _fileOf(state.world);
    // Also while music is off. Else that would count as loading, and it would
    // come back with the loop of a room that is long over.
    _step = state.step;
    if (inEndless) _wanted = file;
    if (!_on || !_inFront || _paused || _ended || _disposed) return;
    if (file == null) return;
    _wanted = file;
    if (inEndless) {
      _loadInEndless(state, file);
    } else {
      _nextRoom = 0;
      // Until it is ready, the loop of the world before goes on.
      if (!_loaded.contains(file)) unawaited(_load(file));
      // Not beside the loop of this world, so there are never three.
      _next = _loading.containsKey(file) ? null : _nextFile(state, file);
      if (_next case final next? when !_loaded.contains(next)) {
        unawaited(_load(next));
      }
    }
    final calm = _isCalm(state);
    final place = (step: state.step, at: _frameTime());
    if (_playing == null) {
      final first = _firstFor(file) ?? (inEndless ? _loadingNow : null);
      if (first == null) return;
      _told = place;
      _player.start(
        first,
        from: place,
        level: _levelIn(calm: calm),
      );
      _fading = false;
      _calm = calm;
      _playing = first;
      if (first == file) _keepOnly(file);
    } else if (_playing != file && _loaded.contains(file)) {
      _player.change(file, fade: worldFade);
      _playing = file;
      _keepOnly(file);
      _fadeEnd = state.step + worldFade.inSeconds * stepsPerSecond;
    }
    if (calm != _calm) {
      _calm = calm;
      _player.setLevel(_levelIn(calm: calm), fade: calmFade);
    }
    if (place.step - _told.step >= _syncSteps || _lost(place) >= _lostSteps) {
      _told = place;
      _player.sync(place);
    }
  }

  /// The loop for a [room] of Endless: that of the world whose ground it has,
  /// or that of Endless if this has none. The first room always has the latter.
  String? _fileInEndless(int room) {
    final world = room == 1 ? 0 : groundOfEndless?.call(room) ?? 0;
    return _fileOf(_loops.contains(world) ? world : 0);
  }

  /// Loads the loops of Endless, one after the other. [file] is that of the
  /// room now.
  ///
  /// A room may be shorter than a load. So a load is for the room in which it
  /// will be ready, by the time that the last one took, and the rooms before
  /// that keep the loop that plays. Once begun it goes on to its end, or a slow
  /// decoder would never finish any. If its room is over by then, it is freed.
  void _loadInEndless(GameState state, String file) {
    // One that failed must not hold back the loops after it.
    if (_nextRoom <= state.room || _failed.contains(_next)) _next = null;
    if (_next != null || _loading.isNotEmpty) return;
    final isReady = _loaded.contains(file);
    // Not until the loop before has faded out, so there are never three.
    if (isReady && _playing != file || state.step < _fadeEnd) return;
    // One that got ready in the last step of its room was kept for that room.
    // It goes before another one loads. After a pause, what plays comes first.
    if (_playing case final playing?) {
      for (final stale in _loaded.difference({file, playing})) {
        _loaded.remove(stale);
        _player.unload(stale);
      }
    } else if (_loaded.length > 1) {
      return;
    }
    if (_loaded.isEmpty && !_failed.contains(file)) {
      unawaited(_load(file));
      return;
    }
    final needsNoLoad = isReady || _failed.contains(file);
    final room = max(needsNoLoad ? state.room + 1 : 0, _roomAfterLoad(state));
    final next = _fileInEndless(room);
    if (next == null || _loaded.contains(next) || _failed.contains(next)) {
      return;
    }
    if (room > state.room) {
      _next = next;
      _nextRoom = room;
    }
    unawaited(_load(next));
  }

  /// The room in which a load that begins now is ready. If less than half of
  /// that room is left then, it is the one after.
  int _roomAfterLoad(GameState state) {
    final length = state.roomEndDepth - state.roomStartDepth;
    final fallen = state.cameraDepth - state.roomStartDepth;
    final falls = _loadSteps / stepsPerSecond * state.fallSpeed;
    return state.room + ((fallen + falls) / length).round();
  }

  /// A loop that is still loading for a room that is over, or null. In Endless
  /// nothing else may be there after a pause.
  String? get _loadingNow =>
      _loading.keys.where((loop) => loop != _next).firstOrNull;

  /// What to start when the world has [file]. If that is not there yet, it is
  /// the loop of the world before, for example after a pause. Without that,
  /// [file] starts while it loads.
  String? _firstFor(String file) {
    if (_loaded.contains(file)) return file;
    return _loaded.where((loop) => loop != _next).lastOrNull ??
        (_loading.containsKey(file) ? file : null);
  }

  /// Whether the camera is in a calm room. Endless has none.
  static bool _isCalm(GameState state) =>
      state.world != 0 && state.room == RoomPurpose.calm.index + 1;

  /// The loop to get ready in the last two rooms of a world with [file]. It
  /// takes longer to load than the border takes to come into view.
  String? _nextFile(GameState state, String file) {
    final world = state.world;
    if (world == 0 || state.room <= RoomPurpose.push.index) return null;
    final next = _fileOf(world < _worlds ? world + 1 : 0);
    return next == file ? null : next;
  }

  /// How many steps the run is behind the place that the player goes on from.
  double _lost(StepTime place) =>
      (place.at - _told.at).inMicroseconds /
          Duration.microsecondsPerSecond *
          stepsPerSecond -
      (place.step - _told.step);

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
    _next = null;
    _step = 0;
    _fadeEnd = 0;
    // The run may have ended in another world.
    _dropAllBut(_fileOf(1));
    prepare();
  }

  void _stop({Duration fade = Duration.zero}) {
    final fades = fade > Duration.zero;
    // Music that fades out can still be ended at once.
    if (_playing == null && (fades || !_fading)) return;
    _playing = null;
    _fading = fades;
    _player.stop(fade: fade);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _lifecycle.dispose();
    _stop();
    _next = null;
    _dropAllBut(null);
  }
}

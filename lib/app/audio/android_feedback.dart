import 'dart:async';
import 'dart:developer';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:smashwell/app/audio/sound_player.dart';

/// Plays sounds and vibrates through FeedbackChannel.kt.
///
/// Calls are not waited for, and errors are only logged: a sound that fails
/// must never stop the game.
class AndroidFeedback implements SoundPlayer, Vibrator {
  static const _channel = MethodChannel('smashwell/feedback');

  /// The number the Android side knows each clip by.
  final Map<SoundClip, int> _ids = {};

  @override
  Future<Set<SoundClip>> load(List<SoundClip> clips) async {
    _ids.clear();
    try {
      final loaded = await _channel.invokeListMethod<int>('load', [
        for (final clip in clips) ['assets/audio/${clip.file}.ogg', clip.pitch],
      ]);
      for (final id in loaded!) {
        _ids[clips[id]] = id;
      }
    } on Object catch (error) {
      debugPrint('Sounds did not load: $error');
    }
    return _ids.keys.toSet();
  }

  @override
  void start() => _send('start');

  @override
  void stop() => _send('stop');

  @override
  void play(SoundClip clip, {required int priority}) {
    final id = _ids[clip];
    // The time lets the Android side log how long the call took.
    if (id != null) _send('play', [id, priority, Timeline.now]);
  }

  @override
  void vibrate(Vibration vibration) => _send('vibrate', [
    vibration.milliseconds,
    vibration.strength,
    Timeline.now,
  ]);

  void _send(String method, [List<int>? arguments]) => unawaited(
    _channel
        .invokeMethod<void>(method, arguments)
        .catchError((Object error) => debugPrint('$method failed: $error')),
  );
}

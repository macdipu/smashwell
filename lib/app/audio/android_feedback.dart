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

  /// The number the Android side knows each loaded clip by.
  final Map<SoundClip, int> _ids = {};
  int _nextId = 0;

  @override
  Future<Set<SoundClip>> load(List<SoundClip> clips) async {
    // This also drops the sounds of an app that was restarted in place.
    if (_nextId == 0) _send('open');
    final asked = {for (final clip in clips) _nextId++: clip};
    final loaded = <SoundClip>{};
    try {
      final ids = await _channel.invokeListMethod<int>('load', [
        for (final MapEntry(key: id, value: clip) in asked.entries)
          [id, 'assets/audio/${clip.file}.ogg', clip.pitch],
      ]);
      for (final id in ids!) {
        final clip = asked[id]!;
        _ids[clip] = id;
        loaded.add(clip);
      }
    } on Object catch (error) {
      debugPrint('Sounds did not load: $error');
    }
    return loaded;
  }

  @override
  void start() => _send('start');

  @override
  void stop() => _send('stop');

  @override
  void restart() => _send('restart');

  @override
  void end(SoundClip clip) {
    if (_ids[clip] case final id?) _send('end', [id]);
  }

  @override
  void play(SoundClip clip, {required int priority, required StepTime from}) {
    final id = _ids[clip];
    if (id != null) _send('play', [id, priority, ..._times(from)]);
  }

  @override
  void vibrate(Vibration vibration, {required StepTime from}) => _send(
    'vibrate',
    [vibration.milliseconds, vibration.strength, ..._times(from)],
  );

  /// Lets the Android side log how long each part of the way took.
  static List<int> _times(StepTime from) => [
    from.step,
    from.at.inMicroseconds,
    Timeline.now,
  ];

  void _send(String method, [List<int>? arguments]) => unawaited(
    _channel
        .invokeMethod<void>(method, arguments)
        .catchError((Object error) => debugPrint('$method failed: $error')),
  );
}

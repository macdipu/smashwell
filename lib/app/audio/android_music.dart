import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:smashwell/app/audio/music_player.dart';
import 'package:smashwell/app/audio/sound_player.dart' show StepTime;

/// Plays music through MusicChannel.kt.
///
/// Calls are not waited for, and errors are only logged: music that fails must
/// never stop the game.
class AndroidMusic implements MusicPlayer {
  static const _channel = MethodChannel('smashwell/music');

  bool _isOpen = false;

  static String _asset(String file) => 'assets/audio/$file.ogg';

  @override
  Future<bool> load(String file) async {
    // This also ends the music of an app that was restarted in place.
    if (!_isOpen) _send('open');
    _isOpen = true;
    try {
      return await _channel.invokeMethod<bool>('load', _asset(file)) ?? false;
    } on Object catch (error) {
      debugPrint('Music did not load: $error');
      return false;
    }
  }

  @override
  void unload(String file) => _send('unload', [_asset(file)]);

  @override
  void start(String file, {required StepTime from, required double level}) =>
      _send('start', [_asset(file), from.step, from.at.inMicroseconds, level]);

  @override
  void change(String file, {required Duration fade}) =>
      _send('change', [_asset(file), fade.inMilliseconds]);

  @override
  void sync(StepTime from) =>
      _send('sync', [from.step, from.at.inMicroseconds]);

  @override
  void setLevel(double level, {required Duration fade}) =>
      _send('level', [level, fade.inMilliseconds]);

  @override
  void dip(double change, {required Duration time}) =>
      _send('dip', [change, time.inMilliseconds]);

  @override
  void stop({Duration fade = Duration.zero}) =>
      _send('stop', [fade.inMilliseconds]);

  void _send(String method, [List<Object>? arguments]) => unawaited(
    _channel
        .invokeMethod<void>(method, arguments)
        .catchError((Object error) => debugPrint('$method failed: $error')),
  );
}

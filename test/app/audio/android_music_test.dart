import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/audio/android_music.dart';
import 'package:smashwell/app/audio/sound_player.dart' show StepTime;

const StepTime _from = (step: 9, at: Duration(milliseconds: 5));

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('smashwell/music');

  void answer(Future<Object?> Function(MethodCall)? handler) {
    messenger.setMockMethodCallHandler(channel, handler);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  void useAll(AndroidMusic music) => music
    ..start('music_w01', from: _from, level: -12)
    ..change('music_w02', fade: const Duration(seconds: 2))
    ..unload('music_w01')
    ..sync(_from)
    ..setLevel(-16, fade: const Duration(seconds: 1))
    ..dip(-6, time: const Duration(milliseconds: 500))
    ..stop(fade: const Duration(seconds: 2))
    ..stop();

  test('says what MusicChannel.kt expects', () async {
    final calls = <(String, Object?)>[];
    answer((call) async {
      calls.add((call.method, call.arguments));
      return call.method == 'load' ? true : null;
    });
    final music = AndroidMusic();
    expect(await music.load('music_w01'), isTrue);
    expect(await music.load('music_w02'), isTrue);
    useAll(music);
    await pumpEventQueue();
    const one = 'assets/audio/music_w01.ogg';
    const two = 'assets/audio/music_w02.ogg';
    final wanted = <(String, Object?)>[
      ('open', null), // Once, or the second load would drop the first.
      ('load', one),
      ('load', two),
      ('start', [one, 9, 5000, -12.0]),
      ('change', [two, 2000]),
      ('unload', [one]),
      ('sync', [9, 5000]),
      ('level', [-16.0, 1000]),
      ('dip', [-6.0, 500]),
      ('stop', [2000]),
      ('stop', [0]),
    ];
    expect(calls, hasLength(wanted.length));
    for (final (i, (method, arguments)) in wanted.indexed) {
      expect(calls[i].$1, method);
      expect(calls[i].$2, arguments);
    }
  });

  test('errors and a missing Android side never reach the game', () async {
    for (final handler in [
      null,
      (MethodCall call) async => throw PlatformException(code: 'broken'),
    ]) {
      answer(handler);
      final music = AndroidMusic();
      expect(await music.load('music_w01'), isFalse);
      useAll(music);
      await pumpEventQueue();
    }
  });
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/audio/android_feedback.dart';
import 'package:smashwell/app/audio/sound_player.dart';

const SoundClip _low = (file: 'sfx_break_01', pitch: 0.94);
const SoundClip _plain = (file: 'sfx_break_01', pitch: 1);
const SoundClip _high = (file: 'sfx_break_01', pitch: 1.06);
const StepTime _from = (step: 9, at: Duration(milliseconds: 5));

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('smashwell/feedback');

  void answer(Future<Object?> Function(MethodCall)? handler) {
    messenger.setMockMethodCallHandler(channel, handler);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  test('plays only what loaded, by its number', () async {
    final calls = <MethodCall>[];
    answer((call) async {
      calls.add(call);
      return call.method == 'load'
          ? [
              for (final clip in (call.arguments as List).cast<List<Object?>>())
                if (clip.last != 0.94) clip.first,
            ]
          : null;
    });
    final feedback = AndroidFeedback();
    expect(await feedback.load([_low, _plain]), {_plain});
    expect(await feedback.load([_high]), {_high});
    feedback
      ..play(_low, priority: 3, from: _from)
      ..play(_plain, priority: 3, from: _from)
      ..play(_high, priority: 2, from: _from)
      ..vibrate(Vibration.strong, from: _from)
      ..restart()
      ..end(_low)
      ..end(_high);
    await pumpEventQueue();

    expect(calls.map((call) => call.method), [
      'open', // Once, so that the second load adds to the first.
      'load',
      'load',
      'play',
      'play',
      'vibrate',
      'restart',
      'end',
    ]);
    expect(calls.last.arguments, [2]);
    expect(calls[1].arguments, [
      [0, 'assets/audio/sfx_break_01.ogg', 0.94],
      [1, 'assets/audio/sfx_break_01.ogg', 1.0],
    ]);
    expect(calls[2].arguments, [
      [2, 'assets/audio/sfx_break_01.ogg', 1.06],
    ]);
    expect((calls[3].arguments as List).take(4), [1, 3, 9, 5000]);
    expect((calls[4].arguments as List).take(4), [2, 2, 9, 5000]);
    expect((calls[5].arguments as List).take(4), [70, 255, 9, 5000]);
  });

  test('errors and a missing Android side never reach the game', () async {
    for (final handler in [
      null,
      (MethodCall call) async => throw PlatformException(code: 'broken'),
    ]) {
      answer(handler);
      final feedback = AndroidFeedback();
      expect(await feedback.load([_plain]), isEmpty);
      feedback
        ..start()
        ..vibrate(Vibration.light, from: _from)
        ..stop();
      await pumpEventQueue();
    }
  });
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/audio/android_feedback.dart';
import 'package:smashwell/app/audio/sound_player.dart';

const SoundClip _low = (file: 'sfx_break_01', pitch: 0.94);
const SoundClip _plain = (file: 'sfx_break_01', pitch: 1);

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('smashwell/feedback');

  void answer(Future<Object?> Function(MethodCall)? handler) {
    messenger.setMockMethodCallHandler(channel, handler);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  test('plays only what loaded, by its number in the list', () async {
    final calls = <MethodCall>[];
    answer((call) async {
      calls.add(call);
      return call.method == 'load' ? [1] : null;
    });
    final feedback = AndroidFeedback();
    expect(await feedback.load([_low, _plain]), {_plain});
    feedback
      ..play(_low, priority: 3)
      ..play(_plain, priority: 3)
      ..vibrate(Vibration.strong);
    await pumpEventQueue();

    expect(calls.map((call) => call.method), ['load', 'play', 'vibrate']);
    expect(calls.first.arguments, [
      ['assets/audio/sfx_break_01.ogg', 0.94],
      ['assets/audio/sfx_break_01.ogg', 1.0],
    ]);
    expect((calls[1].arguments as List).take(2), [1, 3]);
    expect((calls[2].arguments as List).take(2), [70, 255]);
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
        ..vibrate(Vibration.light)
        ..stop();
      await pumpEventQueue();
    }
  });
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/analytics/phone_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('smashwell/engine_test');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('asks Android for the model only', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return '2201117TG';
    });
    expect(await readPhoneModel(), '2201117TG');
    expect(calls.single.method, 'model');
  });

  test('is unknown if Android does not answer', () async {
    expect(await readPhoneModel(), 'unknown');
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'no'),
    );
    expect(await readPhoneModel(), 'unknown');
  });
}

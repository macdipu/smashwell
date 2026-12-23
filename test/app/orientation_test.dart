import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/orientation.dart';

void main() {
  testWidgets('lockPortrait allows only upright portrait', (tester) async {
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        calls.add(call);
        return null;
      });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await lockPortrait();

    expect(calls.single.method, 'SystemChrome.setPreferredOrientations');
    expect(calls.single.arguments, ['DeviceOrientation.portraitUp']);
  });
}

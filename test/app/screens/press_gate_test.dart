import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/press_gate.dart';

void main() {
  late bool lastEnabled;

  Future<void> show(WidgetTester tester, {required bool ready}) =>
      tester.pumpWidget(
        PressGate(
          ready: ready,
          builder: ({required enabled}) {
            lastEnabled = enabled;
            return const ColoredBox(color: Color(0xFF000000));
          },
        ),
      );

  Future<TestGesture> press(WidgetTester tester, int finger) =>
      tester.startGesture(const Offset(50, 50), pointer: finger);

  Future<void> expectEnabled(WidgetTester tester, Matcher matcher) async {
    await tester.pump();
    expect(lastEnabled, matcher);
  }

  testWidgets('a press let in works until its finger lifts', (tester) async {
    await show(tester, ready: true);
    final finger = await press(tester, 1);
    await show(tester, ready: false);
    await expectEnabled(tester, isTrue);
    await finger.up();
    await expectEnabled(tester, isFalse);
  });

  testWidgets('a press let in ends when it is cancelled', (tester) async {
    await show(tester, ready: true);
    final finger = await press(tester, 1);
    await show(tester, ready: false);
    await expectEnabled(tester, isTrue);
    await finger.cancel();
    await expectEnabled(tester, isFalse);
  });

  testWidgets('another finger does not end the press', (tester) async {
    await show(tester, ready: true);
    final finger = await press(tester, 1);
    await show(tester, ready: false);
    await (await press(tester, 2)).up();
    await expectEnabled(tester, isTrue);
    await (await press(tester, 3)).cancel();
    await expectEnabled(tester, isTrue);
    await finger.up();
    await expectEnabled(tester, isFalse);
  });

  testWidgets('a press that began too early is not let in', (tester) async {
    await show(tester, ready: false);
    final finger = await press(tester, 1);
    await expectEnabled(tester, isFalse);
    await show(tester, ready: true);
    await show(tester, ready: false);
    await expectEnabled(tester, isFalse);
    await finger.up();
  });
}

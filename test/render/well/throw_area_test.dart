import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/well/throw_area.dart';

void main() {
  // 800 x 600, with the areas of Android's own gestures on all sides.
  const edges = EdgeInsets.fromLTRB(30, 40, 30, 32);
  const middle = Offset(400, 300);
  const onEdges = {
    'left': Offset(4, 300),
    'right': Offset(796, 300),
    'top': Offset(400, 10),
    'bottom': Offset(400, 590),
  };

  late List<Offset> throws;

  Future<void> show(WidgetTester tester, {EdgeInsets insets = edges}) async {
    throws = [];
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: const Size(800, 600),
          systemGestureInsets: insets,
        ),
        child: ThrowArea(onThrow: throws.add, child: const SizedBox.expand()),
      ),
    );
  }

  testWidgets('throws when the finger comes down, and only then', (
    tester,
  ) async {
    await show(tester);
    final finger = await tester.startGesture(middle);
    expect(throws, [middle]);
    await finger.moveBy(const Offset(80, 0));
    await finger.up();
    expect(throws, hasLength(1));
  });

  testWidgets('a touch that the system then takes has thrown in the middle', (
    tester,
  ) async {
    await show(tester);
    final finger = await tester.startGesture(middle);
    await finger.cancel();
    expect(throws, [middle]);
  });

  for (final MapEntry(key: side, value: place) in onEdges.entries) {
    group('on the $side edge', () {
      testWidgets('a tap throws at the place touched, once it lifts', (
        tester,
      ) async {
        await show(tester);
        final finger = await tester.startGesture(place);
        expect(throws, isEmpty);
        // A real finger is never quite still.
        await finger.moveBy(const Offset(3, 2));
        await finger.up(timeStamp: const Duration(milliseconds: 90));
        expect(throws, [place]);
      });

      testWidgets('a system gesture does not throw', (tester) async {
        await show(tester);
        final taken = await tester.startGesture(place);
        await taken.cancel();
        final swipe = await tester.startGesture(place);
        await swipe.moveTo(middle);
        await swipe.moveTo(place);
        await swipe.up();
        expect(throws, isEmpty);
      });

      testWidgets('a hand that holds the phone does not throw', (tester) async {
        await show(tester);
        final hand = await tester.startGesture(place, pointer: 1);
        // Another finger can still throw.
        await tester.tapAt(middle, pointer: 2);
        await hand.up(timeStamp: const Duration(seconds: 3));
        expect(throws, [middle]);
      });
    });
  }

  testWidgets('without system gestures the edges throw at once', (
    tester,
  ) async {
    await show(tester, insets: EdgeInsets.zero);
    for (final place in onEdges.values) {
      await tester.startGesture(place, pointer: place.hashCode);
    }
    expect(throws, onEdges.values);
  });
}

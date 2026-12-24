import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/screens/page_guard.dart';

void main() {
  testWidgets('a finger that lifts after the page has gone does no harm', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: PageGuard(child: SizedBox.expand()),
      ),
    );
    final finger = await tester.startGesture(const Offset(50, 50));
    await tester.pumpWidget(const SizedBox.expand());
    await finger.up();
    await tester.pump(PageGuard.time * 2);
    expect(tester.takeException(), isNull);
  });
}

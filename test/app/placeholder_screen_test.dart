import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/app.dart';
import 'package:smashwell/l10n/app_localizations_en.dart';

void main() {
  final l10n = AppLocalizationsEn();

  for (final scale in [1.0, 1.3]) {
    testWidgets('fits a small phone at font scale $scale', (tester) async {
      const cutOut = 40.0;
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(320, 568)
        ..padding = const FakeViewPadding(top: cutOut);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      await tester.pumpWidget(const App());
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      const safeArea = Rect.fromLTRB(0, cutOut, 320, 568);
      for (final label in [l10n.appTitle, l10n.placeholderMessage]) {
        final finder = find.text(label);
        expect(finder, findsOneWidget);
        expect(
          MediaQuery.textScalerOf(tester.element(finder)).scale(10),
          10 * scale,
        );
        final rect = tester.getRect(finder);
        expect(safeArea.expandToInclude(rect), safeArea);
      }
    });
  }
}

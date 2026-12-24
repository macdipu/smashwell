// The counters of a run, drawn by Impeller above a plain background. Nothing
// but the ball, the numbers and their contours may change it.
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show OffsetLayer;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/run_counters.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/l10n/app_localizations.dart';

import '../../app/screens/harness.dart' show findLabel, l10n;
import '../well/fake_sim.dart';
import 'harness.dart';

void main() {
  if (!setUpGpuTests('counters')) return;

  /// How far a contour or the ring reaches, with its soft last pixel.
  const contour = 6.0;

  for (final ratio in [2.0, 2.625, 3.0]) {
    for (final behind in const [Color(0xFFFFFFFF), Color(0xFF7FA6C0)]) {
      for (final count in [28, 4]) {
        testWidgets('$count balls at ratio $ratio on $behind', (tester) async {
          tester.view
            ..devicePixelRatio = ratio
            ..physicalSize = const Size(360, 240) * ratio
            ..padding = FakeViewPadding(top: 40 * ratio);
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            MaterialApp(
              debugShowCheckedModeBanner: false,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              ),
              home: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: behind),
                  RunCounters(
                    state: FakeState()
                      ..ballCount = count
                      ..cameraDepth = 127,
                    lowBalls: 5,
                  ),
                ],
              ),
            ),
          );
          final drawn = [
            for (final part in [
              find.byType(DrawnBall),
              findLabel(l10n.ballCount(count)),
              findLabel(l10n.depthMetres(127)),
            ])
              tester.getRect(part).inflate(contour),
          ];
          final width = tester.view.physicalSize.width.toInt();
          final height = tester.view.physicalSize.height.toInt();
          final data = (await tester.runAsync(() async {
            final layer =
                tester.binding.renderViews.first.debugLayer! as OffsetLayer;
            final image = await layer.toImage(
              Offset.zero & tester.view.physicalSize,
            );
            final data = await image.toByteData();
            image.dispose();
            return data!;
          }))!;
          final expected = [behind.r, behind.g, behind.b];
          final changed = <ui.Offset>[];
          var inside = 0;
          for (var y = 0; y < height; y++) {
            for (var x = 0; x < width; x++) {
              final differs = [
                for (var i = 0; i < 3; i++)
                  (data.getUint8((y * width + x) * 4 + i) - expected[i] * 255)
                      .abs(),
              ].any((difference) => difference > 2);
              if (!differs) continue;
              final place = Offset(x + 0.5, y + 0.5) / ratio;
              if (drawn.any((rect) => rect.contains(place))) {
                inside++;
              } else {
                changed.add(place);
              }
            }
          }
          expect(inside, greaterThan(1000));
          expect(changed.take(5), isEmpty);
        });
      }
    }
  }
}

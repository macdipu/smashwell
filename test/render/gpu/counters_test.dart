// The counters of a run, drawn by Impeller above a plain background. Nothing
// but their dark fill, with all that lies on it, may change it.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show OffsetLayer;
import 'package:flutter/services.dart' show ByteData, FontLoader;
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

  // The blocks of the test font have only upright edges, which text
  // drawing puts on whole pixels. This is the font of the phone.
  setUpAll(() async {
    final file = File(
      '${Platform.environment['FLUTTER_ROOT']}'
      '/bin/cache/artifacts/material_fonts/roboto-bold.ttf',
    );
    final loader = FontLoader('Roboto')
      ..addFont(Future.syncValue(ByteData.sublistView(file.readAsBytesSync())));
    await loader.load();
  });

  /// The soft last pixel of the line around the fill.
  const soft = 1.0;

  for (final ratio in [2.0, 2.625, 3.0]) {
    testWidgets('a prepared number is as sharp as a painted one at ratio '
        '$ratio', (tester) async {
      tester.view
        ..devicePixelRatio = ratio
        ..physicalSize = const Size(200, 100) * ratio;
      addTearDown(tester.view.reset);

      /// The sum of the squared differences between neighbours in a row, which
      /// blur makes smaller.
      Future<double> sharpness(double scale, {required bool prepared}) async {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(devicePixelRatio: ratio),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: ColoredBox(
                color: const Color(0xFF7FA6C0),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Transform.translate(
                    // Between the pixels, where blur is worst.
                    offset:
                        const Offset(20, 20) + const Offset(0.5, 0.5) / ratio,
                    child: Transform.scale(
                      scale: scale,
                      child: prepared
                          ? const PreparedText(
                              '28',
                              size: 44,
                              color: Color(0xFFFFFFFF),
                            )
                          : Builder(
                              builder: (context) => Text(
                                '28',
                                style: boldText(
                                  context,
                                  44,
                                  color: const Color(0xFFFFFFFF),
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final size = tester.view.physicalSize;
        final data = (await tester.runAsync(() async {
          final layer =
              tester.binding.renderViews.first.debugLayer! as OffsetLayer;
          final image = await layer.toImage(Offset.zero & size);
          final data = await image.toByteData();
          image.dispose();
          return data!;
        }))!;
        final width = size.width.toInt();
        var sum = 0.0;
        for (var y = 0; y < size.height.toInt(); y++) {
          for (var x = 1; x < width; x++) {
            final at = (y * width + x) * 4;
            final step = data.getUint8(at) - data.getUint8(at - 4);
            sum += step * step;
          }
        }
        return sum;
      }

      // At rest, and at the most that the pulse makes it grow.
      for (final scale in [1.0, 1.12]) {
        final painted = await sharpness(scale, prepared: false);
        final prepared = await sharpness(scale, prepared: true);
        expect(prepared / painted, greaterThan(0.9), reason: 'x$scale');
      }
    });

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
                    seed: 0,
                    state: FakeState()
                      ..ballCount = count
                      ..cameraDepth = 127,
                    lowBalls: 5,
                  ),
                ],
              ),
            ),
          );
          final fill = tester
              .getRect(
                find.byWidgetPredicate(
                  (widget) =>
                      widget is CustomPaint && widget.painter is LinePainter,
                ),
              )
              .inflate(soft);
          for (final part in [
            find.byType(DrawnBall),
            findLabel(l10n.ballCount(count)),
            findLabel(l10n.depthMetres(127)),
          ]) {
            final rect = tester.getRect(part);
            expect(fill.expandToInclude(rect), fill);
          }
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
              if (fill.contains(place)) {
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

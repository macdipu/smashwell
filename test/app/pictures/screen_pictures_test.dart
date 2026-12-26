// Pictures of the screens in the look of all 24 worlds, to judge by eye:
//
//     flutter test --dart-define=PICTURES=true test/app/pictures
//
// They go to build/screens, one file for each screen and world and a sheet for
// each screen. They are widgets drawn on a PC, not photos of a phone. Behind
// a run is the drawing of Home, not the game.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/screen_look.dart';

import '../fonts.dart';
import '../screens/world_screens.dart';

const _on = bool.fromEnvironment('PICTURES');

void main() {
  const size = Size(360, 780);
  const columns = 8;

  // Fern Ice and Lagoon Lanterns, a short and the longest name of a world.
  for (final endless in [endlessWithShortName, endlessWithLongestName]) {
    for (final screen in [WorldScreen.gameOver, WorldScreen.newBest]) {
      for (final (size, scale) in const [
        (Size(360, 780), 1.0),
        (Size(360, 780), 2.0),
        (Size(320, 480), 1.0),
        (Size(320, 480), 2.0),
      ]) {
        final name =
            '${screen.name}_endless_${endless.seed}_${endless.room}_'
            '${size.width.round()}_${(scale * 100).round()}';
        testWidgets('picture of $name', (tester) async {
          await tester.runAsync(loadRoboto);
          tester.view
            ..devicePixelRatio = 2
            ..physicalSize = size * 2
            ..padding = const FakeViewPadding(top: 56, bottom: 48);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearAllTestValues);
          await showWorldScreen(
            tester,
            screen,
            ScreenLook.of(0, endless: endless),
            endless: endless,
          );
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(worldScreenKey),
          );
          await tester.runAsync(() async {
            Directory('build/screens').createSync(recursive: true);
            final image = await boundary.toImage(pixelRatio: 2);
            await _save(image, 'build/screens/$name.png');
            image.dispose();
          });
        }, skip: !_on);
      }
    }
  }

  for (final screen in WorldScreen.values) {
    for (final scale in [1.0, 1.3]) {
      final name = '${screen.name}${scale == 1 ? '' : '_130'}';
      testWidgets('pictures of $name', (tester) async {
        await tester.runAsync(loadRoboto);
        tester.view
          ..devicePixelRatio = 2
          ..physicalSize = size * 2
          ..padding = const FakeViewPadding(top: 56, bottom: 48);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final folder = Directory('build/screens')..createSync(recursive: true);
        final shown = <ui.Image>[];
        for (var world = 1; world <= ScreenLook.worldCount; world++) {
          final look = ScreenLook.of(world);
          await showWorldScreen(tester, screen, look);
          if (look.homePicture case final picture?) {
            final context = tester.element(find.byKey(worldScreenKey));
            await tester.runAsync(() => precacheImage(picture, context));
            await tester.pump();
            await tester.pump();
          }
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(worldScreenKey),
          );
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 2);
            await _save(image, '${folder.path}/${name}_w$world.png');
            shown.add(image);
          });
          await tester.pumpWidget(const SizedBox());
        }
        await tester.runAsync(() async {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          const wide = 300.0;
          final high = wide * size.height / size.width;
          for (final (i, image) in shown.indexed) {
            canvas.drawImageRect(
              image,
              Offset.zero & (size * 2),
              Offset(i % columns * (wide + 8), i ~/ columns * (high + 8)) &
                  Size(wide, high),
              Paint()..filterQuality = FilterQuality.medium,
            );
          }
          final picture = recorder.endRecording();
          final sheet = await picture.toImage(
            (columns * (wide + 8)).round(),
            ((shown.length / columns).ceil() * (high + 8)).round(),
          );
          await _save(sheet, '${folder.path}/sheet_$name.png');
          sheet.dispose();
          for (final image in shown) {
            image.dispose();
          }
        });
        expect(shown, hasLength(math.max(24, ScreenLook.worldCount)));
      }, skip: !_on);
    }
  }
}

Future<void> _save(ui.Image image, String path) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(data!.buffer.asUint8List());
}

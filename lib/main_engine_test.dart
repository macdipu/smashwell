import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/orientation.dart';
import 'package:smashwell/render/engine_test/engine_test_run.dart';
import 'package:smashwell/render/engine_test/engine_test_screen.dart';
import 'package:smashwell/render/engine_test/test_device.dart';
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';

/// The gate 1 test app. The normal app has none of its Dart code, but does
/// have its Android helper (EngineTestChannel.kt) and its two test models.
/// Build it with
///
///     flutter build apk --release -t lib/main_engine_test.dart \
///       --dart-define=COMMIT=$(git rev-parse --short HEAD)
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await lockPortrait();
  runApp(
    MaterialApp(
      title: 'Smashwell engine test',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark),
      home: EngineTestScreen(
        renderer: Flame3dSceneRenderer(),
        device: AndroidTestDevice(),
        newRun: EngineTestRun.new,
        commit: const String.fromEnvironment('COMMIT'),
      ),
    ),
  );
}

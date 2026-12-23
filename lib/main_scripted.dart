import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/orientation.dart';
import 'package:smashwell/render/well/scripted_screen.dart';
import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Plays the scripted run, to look at the drawing without the real rules.
/// The normal app has none of its Dart code. Build it with
///
///     flutter build apk --release -t lib/main_scripted.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await lockPortrait();
  final balance = Balance.parse(
    await rootBundle.loadString('assets/config/balance.json'),
  );
  runApp(
    MaterialApp(
      title: 'Smashwell scripted run',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark),
      home: ScriptedScreen(newSim: () => ScriptedGameSim(balance)),
    ),
  );
}

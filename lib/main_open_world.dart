import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/orientation.dart';
import 'package:smashwell/render/open_world/in_world.dart';
import 'package:smashwell/render/open_world/mesh_maker.dart';
import 'package:smashwell/render/open_world/open_world.dart';
import 'package:smashwell/render/open_world/place.dart';
import 'package:smashwell/render/well/scripted_screen.dart';
import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Plays the scripted run in the prototype of the open worlds, with the
/// performance display. WORLD is a number of [Place.names], from 1. The normal
/// app has none of its places. Build it with
///
///     flutter build apk --release -t lib/main_open_world.dart \
///       --dart-define=WORLD=5
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await lockPortrait();
  final balance = Balance.parse(
    await rootBundle.loadString('assets/config/balance.json'),
  );
  runApp(
    MaterialApp(
      title: 'Smashwell open world',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark),
      home: ScriptedScreen(
        newSim: () => InWorldSim(
          const int.fromEnvironment('WORLD', defaultValue: 5),
          ScriptedGameSim(balance),
        ),
        surroundings: (renderer) =>
            OpenWorld(renderer as MeshRenderer, Place.all),
      ),
    ),
  );
}

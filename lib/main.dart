import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_android/path_provider_android.dart';
import 'package:smashwell/app/app.dart';
import 'package:smashwell/app/orientation.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/sim_stand_in.dart';
import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await lockPortrait();
  final balance = Balance.parse(
    await rootBundle.loadString('assets/config/balance.json'),
  );
  final folder = await PathProviderAndroid().getApplicationSupportPath();
  runApp(
    App(
      save: SaveStore.open(Directory(folder!)),
      // T014b puts the real simulation and the 3D view here.
      newSim: () => ScriptedGameSim(balance),
      buildPlayingView: SimStandIn.new,
    ),
  );
}

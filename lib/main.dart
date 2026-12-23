import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_android/path_provider_android.dart';
import 'package:smashwell/app/app.dart';
import 'package:smashwell/app/audio/android_feedback.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/audio/run_feedback.dart';
import 'package:smashwell/app/orientation.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/playing_view.dart';
import 'package:smashwell/app/screens/room_runs.dart';
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_view.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Plays one seed from the log again and again, for looking into a bad run:
///
///     flutter build apk --release --dart-define=SEED=123
const _fixedSeed = int.fromEnvironment('SEED', defaultValue: -1);

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  await lockPortrait();
  final balance = Balance.parse(
    await rootBundle.loadString('assets/config/balance.json'),
  );
  final phone = AndroidFeedback();
  final feedback = RunFeedback(
    FeedbackService(player: phone, vibrator: phone, lowBalls: balance.lowBalls),
  );
  // While the rest is read, so that it costs little time.
  final sounds = feedback.load();
  final runs = await RoomRuns.load(
    rootBundle,
    balance,
    await WellModels.loadFlatShards(rootBundle),
  );
  final folder = await PathProviderAndroid().getApplicationSupportPath();
  // So that the first run is not silent. This never takes long.
  await sounds;
  runApp(
    App(
      save: SaveStore.open(Directory(folder!)),
      feedback: feedback,
      newSim: () {
        final seed = _fixedSeed >= 0 ? _fixedSeed : _newSeed();
        debugPrint('SMASHWELL RUN seed $seed: starts');
        return runs.start(seed);
      },
      buildPlayingView: (sim, onEvents, onFailed) => PlayingView(
        sim: sim,
        name: 'seed ${runs.seedOf(sim)}',
        lowBalls: balance.lowBalls,
        onEvents: onEvents,
        onFailed: onFailed,
      ),
    ),
  );
  // Behind the start screen, so that the first run does not have to wait.
  await binding.waitUntilFirstFrameRasterized;
  try {
    await WellView.prepare(Flame3dSceneRenderer());
  } on Object catch (error) {
    // The first run tries again, and reports it if that fails too.
    debugPrint('SMASHWELL could not prepare the well: $error');
  }
}

/// Only where a run begins comes from the clock. The rules never see it.
int _newSeed() => DateTime.now().microsecondsSinceEpoch & 0xffffffff;

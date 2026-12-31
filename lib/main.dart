import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_android/path_provider_android.dart';
import 'package:smashwell/app/analytics/analytics_file.dart';
import 'package:smashwell/app/analytics/phone_model.dart';
import 'package:smashwell/app/analytics/run_analytics.dart';
import 'package:smashwell/app/app.dart';
import 'package:smashwell/app/audio/android_feedback.dart';
import 'package:smashwell/app/audio/android_music.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/audio/music_service.dart';
import 'package:smashwell/app/orientation.dart';
import 'package:smashwell/app/runs/game_runs.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/playing_view.dart';
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';
import 'package:smashwell/render/open_world/endless_world.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_view.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Plays one seed from the log again and again, for looking into a bad run:
///
///     flutter build apk --release --dart-define=SEED=123
const _fixedSeed = int.fromEnvironment('SEED', defaultValue: -1);

/// Starts every run in this world, to try it without playing for minutes. 0 is
/// Endless. Such a run does not count for the best depth, and a release build
/// takes no notice of it:
///
///     flutter build apk --profile --dart-define=WORLD=2
const _firstWorld = kReleaseMode
    ? 1
    : int.fromEnvironment('WORLD', defaultValue: 1);

/// Says in the log which build is on the phone:
///
///     flutter build apk --release
///         --dart-define=COMMIT=$(git rev-parse --short HEAD)
const _commit = String.fromEnvironment('COMMIT', defaultValue: 'unknown');

/// The start screen waits no longer than this for sounds. A run without them
/// is better than no run.
const _soundLimit = Duration(seconds: 1);

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  debugPrint('SMASHWELL BUILD $_commit');
  await lockPortrait();
  final balance = Balance.parse(
    await rootBundle.loadString('assets/config/balance.json'),
  );
  // None of these is disposed: they last as long as the app, and Android frees
  // the sounds with the engine.
  final android = AndroidFeedback();
  final feedback = FeedbackService(
    player: android,
    vibrator: android,
    lowBalls: balance.lowBalls,
  );
  final music = MusicService(
    player: AndroidMusic(),
    worlds: balance.worldCount,
  );
  // Beside the other files, so that it hardly makes the start longer.
  final sounds = feedback.preload().timeout(_soundLimit, onTimeout: () {});
  final runs = GameRuns(
    balance,
    glass: await WellModels.loadShards(rootBundle),
    newSeed: () => _fixedSeed >= 0 ? _fixedSeed : _newSeed(),
    firstWorld: _firstWorld >= 0 && _firstWorld <= balance.worldCount
        ? _firstWorld
        : 1,
  );
  final folder = Directory(
    (await PathProviderAndroid().getApplicationSupportPath())!,
  );
  final save = SaveStore.open(folder);
  // The only one, because two would write over each other.
  final analytics = RunAnalytics(
    sink: AnalyticsFile(folder),
    countRun: save.addRun,
  );
  unawaited(readPhoneModel().then((model) => analytics.phoneModel = model));
  await sounds;
  runApp(
    gameApp(
      balance: balance,
      runs: runs,
      save: save,
      feedback: feedback,
      music: music,
      analytics: analytics,
      prepareWell: () async {
        // So that the first run does not have to wait.
        await binding.waitUntilFirstFrameRasterized;
        try {
          await WellView.prepare(Flame3dSceneRenderer());
        } on Object catch (error) {
          // The first run tries again, and reports it if that fails too.
          debugPrint('SMASHWELL could not prepare the well: $error');
        }
      },
    ),
  );
  // Home does not wait for the rooms.
  unawaited(
    binding.waitUntilFirstFrameRasterized.then((_) => runs.load(rootBundle)),
  );
}

/// The app with all its parts connected. Apart from [main], so that a test can
/// see that each run is shown with its own seed.
@visibleForTesting
App gameApp({
  required Balance balance,
  required GameRuns runs,
  required SaveStore save,
  required FeedbackService feedback,
  required MusicService music,
  required RunAnalytics analytics,
  required Future<void> Function() prepareWell,
}) => App(
  save: save,
  feedback: feedback,
  music: music,
  newSim: runs.start,
  seedOf: runs.seedOf,
  buildPlayingView: (sim, onEvents, onFailed) {
    final seed = runs.seedOf(sim) ?? 0;
    // The same as the look of the rooms, which has this seed too.
    music.groundOfEndless = (room) => EndlessWorld.kitOf(seed, room);
    return PlayingView(
      sim: sim,
      seed: seed,
      name: 'seed ${runs.seedOf(sim)}',
      lowBalls: balance.lowBalls,
      streakLevels: balance.streakLevels,
      feedback: feedback,
      music: music,
      analytics: analytics,
      onEvents: onEvents,
      onFailed: onFailed,
    );
  },
  prepareWell: prepareWell,
);

/// Only where a run begins comes from the clock. The rules never see it.
int _newSeed() => DateTime.now().microsecondsSinceEpoch & 0xffffffff;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/analytics/analytics_sink.dart';
import 'package:smashwell/app/analytics/run_analytics.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/audio/music_service.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/playing_view.dart';
import 'package:smashwell/main.dart';

import 'audio/fakes.dart' hide FakeState;
import 'runs/game_levels.dart';

void main() {
  testWidgets('the app shows each run with its own seed', (tester) async {
    final folder = Directory.systemTemp.createTempSync('smashwell_main');
    addTearDown(() => folder.deleteSync(recursive: true));
    final balance = gameBalance();
    final app = gameApp(
      balance: balance,
      runs: gameRuns(balance, firstSeed: 41),
      save: SaveStore.open(folder),
      feedback: FeedbackService(
        player: FakePlayer(),
        vibrator: FakeVibrator(),
        lowBalls: balance.lowBalls,
      ),
      music: MusicService(player: FakeMusic(), worlds: balance.worldCount),
      analytics: RunAnalytics(sink: const AnalyticsOff(), countRun: () => 1),
      prepareWell: () async {},
    );
    for (final seed in [41, 42]) {
      final sim = await app.newSim();
      expect(app.seedOf(sim), seed);
      final view = app.buildPlayingView(sim, (_) {}, () {}) as PlayingView;
      expect(view.sim, same(sim));
      expect(view.seed, seed);
      expect(view.name, 'seed $seed');
    }
    while (tester.binding.hasScheduledFrame) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  });
}

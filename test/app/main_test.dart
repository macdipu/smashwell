import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/analytics/analytics_sink.dart';
import 'package:smashwell/app/analytics/run_analytics.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/audio/music_service.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/playing_view.dart';
import 'package:smashwell/main.dart';
import 'package:smashwell/render/open_world/endless_world.dart';

import '../render/well/fake_sim.dart' show FakeState;
import 'audio/fakes.dart' hide FakeState;
import 'runs/game_levels.dart';

void main() {
  testWidgets('the app shows each run with its own seed, and Endless plays the '
      'loop of its ground', (tester) async {
    final folder = Directory.systemTemp.createTempSync('smashwell_main');
    addTearDown(() => folder.deleteSync(recursive: true));
    final balance = gameBalance();
    final player = FakeMusic();
    final music = MusicService(player: player, worlds: balance.worldCount);
    addTearDown(music.dispose);
    final app = gameApp(
      balance: balance,
      runs: gameRuns(balance, firstSeed: 41),
      save: SaveStore.open(folder),
      feedback: FeedbackService(
        player: FakePlayer(),
        vibrator: FakeVibrator(),
        lowBalls: balance.lowBalls,
      ),
      music: music,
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

      final state = FakeState()..world = 0;
      final heard = <String?>[];
      final right = <String>[];
      for (var room = 1; room <= 12; room++) {
        state.room = room;
        // Its loop gets ready, is heard, and that of the next room loads.
        for (var frame = 0; frame < 3; frame++) {
          state.step += 200;
          music.onFrame(state);
          await tester.pump();
        }
        heard.add(player.playing);
        final kit = room == 1 ? 0 : EndlessWorld.of(seed, room).kits.kit;
        final loop = shippedLoops.contains(kit) ? kit : 0;
        right.add('music_w${'$loop'.padLeft(2, '0')}');
      }
      expect(heard, right);
      expect(right.toSet().length, greaterThan(3));
      music.leaveRun(ended: false);
    }
    while (tester.binding.hasScheduledFrame) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  });
}

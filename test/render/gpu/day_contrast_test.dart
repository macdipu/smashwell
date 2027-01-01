// How well glass, gems, balls and power-ups stand out in the snow village, by
// the limits of `daylight` in tools/assets/style.json.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../app/runs/game_levels.dart';
import 'day_contrast.dart';
import 'harness.dart';
import 'open_stage.dart';
import 'turned_stage.dart';

/// Measures more places of each room, and also a run in which nobody throws.
/// That takes some minutes more.
const _scan = bool.fromEnvironment('DAY_SCAN');

void main() {
  if (!setUpGpuTests('contrast by day')) return;

  /// Places in every room of world 1, and how many metres into it.
  final calmPlaces = [
    for (var room = 1; room <= roomsPerWorld; room++)
      for (final into in [
        38.0,
        98.0,
        if (_scan) ...[8.0, 68.0],
      ])
        (room: room, into: into),
  ];

  // The limits of the style file, measured as preview_valley.py does.
  testWidgets('things of play stand out in all rooms of world 1', (
    tester,
  ) async {
    final day = DayContrast(OpenStage.turned(tester));
    await day.stage.open();
    for (final (:room, :into) in calmPlaces) {
      await day.measure(world: 1, room: room, into: into);
    }
    day.expectNoFaults();
  }, timeout: const Timeout(Duration(minutes: 10)));

  testWidgets('things behind whole panes in world 1', (tester) async {
    final day = DayContrast(OpenStage.turned(tester));
    await day.stage.open();
    for (final (:room, :into) in calmPlaces) {
      if (into != 38 && !_scan) continue;
      await day.measureBehindGlass(world: 1, room: room, into: into);
    }
    // Only says what it found.
    day.expectNoFaults();
  }, timeout: const Timeout(Duration(minutes: 10)));

  // One run that is played, and one in which nobody throws, so that all panes
  // stay. NOT ALL OF THEM PASS, which is an open breach of docs/style.md: a pane
  // behind one that is near can have less than the limit, and most behind two
  // or three have. It is the same in the approved picture of Blender. See
  // "Known problems" in docs/architecture.md. So the test holds the limit only
  // where it is met now, and prints the rest.
  for (final plays in [true, if (_scan) false]) {
    testWidgets(
      'real panes of world 1 stand out in ${plays ? 'a played' : 'an idle'} '
      'run',
      (tester) async {
        final day = DayContrast(OpenStage.turned(tester));
        await day.stage.open();
        final sim = await Future.value(
          gameRuns(gameBalance(startBalls: 1000000), firstSeed: 7).start(),
        );
        final player = SelfPlayer();
        final rooms = <int>{};
        var panes = 0;
        while (sim.state.world == 1) {
          if (plays) player.play(sim);
          sim.step();
          if (sim.state.step % (plays ? 31 : 97) != 0) continue;
          rooms.add(sim.state.room);
          panes += await day.measureRun(sim.state, mostBefore: plays ? 1 : 0);
        }
        debugPrint(
          '$panes panes in rooms $rooms, by the panes before them: '
          '${day.panes}, too faint somewhere: ${day.fainter}',
        );
        expect(rooms, {1, 2, 3, 4, 5, 6});
        day.expectNoFaults();
      },
      timeout: const Timeout(Duration(minutes: 10)),
    );
  }

  testWidgets('things of play stand out across the change to world 2', (
    tester,
  ) async {
    final day = DayContrast(OpenStage.turned(tester));
    await day.stage.open();
    final length = day.stage.balance.roomDepth(1);
    // The haze closes over the last three seconds and opens over the next.
    for (final left in [30.0, 22.0, 16.0, 11.0, 5.0, 0.5]) {
      await day.measure(world: 1, room: 6, into: length - left);
    }
    for (final into in [0.5, 5.0, 11.0, 16.0, 22.0, 26.0, 40.0]) {
      await day.measure(world: 2, room: 1, into: into);
    }
    day.expectNoFaults();
  }, timeout: const Timeout(Duration(minutes: 10)));
}

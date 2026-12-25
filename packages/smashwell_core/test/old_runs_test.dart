import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/obstacles.dart';
import 'support/old_obstacle_runs.dart';
import 'support/old_runs.dart';
import 'support/well.dart';

void main() {
  final balance = Balance.parse(balanceText());

  test('rooms with flat, gap and thick panes, gems and Feathers play to the '
      'last bit as they did before the obstacles of worlds 3 to 6', () {
    final glass = oldGlass();
    expect([
      for (var seed = 0; seed < _before.length; seed++)
        digestOfOldRun(balance, glass, seed),
    ], _before);
  });

  test('rooms with everything from worlds 1 to 6 play to the last bit as they '
      'did before the obstacles of worlds 7 to 12', () {
    final glass = oldObstacleGlass();
    expect([
      for (var seed = 0; seed < _beforeWorld7.length; seed++)
        digestOfObstacleRun(balance, glass, seed),
    ], _beforeWorld7);
  });

  test('the same seed and throws give the same run with rotating panes, doors '
      'and rods', () {
    (List<GameEvent>, List<double>) play(int seed) {
      final random = SeededRandom(9);
      double place(double most) => (random.nextDouble() * 2 - 1) * most;
      final sim = WellGameSim(
        balance,
        seed: seed,
        glass: allGlass,
        rooms: (index) => RoomPlan(
          world: 6,
          depth: 60,
          speed: 7,
          panes: [
            const PanePlacement.rotating(depth: 11.5, gapX: 0.54, gapZ: 0.72),
            const PanePlacement.rotating(depth: 52, gapX: -0.9, gapZ: 0),
          ],
          doors: const [
            DoorPlacement(depth: 25, buttonX: 0.9, buttonDepth: 16, buttonZ: 1),
          ],
          rods: [RodsPlacement(depth: 38, turn: index * 0.5)],
          gems: const [
            GemPlacement(kind: GemKind.star, x: 0.5, depth: 44, z: -0.5),
          ],
        ),
      );
      final events = <GameEvent>[];
      final places = <double>[];
      while (sim.state.phase == RunPhase.playing && sim.state.step < 6000) {
        if (sim.state.step % 25 == 0) {
          sim.throwBall(Aim(x: place(0.15), depth: 1, z: place(0.15)));
        }
        events.addAll(sim.step());
        for (final ball in liveBalls(sim)) {
          places.addAll([ball.x, ball.depth, ball.z]);
        }
        for (final pane in sim.state.panes) {
          places.add(pane.angle);
        }
        for (final door in sim.state.doors) {
          places.add(door.slide);
        }
        for (final rods in sim.state.rods) {
          places.add(rods.swing);
        }
      }
      return (events, places);
    }

    final kinds = <(ObstacleType, bool)>{};
    for (var seed = 0; seed < 5; seed++) {
      final (events, places) = play(seed);
      final (eventsAgain, placesAgain) = play(seed);
      expect(eventsAgain, events);
      expect(placesAgain, places);
      for (final event in events.whereType<PaneBroken>()) {
        kinds.add((event.obstacle, event.cause == BreakCause.ball));
      }
    }
    // Enough happens to make the comparison worth something.
    expect(kinds, contains((ObstacleType.rotatingPane, true)));
    expect(kinds, contains((ObstacleType.door, true)));
    expect(kinds, contains((ObstacleType.rods, true)));
  });

  test('things in one room come in any order and share no ID', () {
    final sim = courseOf(
      balance,
      panes: const [PanePlacement(type: PaneType.flat, depth: 90)],
      doors: const [
        DoorPlacement(depth: 80, buttonX: 0, buttonDepth: 60, buttonZ: 0),
        DoorPlacement(depth: 30, buttonX: 0, buttonDepth: 20, buttonZ: 0),
      ],
      rods: const [
        RodsPlacement(depth: 70, turn: 0),
        RodsPlacement(depth: 10, turn: 0),
      ],
      gems: const [GemPlacement(kind: GemKind.amber, x: 0, depth: 9, z: 0)],
    );
    final state = sim.state;
    expect([for (final door in state.doors) door.depth], [30, 80]);
    expect([for (final rods in state.rods) rods.depth], [10, 70]);
    // Doors and rods come last, so nothing else gets another ID.
    expect(state.panes.single.id, 1);
    expect(state.gems.single.id, 2);
    expect([for (final door in state.doors) door.id], [3, 4]);
    expect([for (final rods in state.rods) rods.id], [5, 6]);
    expect(() => state.doors.clear(), throwsUnsupportedError);
    expect(() => state.rods.clear(), throwsUnsupportedError);
  });
}

/// Written down at commit 2c5d034, before those obstacles were added, with
/// `dart run test/support/old_runs.dart 0 24` and a copy of that file.
const _before = [
  71767811586851,
  94572418583501,
  45117699316654,
  125765463958244,
  58816567921721,
  154716448218158,
  190461900861859,
  238741268450278,
  3401236182236,
  226031278730714,
  9608148650827,
  3385035964423,
  133127553988786,
  244703822915697,
  106060967144530,
  67940784012184,
  164525431389299,
  246965393576566,
  235339945276391,
  88236948473731,
  131472225585352,
  17318068554888,
  270131125020404,
  206194178960367,
];

/// Written down at commit 7f922ca, before the obstacles of worlds 7 to 12, with
/// `dart run test/support/old_obstacle_runs.dart 0 24`.
const _beforeWorld7 = [
  197607422863149,
  10337760567644,
  112014244126451,
  186529624093984,
  255196708529350,
  248554677538398,
  252365265486417,
  83886071783145,
  216769757266632,
  34192703883228,
  48032894130450,
  130573076516490,
  157015085360880,
  109200859499831,
  252327252094855,
  108991679793463,
  42262976174206,
  181788395059500,
  13025623562081,
  10792302516924,
  59825309760641,
  259161197108993,
  255753931535536,
  52423630731427,
];

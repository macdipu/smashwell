import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/obstacles.dart';
import 'support/old_obstacle_runs.dart';
import 'support/old_runs.dart';
import 'support/run_record.dart';
import 'support/well.dart';

void main() {
  final balance = Balance.parse(balanceText());

  test('rooms with flat, gap and thick panes, gems and Feathers play as they '
      'did before the obstacles of worlds 3 to 6', () {
    final glass = oldGlass();
    for (var seed = 0; seed < _before.length; seed++) {
      expect(
        resultOfOldRun(balance, glass, seed),
        sameRunAs(_before[seed]),
        reason: 'seed $seed',
      );
    }
  });

  test('rooms with everything from worlds 1 to 6 play as they did before '
      'the obstacles of worlds 7 to 12', () {
    final glass = oldObstacleGlass();
    for (var seed = 0; seed < _beforeWorld7.length; seed++) {
      expect(
        resultOfObstacleRun(balance, glass, seed),
        sameRunAs(_beforeWorld7[seed]),
        reason: 'seed $seed',
      );
    }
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

/// What commit 2c5d034 gives, before those obstacles were added, with
/// `dart run test/support/old_runs.dart 0 24` and copies of that file and of
/// `run_record.dart`.
const _before = [
  (194512990534647, 25962242.562098734),
  (266167593588114, 25601502.89597131),
  (74007968029387, 34588963.031800725),
  (109007892834185, 18499327.124630727),
  (152322154119932, 16584562.74630791),
  (94852090940836, 12681041.242758455),
  (28703574117347, 22106918.789075483),
  (55741057351838, 44898080.79057423),
  (193141968393158, 23909417.201001585),
  (253293518751631, 29088104.276756093),
  (48695393338311, 26475784.755739674),
  (187127818960719, 31673319.95579356),
  (112858006665833, 74613005.9327912),
  (73451805106691, 69157209.55733536),
  (236899414799531, 21312337.03276846),
  (36997136214596, 26464327.251787245),
  (202826775844483, 28522875.048829332),
  (34296216898554, 44407803.82602808),
  (177169940715432, 25673454.320685267),
  (243009046837805, 36222480.192755185),
  (61366925343443, 39242897.988424174),
  (222702851340417, 24655228.751019277),
  (244468722675837, 21627843.37555115),
  (210813634042371, 26439860.05819175),
];

/// What commit 7f922ca gives, before the obstacles of worlds 7 to 12, with
/// `dart run test/support/old_obstacle_runs.dart 0 24` and copies of that file
/// and of `run_record.dart`.
const _beforeWorld7 = [
  (37405131266588, 17467725.705625303),
  (151050657286229, 21687955.899014056),
  (130176197635353, 25906286.332046863),
  (179154030518191, 43725828.84776098),
  (127861236029355, 34268018.503451936),
  (130911591800245, 22880058.325649314),
  (128660611188718, 41459278.91441685),
  (263363264237042, 35847946.74996307),
  (102556715206741, 36690676.40207884),
  (160917698725248, 18838181.577481203),
  (165341125963371, 29452360.082065884),
  (194038253482672, 27401321.36100771),
  (246786140573978, 26298331.046896007),
  (164967544837194, 13578207.54620249),
  (187433160770412, 16248366.643682186),
  (144867708565903, 44096188.666561365),
  (6490232549797, 21665317.281348117),
  (121069536010756, 23908618.09979797),
  (35250673634213, 11919923.47539186),
  (78606974264142, 35647878.01484296),
  (226613043179081, 19834064.426832803),
  (92202019345782, 52980239.02247976),
  (150071368428374, 16736154.861867353),
  (213948740359708, 18627207.24048817),
];

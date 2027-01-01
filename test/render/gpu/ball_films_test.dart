// Films of thrown balls over turned land, with arcs and without. Runs only with
// --dart-define=PICTURES=<folder>. Each film is a folder of frames, 30 a
// second, and balls.txt says where the first ball is drawn.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../app/runs/game_levels.dart';
import '../open_world/kits.dart';
import 'harness.dart';
import 'turned_stage.dart';

const _pictures = String.fromEnvironment('PICTURES');
const _density = int.fromEnvironment('DENSITY', defaultValue: 1);
const _only = String.fromEnvironment('ONLY');

/// A film: what is in the room, and the throws by the step they come in. Each
/// goes to a place of the picture, from -1 to 1 down and across, where 1 is the
/// upper edge of the 75 degrees of view.
typedef _Film = ({
  List<PanePlacement> panes,
  List<GemPlacement> gems,
  Map<int, (double right, double down)> throws,
  int from,
  int frames,
});

const PaneType _flat = PaneType.flat;
final Map<String, _Film> _films = {
  'centre': (
    panes: const [
      PanePlacement(type: _flat, depth: 24),
      PanePlacement(type: _flat, depth: 40),
    ],
    gems: const [],
    throws: const {60: (0.0, 0.0), 130: (0.0, 0.03)},
    from: 58,
    frames: 70,
  ),
  'edge': (
    panes: const [
      PanePlacement(type: _flat, depth: 20),
      PanePlacement(type: _flat, depth: 36),
    ],
    gems: const [GemPlacement(kind: GemKind.amber, x: -1.5, depth: 27, z: -1)],
    throws: const {60: (0.19, -0.05), 100: (-0.1, -0.07)},
    from: 58,
    frames: 60,
  ),
  'sky': (
    panes: const [PanePlacement(type: _flat, depth: 24)],
    gems: const [],
    throws: const {60: (0.1, -0.6), 120: (-0.45, -0.1)},
    from: 58,
    frames: 75,
  ),
  'down': (
    panes: const [PanePlacement(type: _flat, depth: 24)],
    gems: const [],
    throws: const {60: (0.1, 0.5)},
    from: 58,
    frames: 50,
  ),
  'free': (
    panes: const [],
    gems: const [],
    throws: const {60: (0.1, -0.5), 90: (0.0, 0.0), 120: (-0.3, 0.1)},
    from: 58,
    frames: 80,
  ),
  'several': (
    panes: const [
      PanePlacement(type: _flat, depth: 30),
      PanePlacement(type: _flat, depth: 44),
    ],
    gems: const [
      GemPlacement(kind: GemKind.amber, x: 0, depth: 10, z: 0),
      GemPlacement(kind: GemKind.amber, x: 0, depth: 12, z: 0),
      GemPlacement(kind: GemKind.amber, x: 0, depth: 14, z: 0),
    ],
    throws: const {20: (0.0, 0.0), 150: (0.05, -0.02), 200: (-0.1, -0.02)},
    from: 148,
    frames: 60,
  ),
  'thick': (
    panes: const [
      PanePlacement(type: PaneType.thick, depth: 22),
      PanePlacement(type: _flat, depth: 36),
    ],
    gems: const [],
    throws: const {60: (0.05, -0.03), 130: (0.0, 0.0)},
    from: 58,
    frames: 70,
  ),
};

void main() {
  if (_pictures == '' || !setUpGpuTests('films of balls')) {
    test('films', () {}, skip: 'Draws films for people to look at.');
    return;
  }

  for (final MapEntry(key: name, value: film) in _films.entries) {
    if (_only != '' && !_only.split(',').contains(name)) continue;
    for (final arcs in [false, true]) {
      testWidgets('$name, ${arcs ? 'with' : 'without'} arcs', (tester) async {
        final folder = '$_pictures/${name}_${arcs ? 'after' : 'before'}';
        Directory(folder).createSync(recursive: true);
        final stage = TurnedStage(
          tester,
          source: BorrowedKits.allTurned(),
          arcs: arcs,
        );
        // It is another one with --dart-define=DENSITY.
        // ignore: avoid_redundant_argument_values
        await stage.open(density: _density);
        final json = jsonDecode(
          File('assets/config/balance.json').readAsStringSync(),
        ) as Map<String, dynamic>;
        // So that a few gems are enough for four balls.
        json['streakLevels'] = [1, 2, 3];
        json['startBalls'] = 500;
        final sim = WellGameSim(
          Balance.parse(jsonEncode(json)),
          seed: 7,
          glass: gameGlass,
          rooms: (index) => RoomPlan(
            world: 1,
            depth: 120,
            speed: 4,

            panes: index == 0 ? film.panes : const [],
            gems: index == 0 ? film.gems : const [],
          ),
        );
        final tan = math.tan(
          stage.balance.physics.verticalFovDegrees * math.pi / 360,
        );
        final lines = StringBuffer();
        stage.scene
          ..restart()
          ..draw(sim.state, 0);
        for (var step = 1; step <= film.from + 2 * film.frames; step++) {
          if (film.throws[step] case (final right, final down)?) {
            sim.throwBall(Aim(x: right * tan, depth: 1, z: down * tan));
          }
          final events = sim.step();
          stage.scene
            ..afterStep(sim.state, events)
            ..draw(sim.state, 1);
          for (final event in events) {
            lines.writeln('$step ${event.runtimeType}');
          }
          for (final part in stage.renderer.showing(stage.models.ball)) {
            final at = part.matrix.getTranslation();
            final away = -at.y - sim.state.cameraDepth;
            lines.writeln(
              '$step x ${at.x.toStringAsFixed(2)} '
              'z ${at.z.toStringAsFixed(2)} away ${away.toStringAsFixed(1)} '
              'picture ${(at.x / away / tan).toStringAsFixed(3)} '
              '${(at.z / away / tan).toStringAsFixed(3)}',
            );
          }
          final frame = step - film.from;
          if (frame < 0 || frame.isOdd) continue;
          final number = '${frame ~/ 2}'.padLeft(4, '0');
          await stage.picture('$folder/$number.png');
        }
        File('$folder/balls.txt').writeAsStringSync('$lines');
      }, timeout: const Timeout(Duration(minutes: 10)));
    }
  }
}

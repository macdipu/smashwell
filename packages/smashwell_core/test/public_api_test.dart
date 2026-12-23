import 'dart:io';

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

// Imports only the public library, as the app does.
void main() {
  test('a run can be made and played with what the package exports', () {
    String read(String path) => File('../../assets/$path').readAsStringSync();
    final GameSim sim = WellGameSim(
      Balance.parse(read('config/balance.json')),
      seed: 7,
      glass: [
        for (final number in ['01', '02', '03', '04'])
          ShardLayout.parse(read('models/glass_flat_break_$number.json')),
      ],
      panes: const [
        PanePlacement(type: PaneType.flat, depth: 16),
        PanePlacement(type: PaneType.flat, depth: 30),
      ],
      gems: const [GemPlacement(kind: GemKind.amber, x: 0.8, depth: 20, z: 0)],
    );
    expect(sim.state.panes, hasLength(2));
    final events = <GameEvent>[];
    while (sim.state.phase == RunPhase.playing && sim.state.step < 5000) {
      sim.throwBall(Aim(x: 0.1, depth: 1, z: 0));
      events.addAll(sim.step());
    }
    expect(events.first, const WorldEntered(world: 1));
    expect(events.last, isA<RunEnded>());
  });

  test('a bad shard file can be caught', () {
    expect(() => ShardLayout.parse('{}'), throwsA(isA<ShardDataException>()));
  });
}

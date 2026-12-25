import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import 'harness.dart';
import 'open_stage.dart';

void main() {
  if (!setUpGpuTests('open worlds')) return;

  void openTest(
    String name,
    Set<int> open,
    Future<void> Function(OpenStage stage) body,
  ) => testWidgets(name, (tester) async {
    final stage = OpenStage(tester, open);
    await stage.open();
    await body(stage);
  });

  openTest('looks', {2}, (stage) async {
    stage.showLarge();
    for (final (room, into) in [(1, 45.0), (3, 60.0), (6, 100.0)]) {
      final state = openState(room: room, into: into);
      final camera = state.cameraDepth;
      state.panes.addAll([
        FakePane(id: 1, depth: camera + 5.5, pattern: 2)..released.add(3),
        FakePane(id: 2, depth: camera + 11.5),
        FakePane(id: 3, depth: camera + 20, type: PaneType.gap),
        FakePane(id: 4, depth: camera + 30),
      ]);
      state.gems.addAll([
        FakeGem(id: 1, depth: camera + 4.5, x: -0.9, z: 1.3),
        FakeGem(id: 2, depth: camera + 4.5, x: 0.9, z: -1, kind: GemKind.jade),
        FakeGem(
          id: 3,
          depth: camera + 4.5,
          x: -0.9,
          z: -1.3,
          kind: GemKind.star,
        ),
        FakeGem(id: 4, depth: camera + 16, x: 1, z: 0.5),
      ]);
      await stage.draw(state, 'look_${room}_${into.round()}');
      debugPrint(
        '${stage.scene.surroundings.shownHalos} ${stage.calls} calls ${stage.triangles} triangles',
      );
    }
  });
}

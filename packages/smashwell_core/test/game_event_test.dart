import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

void main() {
  test('events with the same data are equal, so two runs can be compared', () {
    PaneBroken broken(List<int> shards) => PaneBroken(
      paneId: 1,
      type: PaneType.flat,
      cause: BreakCause.ball,
      releasedShards: shards,
      x: 0.5,
      depth: 20,
      z: 0,
    );
    expect(broken([1, 2]), broken([1, 2]));
    expect(broken([1, 2]).hashCode, broken([1, 2]).hashCode);
    expect(broken([1, 2]), isNot(broken([1, 3])));
    expect(broken([1, 2]), isNot(broken([1])));
    expect(
      const PowerUpUsed(kind: PowerUpKind.rain),
      isNot(const PowerUpEnded(kind: PowerUpKind.rain)),
    );
    const missed = GemMissed(gemId: 1, kind: GemKind.amber);
    expect(missed, isNot(const GemMissed(gemId: 1, kind: GemKind.jade)));
    expect(missed, isNot(const GemMissed(gemId: 2, kind: GemKind.amber)));
  });

  test('an aim always has length 1 and points down', () {
    final aim = Aim(x: 3, depth: 4, z: 0);
    expect([aim.x, aim.depth, aim.z], [0.6, 0.8, 0]);
    expect(() => Aim(x: 1, depth: 0, z: 0), throwsArgumentError);
    expect(() => Aim(x: 1, depth: -1, z: 0), throwsArgumentError);
    expect(() => Aim(x: double.nan, depth: 1, z: 0), throwsArgumentError);
    expect(() => Aim(x: double.infinity, depth: 1, z: 0), throwsArgumentError);
  });

  test('seconds become whole steps of 1/60 s', () {
    expect(stepsPerSecond, 60);
    expect(stepsIn(30), 1800);
    expect(stepsIn(0.1), 6);
  });
}

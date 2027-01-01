// Balls fall to turned land in the picture, and hit what they hit by the rules.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/turned_world/turned_place.dart';
import 'package:smashwell/render/well/ball_arcs.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../app/runs/game_levels.dart';
import '../open_world/kits.dart';
import '../well/watched_renderer.dart';
import 'dry_renderer.dart';

typedef _Place = ({double x, double depth, double z});

/// A ball after one step: where the rules have it and where it is drawn.
typedef _Moment = ({
  int step,
  _Place rules,
  _Place drawn,
  double fade,
  bool isHit,
});

double _between(_Place a, _Place b) => math.sqrt(
  math.pow(a.x - b.x, 2) +
      math.pow(a.depth - b.depth, 2) +
      math.pow(a.z - b.z, 2),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  final builder = gameBuilder(balance);
  final radius = balance.physics.ballRadius;
  late TurnedPlace land;
  late BallArcs arcs;

  setUpAll(() async {
    final renderer = DryRenderer();
    land = TurnedPlace(
      renderer,
      await readTurnedKit(renderer),
      fogEnd: WellScene.fogEnd,
      tooMany: (what, most) {},
    );
  });
  setUp(() {
    arcs = BallArcs(balance, gameGlass, viewEnd: WellScene.fogEnd);
  });

  WellGameSim simOf(RoomPlan Function(int index) rooms) =>
      WellGameSim(balance, seed: 7, glass: gameGlass, rooms: rooms);

  /// The first room has these things and all others are empty.
  WellGameSim simWith({
    List<PanePlacement> panes = const [],
    List<GemPlacement> gems = const [],
    List<PowerUpPlacement> powerUps = const [],
    List<DoorPlacement> doors = const [],
    List<RodsPlacement> rods = const [],
    List<WindPlacement> winds = const [],
  }) => simOf(
    (index) => index > 0
        ? const RoomPlan(world: 1, depth: 120, speed: 4)
        : RoomPlan(
            world: 1,
            depth: 120,
            speed: 4,
            panes: panes,
            gems: gems,
            powerUps: powerUps,
            doors: doors,
            rods: rods,
            winds: winds,
          ),
  );

  bool isHitByBall(GameEvent event) => switch (event) {
    PaneBroken(:final cause) => cause == BreakCause.ball,
    PaneCracked() || GemBroken() || PowerUpCollected() => true,
    _ => false,
  };

  _Moment momentOf(GameState state, int place, List<GameEvent> events) {
    final ball = state.balls[place];
    return (
      step: state.step,
      rules: (x: ball.x, depth: ball.depth, z: ball.z),
      drawn: (
        x: ball.x + arcs.x(place, 1),
        depth: ball.depth + arcs.depth(place, 1),
        z: ball.z + arcs.z(place, 1),
      ),
      fade: arcs.fade(place, 1),
      isHit: events.any(isHitByBall),
    );
  }

  /// The life of one ball that is thrown in step [at].
  List<_Moment> flight(
    WellGameSim sim,
    Aim aim, {
    int at = 1,
    TurnedPlace? Function(int step)? landAt,
  }) {
    arcs.clear();
    while (sim.state.step < at - 1) {
      sim.step();
    }
    sim.throwBall(aim);
    final moments = <_Moment>[];
    do {
      final events = sim.step();
      final step = sim.state.step;
      arcs.afterStep(sim.state, events, landAt == null ? land : landAt(step));
      if (sim.state.balls[0].active) {
        moments.add(momentOf(sim.state, 0, events));
      }
    } while (sim.state.balls[0].active);
    return moments;
  }

  /// Metres from the middle of a ball down to the snow. That has steep banks,
  /// so a little around it counts too.
  double heightOver(_Place ball) =>
      [
        for (final x in [-0.1, 0.0, 0.1])
          for (final depth in [-0.1, 0.0, 0.1])
            land.groundZ(ball.x + x, ball.depth + depth),
      ].reduce(math.min) -
      ball.z;

  /// Aims all over the glass and a little beside it.
  final aims = [
    for (var x = -3; x <= 3; x++)
      for (var z = -3; z <= 3; z++) Aim(x: 0.06 * x, depth: 1, z: 0.06 * z),
  ];

  group('a hit looks like a hit', () {
    final away = balance.gapDistance * balance.physics.shaftRadius;
    final swing = 2 * balance.rotatingDistance * balance.physics.shaftRadius;
    final rooms = <String, WellGameSim Function()>{
      for (final type in [
        PaneType.flat,
        PaneType.thick,
        PaneType.frosted,
        PaneType.iris,
        PaneType.heart,
      ])
        '${type.name} glass': () =>
            simWith(panes: [PanePlacement(type: type, depth: 17)]),
      'gap glass': () => simWith(
        panes: [
          PanePlacement.gap(depth: 17, gapX: away, gapZ: 0),
          const PanePlacement(type: PaneType.flat, depth: 28),
        ],
      ),
      'rotating glass': () => simWith(
        panes: [
          PanePlacement.rotating(depth: 17, gapX: 0, gapZ: swing),
          const PanePlacement(type: PaneType.flat, depth: 28),
        ],
      ),
      'linked glass': () => simWith(
        panes: const [
          PanePlacement.linked(depth: 17, group: 1),
          PanePlacement.linked(depth: 24, group: 1),
        ],
      ),
      'gems': () => simWith(
        gems: const [
          GemPlacement(kind: GemKind.amber, x: 1, depth: 15, z: 0),
          GemPlacement(kind: GemKind.jade, x: -1, depth: 16, z: 1),
          GemPlacement.circling(kind: GemKind.star, x: 2, depth: 18, z: 0),
        ],
        panes: const [PanePlacement(type: PaneType.flat, depth: 25)],
      ),
      'a power-up': () => simWith(
        powerUps: const [
          PowerUpPlacement(kind: PowerUpKind.rain, x: 0.5, depth: 15, z: 0),
        ],
        panes: const [PanePlacement(type: PaneType.flat, depth: 25)],
      ),
      'a door': () => simWith(
        doors: const [
          DoorPlacement(depth: 22, buttonX: 1, buttonDepth: 14, buttonZ: 1),
        ],
      ),
      'rods': () => simWith(rods: const [RodsPlacement(depth: 17, turn: 0.4)]),
      'glass in the wind': () => simWith(
        winds: const [WindPlacement(depth: 5, height: 10, turn: 1)],
        panes: const [PanePlacement(type: PaneType.flat, depth: 20)],
      ),
    };
    for (final MapEntry(key: name, value: room) in rooms.entries) {
      test('$name: on its path in the whole step of the hit', () {
        var hits = 0;
        var highest = 0.0;
        for (final at in [1, 40, 75, 110]) {
          for (final aim in aims) {
            final ball = flight(room(), aim, at: at);
            for (var i = 1; i < ball.length; i++) {
              highest = math.max(highest, ball[i].rules.z - ball[i].drawn.z);
              if (!ball[i].isHit) continue;
              hits++;
              // Before it and after it, and so all the time in between.
              for (final moment in [ball[i - 1], ball[i]]) {
                expect(
                  _between(moment.rules, moment.drawn),
                  lessThan(1e-6),
                  reason:
                      'thrown in step $at to ${aim.x}, ${aim.z}, in step '
                      '${moment.step}, hit in ${ball[i].step}',
                );
              }
            }
          }
        }
        // Or the test would say nothing.
        expect(hits, greaterThan(20));
        expect(highest, greaterThan(0.2));
      });
    }

    test('a ball behind another one flies on through the hole', () {
      final sim = simWith(
        panes: const [
          PanePlacement(type: PaneType.flat, depth: 17),
          PanePlacement(type: PaneType.flat, depth: 28),
        ],
      );
      var hits = 0;
      var before = <int, _Moment>{};
      for (var step = 1; step < 200; step++) {
        if (step == 1 || step == 9) sim.throwBall(aims[24]);
        final events = sim.step();
        arcs.afterStep(sim.state, events, land);
        final now = {
          for (var i = 0; i < maxLiveBalls; i++)
            if (sim.state.balls[i].active)
              sim.state.balls[i].id: momentOf(sim.state, i, events),
        };
        for (final MapEntry(key: id, value: ball) in now.entries) {
          final last = before[id];
          if (last == null || !ball.isHit) continue;
          // The one that is at the glass.
          final glass = (events.firstWhere(isHitByBall) as PaneBroken).depth;
          if ((ball.rules.depth - glass).abs() > 1) continue;
          hits++;
          expect(_between(ball.rules, ball.drawn), lessThan(1e-6));
          expect(_between(last.rules, last.drawn), lessThan(1e-6));
        }
        before = now;
      }
      expect(hits, 2);
    });
  });

  group('no ball jumps', () {
    // By the rules a ball flies up to 0.9 m in a step, in the fastest world. In
    // the picture it may be 0.3 m more: that is what a fall to the ground adds,
    // 18 m/s. And no more than 0.25 m may come or go from one step to the next,
    // half of its usual step, but where the ball hits something and is thrown
    // another way.
    const mostExtra = 0.3;
    const mostBend = 0.25;

    test('in real rooms of all worlds, with many balls', () {
      var (steps, offPath, mostFar, mostTurn) = (0, 0, 0.0, 0.0);
      for (var seed = 1; seed <= 12; seed++) {
        arcs.clear();
        final sim = gameRuns(
          gameBalance(startBalls: 100000),
          builder: builder,
          firstSeed: seed,
          firstWorld: 2 * seed - 1,
        ).start();
        final run = sim as GameSim;
        final random = SeededRandom(seed, stream: 99);
        final last = <int, List<_Moment>>{};
        for (var step = 1; step <= 20 * stepsPerSecond; step++) {
          if (random.nextInt(9) == 0) {
            double side() => 1.1 * (2 * random.nextDouble() - 1);
            final wide = random.nextInt(4) == 0 ? 0.6 : 0.15;
            run.throwBall(Aim(x: wide * side(), depth: 1, z: wide * side()));
          }
          final events = run.step();
          arcs.afterStep(run.state, events, land);
          for (var i = 0; i < maxLiveBalls; i++) {
            final ball = run.state.balls[i];
            if (!ball.active) continue;
            final seen = last[ball.id] ??= [];
            final now = momentOf(run.state, i, events);
            if (seen.length == 5) seen.removeAt(0);
            seen.add(now);
            // It is not drawn before its second step.
            if (seen.length < 5 || now.fade == 0) continue;
            steps++;
            if (_between(now.rules, now.drawn) > 0.01) offPath++;
            final [_, _, a, b, c] = seen;
            final moved = _between(b.drawn, c.drawn);
            final extra =
                moved -
                balance.physics.ballSpeedRelativeToCamera / stepsPerSecond -
                run.state.fallSpeed / stepsPerSecond -
                0.1;
            mostFar = math.max(mostFar, extra);
            if (extra >= mostExtra) fail('$extra, seed $seed, step $step');
            // How much the way bends, without what the rules do themselves.
            double bend(_Place a, _Place b, _Place c) => _between((
              x: b.x + b.x - a.x,
              depth: b.depth + b.depth - a.depth,
              z: b.z + b.z - a.z,
            ), c);
            final turn = bend(a.drawn, b.drawn, c.drawn);
            // From here on it flies another way, so its arc ends here.
            var isHit = now.isHit;
            for (var i = 2; i < seen.length; i++) {
              isHit |=
                  bend(seen[i - 2].rules, seen[i - 1].rules, seen[i].rules) >
                  0.01;
            }
            // It stops in the snow.
            if (isHit ||
                turn > mostBend && heightOver(c.drawn) < radius + 0.02) {
              continue;
            }
            mostTurn = math.max(mostTurn, turn);
            if (turn >= mostBend) {
              fail('$turn, $seed, $step: ${seen.join('\n')}');
            }
          }
        }
      }
      debugPrint(
        '$steps steps of balls, $offPath beside their path, at most '
        '${mostFar.toStringAsFixed(3)} m too far in one and '
        '${mostTurn.toStringAsFixed(3)} m of bend',
      );
      expect(offPath, greaterThan(steps ~/ 3));
    });
  });

  group('a miss', () {
    final misses = [
      const _Aimed(0, 0),
      const _Aimed(0.1, -0.05),
      const _Aimed(0.05, -0.45),
      const _Aimed(-0.5, 0),
      const _Aimed(0.2, 0.4),
    ];

    test('falls below its straight way, down to the ground and no further', () {
      for (final miss in misses) {
        for (final at in [1, 200]) {
          final ball = flight(simWith(), miss.aim, at: at);
          final reason = 'to ${miss.x}, ${miss.z} in step $at';
          final start = ball.first.rules;
          for (final moment in ball.skip(1)) {
            if (moment.fade == 0) break;
            final straight =
                start.z +
                miss.z *
                    (moment.drawn.depth - start.depth) *
                    // The flight of the camera carries it on too.
                    30 /
                    (30 + 4 * math.sqrt(1 + miss.x * miss.x + miss.z * miss.z));
            if (moment.step > ball.first.step + 12) {
              expect(moment.drawn.z, greaterThan(straight), reason: reason);
            }
            expect(
              moment.drawn.z + radius,
              lessThan(land.groundZ(moment.drawn.x, moment.drawn.depth) + 0.02),
              reason: '$reason, in step ${moment.step}',
            );
          }
          final seen = ball.where((moment) => moment.fade > 0).last;
          expect(
            heightOver(seen.drawn),
            // Less where it flies into the side of a bank.
            lessThan(radius + 0.02),
            reason: '$reason ends on the ground',
          );
          // Well before the rules take it away.
          expect(ball.last.fade, 0, reason: reason);
          expect(seen.step - ball.first.step, lessThan(150), reason: reason);
        }
      }
    });

    test('does not turn back at the wall that nobody can see', () {
      final ball = flight(simWith(), const _Aimed(-0.5, 0).aim);
      var (least, turned) = (0.0, false);
      for (final moment in ball) {
        if (moment.fade == 0) break;
        expect(moment.drawn.x, lessThanOrEqualTo(least + 1e-9));
        least = moment.drawn.x;
        turned |= moment.rules.x > moment.drawn.x + 1;
      }
      expect(turned, isTrue, reason: 'by the rules it does');
    });
  });

  test('a ball that bounces off thick glass falls too', () {
    final ball = flight(
      simWith(panes: const [PanePlacement(type: PaneType.thick, depth: 20)]),
      aims[24],
    );
    final hit = ball.indexWhere((moment) => moment.isHit);
    expect(ball.last.rules.depth, lessThan(ball[hit].rules.depth));
    var lowest = 0.0;
    for (final moment in ball.skip(hit)) {
      expect(moment.drawn.z, greaterThanOrEqualTo(lowest - 1e-9));
      lowest = moment.drawn.z;
    }
    expect(lowest, greaterThan(2));
  });

  group('over no land', () {
    test('a ball stays on its path', () {
      for (final aim in aims) {
        final ball = flight(
          simWith(panes: const [PanePlacement(type: PaneType.flat, depth: 20)]),
          aim,
          landAt: (_) => null,
        );
        for (final moment in ball) {
          expect(moment.drawn, moment.rules);
          expect(moment.fade, 1);
        }
      }
    });

    test('one that was thrown before the border ends its arc', () {
      final ball = flight(
        simWith(
          panes: const [
            PanePlacement(type: PaneType.flat, depth: 20),
            PanePlacement(type: PaneType.flat, depth: 34),
          ],
        ),
        aims[24],
        landAt: (step) => step < 15 ? land : null,
      );
      final hit = ball.indexWhere((moment) => moment.isHit);
      expect(ball[20].rules.z - ball[20].drawn.z, greaterThan(0.1));
      for (final moment in ball.skip(hit - 1)) {
        expect(_between(moment.rules, moment.drawn), lessThan(1e-6));
      }
    });
  });

  group('in the scene', () {
    Future<(WellScene, DryRenderer, WellModels)> sceneOf(
      KitSource source,
    ) async {
      final renderer = DryRenderer();
      final kits = KitLibrary(source);
      final models = await WellModels.load(
        renderer,
        withBreaks: kits.hasTurned,
      );
      final scene = WellScene(renderer, models, balance, kits: kits);
      return (scene, renderer, models);
    }

    /// Where the only ball is drawn after each second step and in the middle of
    /// it, over a run with so many pictures for each step. With 0 or 1 there is
    /// none in the middle.
    Future<List<String>> drawn(KitSource source, int pictures) async {
      final (scene, renderer, models) = await sceneOf(source);
      final sim = simWith(
        panes: const [PanePlacement(type: PaneType.flat, depth: 24)],
      );
      await scene.prepare(sim.state, limit: KitLibrary.loadLimit);
      scene
        ..restart()
        ..draw(sim.state, 0);
      final places = <String>[];
      for (var step = 1; step < 120; step++) {
        if (step == 30) sim.throwBall(Aim(x: 0.05, depth: 1, z: -0.03));
        scene.afterStep(sim.state, sim.step());
        // Some phones draw one picture for two steps.
        if (pictures == 0 && step.isOdd) continue;
        for (var i = 1; i <= math.max(1, pictures); i++) {
          final mix = i / math.max(1, pictures);
          scene.draw(sim.state, mix);
          if (step.isOdd || mix != 0.5 && mix != 1) continue;
          for (final part in renderer.showing(models.ball)) {
            final at = placeOf(part);
            places.add('$step $mix ${at.x} ${at.y} ${at.z} ${part.fade}');
          }
        }
      }
      return places;
    }

    test('the way is the same at any frame rate', () async {
      final usual = await drawn(BorrowedKits.allTurned(), 2);
      expect(usual, hasLength(greaterThan(40)));
      expect(await drawn(BorrowedKits.allTurned(), 8), usual);
      final whole = [
        for (final place in usual)
          if (place.split(' ')[1] == '1.0') place,
      ];
      expect(whole, hasLength(greaterThan(20)));
      for (final pictures in [0, 1, 3]) {
        expect(await drawn(BorrowedKits.allTurned(), pictures), whole);
      }
    });

    test('worlds that are not turned keep the old way', () async {
      final old = await drawn(AssetKits(const {}), 1);
      expect(await drawn(BorrowedKits.allTurned(), 1), isNot(old));
      // World 1 is walled here, and only world 3 is turned.
      final other = BorrowedKits(
        const {},
        turned: {3: BorrowedKits.allTurned().turned[3]!},
      );
      expect(await drawn(other, 1), old);
    });
  });
}

class _Aimed {
  const _Aimed(this.x, this.z);

  final double x;
  final double z;
  Aim get aim => Aim(x: x, depth: 1, z: z);
}

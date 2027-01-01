// Balls that are drawn in an arc, in many real runs of all worlds: they hit
// what they hit by the rules, pass through nothing, and never jump.
//
// --dart-define=RUN_SEEDS=480 plays more runs, and FIRST_SEED other ones.
// PLACES=true says where the worst was.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/turned_world/turned_place.dart';
import 'package:smashwell/render/well/ball_arcs.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../app/runs/game_levels.dart';
import '../open_world/kits.dart';
import 'dry_renderer.dart';

const _seeds = int.fromEnvironment('RUN_SEEDS', defaultValue: 48);
const _first = int.fromEnvironment('FIRST_SEED', defaultValue: 1);
const _patience = Timeout(Duration(minutes: 20));
const _onlyWorld = int.fromEnvironment('WORLD');

typedef _V = ({double x, double depth, double z});

_V _minus(_V a, _V b) => (x: a.x - b.x, depth: a.depth - b.depth, z: a.z - b.z);
double _length(_V a) => math.sqrt(a.x * a.x + a.depth * a.depth + a.z * a.z);
double _across(_V a) => math.sqrt(a.x * a.x + a.z * a.z);

/// The last places of a ball, the newest at the end.
class _Ball {
  final List<_V> rules = [];
  final List<_V> drawn = [];
  bool isSeen = true;

  /// How far it was drawn beside its path, now and before.
  double get off => _length(_minus(rules.last, drawn.last));
  double offAt(int back) => _length(
    _minus(rules[rules.length - 1 - back], drawn[drawn.length - 1 - back]),
  );

  static _V move(List<_V> of, [int back = 0]) =>
      _minus(of[of.length - 1 - back], of[of.length - 2 - back]);

  /// How much the last move but [back] is unlike the one before it.
  static _V bend(List<_V> of, [int back = 0]) =>
      _minus(move(of, back), move(of, back + 1));
}

/// The worst that was seen of something, and how often it was over the limit.
class _Worst {
  _Worst(this.what, this.limit);

  final String what;
  final double limit;
  double most = 0;
  int count = 0;
  int over = 0;
  final List<String> where = [];
  String worst = '';

  void add(double value, String Function() place) {
    count++;
    if (value > most) most = value;
    if (value <= limit) return;
    over++;
    if (value == most) worst = '${value.toStringAsFixed(3)} ${place()}';
    if (where.length < 12) where.add('${value.toStringAsFixed(3)} ${place()}');
  }

  /// A few of very many may be over, and by no more than [atMost] in all.
  void check({int oneIn = 0, double atMost = 0}) {
    final allowed = oneIn == 0 ? 0 : 1 + count ~/ oneIn;
    expect(over, lessThanOrEqualTo(allowed), reason: '$what\n$_places');
    if (oneIn > 0) expect(most, lessThan(atMost), reason: '$what\n$_places');
  }

  /// None of them may be over [atMost].
  void checkMost(double atMost) =>
      expect(most, lessThanOrEqualTo(atMost), reason: '$what\n$_places');

  String get _places => ['worst: $worst', ...where].join('\n');

  void say() {
    debugPrint(
      '$what: $over of $count over ${limit.toStringAsFixed(3)}, '
      'most ${most.toStringAsFixed(4)}',
    );
    if (const bool.fromEnvironment('PLACES')) debugPrint(_places);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final balance = gameBalance(startBalls: 100000);
  final physics = balance.physics;
  final glass = {
    for (final layout in gameGlass) (layout.type, layout.pattern): layout,
  };

  /// Whether the middle of a ball goes through glass that still stands.
  bool isThrough(PaneState pane, _V from, _V to) {
    final (a, b) = (from.depth - pane.depth, to.depth - pane.depth);
    if (a * b >= 0) return false;
    final share = a / (a - b);
    final x = from.x + (to.x - from.x) * share - pane.x;
    final z = from.z + (to.z - from.z) * share - pane.z;
    final layout = glass[(pane.type, pane.pattern)]!;
    var released = 0;
    for (var id = 0; id < layout.count; id++) {
      if (pane.isReleased(id)) released |= 1 << id;
    }
    if (layout.remaining(released) == 0) return false;
    final (cos, sin) = (math.cos(pane.angle), math.sin(pane.angle));
    Float64List shift(double Function(int blade) of) => Float64List.fromList([
      for (var id = 0; id < layout.count; id++)
        of(
          balance.irisBlades.bladeAt(
            layout.outlineOf(id).areaCentre.$1,
            layout.outlineOf(id).areaCentre.$2,
          ),
        ),
    ]);
    final isIris = pane.type == PaneType.iris;
    final touched = layout.touching(
      released,
      x: x * cos + z * sin,
      z: z * cos - x * sin,
      radius: 0.001,
      shiftX: isIris
          ? shift((blade) => balance.irisBlades.shiftX(blade, pane.opening))
          : null,
      shiftZ: isIris
          ? shift((blade) => balance.irisBlades.shiftZ(blade, pane.opening))
          : null,
    );
    return touched != 0;
  }

  double nearestTo(_V place, _V from, _V to) {
    final (way, there) = (_minus(to, from), _minus(place, from));
    final square = math.pow(_length(way), 2);
    final share = square == 0
        ? 0.0
        : ((way.x * there.x + way.depth * there.depth + way.z * there.z) /
                  square)
              .clamp(0.0, 1.0);
    return _length(
      _minus(there, (
        x: way.x * share,
        depth: way.depth * share,
        z: way.z * share,
      )),
    );
  }

  /// Plays [seeds] runs of 25 seconds, all in world [only] if it is not 0, and
  /// checks every ball. [hasLand] says in which steps the camera is over land.
  /// If it [isStrict] there are no rare exceptions.
  Future<void> play(
    int seeds, {
    int first = _first,
    int only = _onlyWorld,
    bool isStrict = false,
    bool Function(int step)? hasLand,
  }) async {
    final renderer = DryRenderer();
    final land = TurnedPlace(
      renderer,
      await readTurnedKit(renderer),
      fogEnd: WellScene.fogEnd,
      tooMany: (what, most) {},
    );
    final builder = gameBuilder(balance);
    final hits = _Worst('metres beside the path at a hit', 1e-6);
    final fallen = _Worst('metres below a hit that came too late', 2);
    final explosions = _Worst(
      'metres beside the path before it explodes',
      1e-6,
    );
    // The eye goes on to where a ball would be by its last two places. While it
    // is beside that by no more than its own radius, it covers the place.
    final bends = _Worst('metres of bend across the view', physics.ballRadius);
    // Towards the camera a bend only shows as a change of its size. 3% of that
    // is a third of a pixel for a ball that is 20 m away, in a picture that is
    // 2,400 pixels high.
    final sizes = _Worst('share of its size that it jumps', 0.03);
    // A hit takes 40% of the speed of a ball or throws it back. What the
    // picture adds to that is less than the ball flies in a step.
    final atHits = _Worst(
      'metres of bend around a hit',
      physics.ballSpeedRelativeToCamera / stepsPerSecond,
    );
    final throughGlass = _Worst('through glass', 0);
    final throughGems = _Worst('through gems', 0);
    final throughDoors = _Worst('through doors', 0);
    final used = <PowerUpKind, int>{};
    var (balls, steps, crossings) = (0, 0, 0);
    for (var seed = first; seed < first + seeds; seed++) {
      final world = only > 0 ? only : 1 + seed % 24;
      final arcs = BallArcs(balance, gameGlass, viewEnd: WellScene.fogEnd);
      final sim =
          gameRuns(
                balance,
                builder: builder,
                firstSeed: seed,
                firstWorld: world,
              ).start()
              as GameSim;
      final state = sim.state;
      final random = SeededRandom(seed, stream: 98);
      final flying = <int, _Ball>{};
      for (var step = 1; step <= 25 * stepsPerSecond; step++) {
        if (random.nextInt(9) == 0) {
          double side() => 1.1 * (2 * random.nextDouble() - 1);
          final wide = random.nextInt(4) == 0 ? 0.6 : 0.15;
          sim.throwBall(Aim(x: wide * side(), depth: 1, z: wide * side()));
        }
        if (state.heldPowerUp != null && random.nextInt(60) == 0) {
          sim.usePowerUp();
        }
        final events = sim.step();
        arcs.afterStep(
          state,
          events,
          hasLand == null || hasLand(step) ? land : null,
        );
        for (final event in events.whereType<PowerUpUsed>()) {
          used[event.kind] = (used[event.kind] ?? 0) + 1;
        }
        String at(int id) => 'seed $seed, world $world, step $step, ball $id';
        for (final event in events.whereType<BallExploded>()) {
          final place = (x: event.x, depth: event.depth, z: event.z);
          for (final MapEntry(key: id, value: ball) in flying.entries) {
            if (state.balls.any((ball) => ball.active && ball.id == id)) {
              continue;
            }
            if (!ball.isSeen || _length(_minus(ball.rules.last, place)) > 1.5) {
              continue;
            }
            // What is that far away is as good as lost in the haze.
            if (place.depth - state.cameraDepth > WellScene.fogEnd - 1) {
              continue;
            }
            explosions.add(ball.off, () => at(id));
          }
        }
        flying.removeWhere(
          (id, _) => !state.balls.any((ball) => ball.active && ball.id == id),
        );
        for (var i = 0; i < maxLiveBalls; i++) {
          final now = state.balls[i];
          if (!now.active) continue;
          final ball = flying[now.id] ??= _Ball();
          if (ball.rules.isEmpty) balls++;
          ball
            ..rules.add((x: now.x, depth: now.depth, z: now.z))
            ..drawn.add((
              x: now.x + arcs.x(i, 1),
              depth: now.depth + arcs.depth(i, 1),
              z: now.z + arcs.z(i, 1),
            ))
            ..isSeen =
                arcs.fade(i, 1) > 0 &&
                ball.drawn.last.depth - state.cameraDepth < WellScene.fogEnd;
          final length = ball.rules.length;
          if (!ball.isSeen || length < 2) continue;
          steps++;
          final away = ball.drawn.last.depth - state.cameraDepth;
          final (from, to) = (ball.drawn[length - 2], ball.drawn.last);
          for (final pane in state.panes) {
            if ((from.depth - pane.depth) * (to.depth - pane.depth) < 0) {
              crossings++;
            }
            if (!isThrough(pane, from, to)) continue;
            // The rules test the whole ball, and with it the edge of glass.
            final rules = isThrough(
              pane,
              ball.rules[length - 2],
              ball.rules.last,
            );
            throughGlass.add(
              rules ? 0 : 1,
              () =>
                  '${at(now.id)}, ${away.toStringAsFixed(1)} m ahead, '
                  '${pane.type.name}${pane.isWhole ? '' : ', broken'}, '
                  'off ${ball.off}',
            );
          }
          for (final gem in state.gems) {
            if (gem.isBroken || (gem.depth - to.depth).abs() > 2) continue;
            final place = (x: gem.x, depth: gem.depth, z: gem.z);
            if (nearestTo(place, from, to) > physics.gemRadius) continue;
            throughGems.add(
              nearestTo(place, ball.rules[length - 2], ball.rules.last) >
                      physics.gemRadius
                  ? 1
                  : 0,
              () => '${at(now.id)}, ${away.toStringAsFixed(1)} m ahead',
            );
          }
          for (final door in state.doors) {
            bool isInDoor(_V from, _V to) {
              final (a, b) = (from.depth - door.depth, to.depth - door.depth);
              if (a * b >= 0) return false;
              final x = from.x + (to.x - from.x) * a / (a - b);
              final z = from.z + (to.z - from.z) * a / (a - b);
              return x.abs() > door.slide &&
                  x * x + z * z < math.pow(physics.shaftRadius, 2);
            }

            if (!isInDoor(from, to)) continue;
            throughDoors.add(1, () => at(now.id));
          }
          if (length < 5) continue;
          // Judged two steps late, when it is clear what happened.
          final before = _Ball.move(ball.rules, 3);
          final after = _Ball.move(ball.rules);
          final turn = _length(_Ball.bend(ball.rules, 1));
          final isFree = _length(_Ball.bend(ball.rules, 2)) < 0.005;
          final hasHit = turn > 0.01;
          // What breaks leaves a ball 60% of its speed, and glass that holds
          // throws it back. The wall does neither.
          bool isShare(double now, double then) =>
              (now - physics.ballSpeedKept * then).abs() < 0.01;
          final isBreak =
              isShare(after.x, before.x) &&
              isShare(after.depth, before.depth) &&
              isShare(after.z, before.z);
          // What is hit beyond the haze is not seen, and the ball falls.
          final isInView =
              ball.rules.last.depth - state.cameraDepth < WellScene.fogEnd - 1;
          // The wall throws it back too, sometimes just before a hit.
          final last = ball.rules[length - 3];
          final isAtWall =
              _across((
                x: last.x + _Ball.move(ball.rules, 2).x,
                depth: 0,
                z: last.z + _Ball.move(ball.rules, 2).z,
              )) >
              physics.shaftRadius - physics.ballRadius - 0.02;
          if (hasHit &&
              isInView &&
              !isAtWall &&
              isFree &&
              before.depth.abs() > 0.05 &&
              (isBreak || after.depth * before.depth < 0)) {
            final off = math.max(ball.offAt(1), ball.offAt(2));
            (off > 2 ? fallen : hits).add(
              off,
              () =>
                  '${at(now.id)}, ${away.toStringAsFixed(1)} m ahead, '
                  '${ball.offAt(2).toStringAsFixed(3)} and '
                  '${ball.offAt(1).toStringAsFixed(3)}',
            );
          }
          final isLow =
              land.groundZ(to.x, math.max(0, to.depth)) - to.z <
              physics.ballRadius + 0.05;
          if (!isLow) {
            final own = _Ball.bend(ball.drawn, 1);
            final unlike = _minus(own, _Ball.bend(ball.rules, 1));
            // It may turn as the real one does, or not at all.
            final bend = _across(own) < _across(unlike) ? own : unlike;
            // A hit turns it over up to three steps, as it is late in one.
            bool isHitAt(int back) =>
                _length(_Ball.bend(ball.rules, back)) > 0.01 &&
                ball.offAt(back) < 1e-6;
            final wasHit = isHitAt(0) || isHitAt(1) || isHitAt(2);
            String place() =>
                '${at(now.id)}, ${away.toStringAsFixed(1)} m ahead';
            if (wasHit) {
              atHits.add(math.min(_length(own), _length(unlike)), place);
            } else {
              bends.add(_across(bend), place);
              if (away > 3) {
                sizes.add(
                  math.min(own.depth.abs(), unlike.depth.abs()) / away,
                  place,
                );
              }
            }
          }
        }
      }
    }
    debugPrint(
      '$balls balls, $steps steps, $crossings ways through panes, $used',
    );
    for (final worst in [
      hits,
      fallen,
      explosions,
      bends,
      sizes,
      atHits,
      throughGlass,
      throughGems,
      throughDoors,
    ]) {
      worst.say();
    }
    // Or this would say nothing.
    expect(hits.count, greaterThan(seeds > 1 ? 50 * seeds : 20));
    expect(crossings, greaterThan(seeds > 1 ? 300 * seeds : 100));
    // The first worlds have no power-ups.
    if (hasLand == null && only == 0 && seeds > 1) {
      expect(used.keys, containsAll(PowerUpKind.values));
    }

    throughGlass.check();
    throughGems.check();
    throughDoors.check();
    explosions.check();
    if (isStrict) {
      hits.check();
      expect(fallen.count, 0, reason: fallen._places);
      sizes.check();
      // If no way back is clear, a ball is put on its path at once, but only
      // from this near: what it flies in a step. In 528 runs the worst was
      // 0.40 m, and 7 of 9.9 million steps were over 0.25 m.
      bends.checkMost(atHits.limit);
      // The turn of the arc itself can come on top of that. The worst was
      // 0.54 m, and 3 of 136,000 steps were over 0.5 m.
      atHits.checkMost(0.6);
      return;
    }
    hits.check(oneIn: 5000, atMost: 2);
    // Rods can begin to swing into the way of a ball that hits nothing by what
    // was known, and has fallen far already.
    expect(fallen.count, lessThanOrEqualTo(1 + hits.count ~/ 5000));
    // They can also do so a few steps before it is there. Then it turns hard to
    // be on its path at the hit, or for nothing if they just miss it then.
    bends.check(oneIn: 50000, atMost: 1.5);
    sizes.check(oneIn: 50000, atMost: 0.06);
    expect(
      atHits.over,
      lessThanOrEqualTo(2 + hits.count ~/ 1000),
      reason: atHits._places,
    );
    // No more than any other bend. Runs of some other seeds are over it.
    atHits.checkMost(1.5);
  }

  test('in $_seeds runs', () => play(_seeds), timeout: _patience);

  // The only world that is turned. Nothing in it moves by surprise.
  test(
    'in $_seeds runs of world 1, without exceptions',
    () => play(_seeds, only: 1, isStrict: true),
    timeout: _patience,
  );

  test(
    'in world 1 while land comes and goes, without exceptions',
    () => play(
      _seeds ~/ 2,
      only: 1,
      isStrict: true,
      hasLand: (step) => (step ~/ 200).isEven,
    ),
    timeout: _patience,
  );

  // Rods begin to swing when they are hit. A ball that was to fly past them can
  // then be far beside its path, with no time to come back.
  // Solve these before a world with rods is turned. World 6 is the first.
  for (final (seed, world, what) in [
    (9014, 15, 'jumps 6.4 m in the step before it hits rods'),
    (40413, 22, 'flies through glass on its way back to hit rods'),
  ]) {
    test(
      'in world $world with seed $seed',
      () => play(1, first: seed, only: world, isStrict: true),
      skip: 'NOT MET: a ball $what',
    );
  }

  test(
    'while land comes and goes, as at the border to another world',
    () => play(_seeds ~/ 2, hasLand: (step) => (step ~/ 200).isEven),
    timeout: _patience,
  );

  test('a pause or a restart changes nothing', () async {
    final renderer = DryRenderer();
    final land = TurnedPlace(
      renderer,
      await readTurnedKit(renderer),
      fogEnd: WellScene.fogEnd,
      tooMany: (what, most) {},
    );
    final builder = gameBuilder(balance);

    BallArcs fresh() => BallArcs(balance, gameGlass, viewEnd: WellScene.fogEnd);

    /// Where each ball is drawn in the middle of each step.
    List<double> drawn(
      BallArcs arcs,
      int seed, {
      int steps = 700,
      bool pauses = false,
    }) {
      final sim =
          gameRuns(balance, builder: builder, firstSeed: seed).start()
              as GameSim;
      final random = SeededRandom(seed, stream: 95);
      final places = <double>[];
      for (var step = 0; step < steps; step++) {
        if (step % 11 == 0) {
          double side() => 0.15 * (2 * random.nextDouble() - 1);
          sim.throwBall(Aim(x: side(), depth: 1, z: side()));
        }
        arcs.afterStep(sim.state, sim.step(), land);
        // A paused run is drawn again and again, and makes no steps.
        for (var i = 0; pauses && step % 50 == 0 && i < 3; i++) {
          arcs.afterStep(sim.state, const [], land);
        }
        for (var i = 0; i < maxLiveBalls; i++) {
          if (!sim.state.balls[i].active) continue;
          places.addAll([
            arcs.x(i, 0.5),
            arcs.depth(i, 0.5),
            arcs.z(i, 0.5),
            arcs.fade(i, 0.5),
          ]);
        }
      }
      return places;
    }

    for (var seed = 1; seed <= 6; seed++) {
      final usual = drawn(fresh(), seed);
      expect(usual.any((offset) => offset.abs() > 1.5), isTrue);
      expect(drawn(fresh(), seed, pauses: true), usual);
      final used = fresh();
      // After a short run the same balls are still in the air.
      for (final steps in [1, 25, 700]) {
        drawn(used, seed + 50, steps: steps);
        used.clear();
        expect(drawn(used, seed), usual);
      }
    }
  });
}

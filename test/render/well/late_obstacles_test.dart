// The obstacles of worlds 7 to 12 with the real rules and models, and no GPU:
// what is drawn must be where the state has it, at every moment.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flame_3d/core.dart' show Vector3;
import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/well/flying_shards.dart';
import 'package:smashwell/render/well/glints.dart';
import 'package:smashwell/render/well/obstacle_looks.dart';
import 'package:smashwell/render/well/obstacle_models.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

import 'fake_sim.dart';
import 'obstacle_room.dart';
import 'watched_renderer.dart';

/// Without a GPU, the fog has nowhere to go.
class _Renderer extends WatchedRenderer {
  @override
  void setFog({
    required Color color,
    required double start,
    required double end,
  }) {}
}

class _LinkedPane extends FakePane {
  _LinkedPane({required super.id, required super.depth, required this.link})
    : super(type: PaneType.linked);

  @override
  final int link;
}

double _length(double x, double z) => math.sqrt(x * x + z * z);

double _mix(double from, double to, double mix) => from + (to - from) * mix;

/// Every corner of a part in the scene, with depth instead of height.
List<Vector3> _cornersOf(PlacedPart part) {
  final positions = part.shape.surface.positions;
  return [
    for (var i = 0; i < positions.length; i += 3)
      if (part.matrix.transformed3(
            Vector3(positions[i], positions[i + 1], positions[i + 2]),
          )
          case final at)
        Vector3(at.x, -at.y, at.z),
  ];
}

Iterable<double> _depthsOf(Iterable<PlacedPart> parts) =>
    parts.expand(_cornersOf).map((corner) => corner.y);

/// How near a part comes to the axis on the level. 0 if it covers it.
double _nearestToAxis(PlacedPart part) {
  final corners = _cornersOf(part);
  final indices = part.shape.surface.indices;
  var nearest = double.infinity;
  for (var i = 0; i < indices.length; i += 3) {
    var positive = 0;
    var negative = 0;
    for (var c = 0; c < 3; c++) {
      final a = corners[indices[i + c]];
      final b = corners[indices[i + (c + 1) % 3]];
      final (ex, ez) = (b.x - a.x, b.z - a.z);
      final square = ex * ex + ez * ez;
      final t = square == 0
          ? 0.0
          : (-(a.x * ex + a.z * ez) / square).clamp(0.0, 1.0);
      nearest = math.min(nearest, _length(a.x + ex * t, a.z + ez * t));
      final side = a.x * b.z - a.z * b.x;
      if (side > 1e-9) positive++;
      if (side < -1e-9) negative++;
    }
    if (positive == 3 || negative == 3) return 0;
  }
  return nearest;
}

/// The rules in `docs/gameplay.md`: closed for 2 beats, then open for 2, with
/// half a beat to move 0.9 m, and as wide as the camera at each change.
double _openingAt(int step) {
  final beat = (step % 150) / 37.5;
  final fromMiddle = math.min((beat - 3).abs(), 4 - (beat - 3).abs());
  return (0.6 + (1 - fromMiddle) / 0.5 * 0.9).clamp(0.0, 0.9);
}

/// The table in `docs/assets.md`, "Iris, moving".
({double x, double z}) _wayOf(int blade, double opening, double turn) {
  final way = opening / math.cos(math.pi / 8);
  final direction = (blade * 45 + 22.5 + 90) * math.pi / 180 + turn;
  return (x: way * math.cos(direction), z: way * math.sin(direction));
}

Map<String, dynamic> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  final rooms = ObstacleRooms(balance);

  late _Renderer renderer;
  late WellModels models;
  late WellScene scene;

  setUp(() async {
    renderer = _Renderer();
    models = await WellModels.load(renderer);
    scene = WellScene(renderer, models, balance);
  });

  List<GameEvent> step(GameSim sim) {
    final events = sim.step();
    scene.afterStep(sim.state, events);
    return events;
  }

  void playTo(GameSim sim, int number) {
    while (sim.state.step < number) {
      step(sim);
    }
  }

  void playUntil(GameSim sim, bool Function() done) {
    for (var i = 0; !done(); i++) {
      if (i > 3000) fail('it never happened');
      step(sim);
    }
  }

  List<PlacedPart> named(String start) => [
    for (final part in [...renderer.slots, ...renderer.batched])
      if (part.visible && part.name.startsWith(start)) part,
  ];
  List<PlacedPart> blades() => named('blade_');

  /// Not `inPlace`, which has every batched part.
  List<PlacedPart> remains() => [
    for (final part in renderer.inPlace)
      if (part.name.startsWith('shard_')) part,
  ];
  List<PlacedPart> flying(PaneState pane) =>
      renderer.showing(models.brokenPane(pane.type, pane.pattern));
  List<SlotPart> heartLines() => [
    for (final line in models.obstacles.heartLines) ...renderer.showing(line),
  ];
  List<SlotPart> links() => renderer.showing(models.obstacles.linkLines);
  List<SlotPart> marks() => renderer.showing(models.obstacles.linkMarks);
  List<PlacedPart> dust() {
    final shapes = (models.obstacles.dust as LoadedModel).shapes;
    return [
      for (final part in renderer.batched)
        if (part.visible && shapes.contains(part.shape)) part,
    ];
  }

  GameSim only({
    List<PanePlacement> panes = const [],
    List<GemPlacement> gems = const [],
    List<WindPlacement> winds = const [],
    int seed = 1,
  }) => rooms.start(
    RoomPlan(
      world: 12,
      depth: 120,
      speed: 5.8,
      panes: panes,
      gems: gems,
      winds: winds,
    ),
    seed: seed,
  );

  /// Each shard in [parts] has the corners that the rules use. [away] is how
  /// far the shard is from its place in the file.
  void expectShards(
    Iterable<PlacedPart> parts,
    PaneState pane, [
    ({double x, double z}) Function(double x, double z)? away,
  ]) {
    final file = _json(
      'assets/models/glass_${pane.type.name}_break_0${pane.pattern}.json',
    );
    final shards = (file['shards'] as List).cast<Map<String, dynamic>>();
    final (cos, sin) = (math.cos(pane.angle), math.sin(pane.angle));
    for (final part in parts) {
      final shard = shards[int.parse(part.name.substring(6))];
      final outline = (shard['outline'] as List).cast<List<dynamic>>();
      final centre = (shard['centre'] as List).cast<num>();
      final shift =
          away?.call(centre[0].toDouble(), centre[1].toDouble()) ??
          (x: 0.0, z: 0.0);
      final corners = _cornersOf(part);
      for (final corner in outline) {
        final [x, z] = [for (final c in corner) (c as num).toDouble()];
        final wantedX = x * cos - z * sin + shift.x;
        final wantedZ = x * sin + z * cos + shift.z;
        final gap = corners
            .map((c) => _length(c.x - wantedX, c.z - wantedZ))
            .reduce(math.min);
        expect(gap, lessThan(2e-4), reason: part.name);
      }
    }
  }

  group('iris panes', () {
    test('each blade slides smoothly to where the rules have it', () {
      for (final seed in [1, 2, 3]) {
        scene.restart();
        final sim = only(panes: [ObstacleRooms.iris(40)], seed: seed);
        final widths = <double>{};
        for (var i = 0; i < 170; i++) {
          step(sim);
          final now = sim.state.step;
          for (final alpha in [0.0, 0.4, 1.0]) {
            scene.draw(sim.state, alpha);
            final opening = _mix(_openingAt(now - 1), _openingAt(now), alpha);
            widths.add(opening);
            final angle = sim.state.panes.single.angle;
            final parts = blades();
            expect(parts, hasLength(8));
            for (final part in parts) {
              final blade = int.parse(part.name.substring(6));
              final place = placeOf(part);
              final way = _wayOf(blade, opening, angle);
              expect(place.x, closeTo(way.x, 1e-4), reason: '$now $blade');
              expect(place.z, closeTo(way.z, 1e-4), reason: '$now $blade');
              expect(place.y, closeTo(40, 1e-4));
              // The middle of blade k points to k x 45 + 22.5 degrees.
              final middle = _cornersOf(part)
                  .fold(Vector3.zero(), (sum, c) => sum + (c - place));
              final turned =
                  math.atan2(middle.z, middle.x) -
                  angle -
                  (blade * 45 + 22.5) * math.pi / 180;
              expect(math.cos(turned), greaterThan(0.99), reason: '$blade');
            }
          }
        }
        expect(widths, containsAll([0.0, 0.9]));
        expect(renderer.showing(models.pane(PaneType.iris)), isEmpty);
      }
    });

    test('all blades of a pane share one draw call', () {
      final sim = only(panes: [ObstacleRooms.iris(20), ObstacleRooms.iris(30)]);
      scene.draw(sim.state, 1);
      final units = [
        for (final unit in renderer.units)
          if ((unit..measure(seeThrough: true)).partCount == 8 &&
              unit.center.y < -19 &&
              unit.center.y > -31)
            unit,
      ];
      expect(units, hasLength(2));
    });

    test('broken, its shards stay as far out as the blades were', () {
      // Closed, moving and open.
      for (final from in [30, 58, 95]) {
        scene.restart();
        final sim = only(panes: [ObstacleRooms.iris(16)]);
        playTo(sim, from);
        throwAt(sim, 1.4, 16, 0.9);
        final pane = sim.state.panes.first;
        playUntil(sim, () => !pane.isWhole);
        final opening = _openingAt(sim.state.step);
        scene.draw(sim.state, 1);
        expect(blades(), isEmpty);
        ({double x, double z}) away(double x, double z) => _wayOf(
          (math.atan2(z, x) / (math.pi / 4)).floor() % 8,
          opening,
          pane.angle,
        );
        expect(flying(pane), isNotEmpty);
        expect(remains(), isNotEmpty);
        expectShards([...flying(pane), ...remains()], pane, away);
        // What is left has stopped.
        final before = [for (final part in remains()) part.matrix.clone()];
        playTo(sim, sim.state.step + 10);
        scene.draw(sim.state, 0.3);
        expect(remains().map((part) => part.matrix), before);
      }
    });

    test('there is no limit to how many are drawn', () {
      final state = FakeState();
      for (var i = 0; i < 20; i++) {
        state.panes.add(
          FakePane(id: i, depth: 5.0 + 2 * i, type: PaneType.iris),
        );
      }
      scene.draw(state, 1);
      expect(blades(), hasLength(160));
      state.panes.removeRange(0, 15);
      scene.draw(state, 1);
      expect(blades(), hasLength(40));
    });
  });

  group('the Heart pane', () {
    test('is where the rules have it and shows its layers', () {
      final sim = only(panes: [ObstacleRooms.heart(20)]);
      final pane = sim.state.panes.first;
      void expectHeart(Iterable<PlacedPart> parts, {bool sides = true}) {
        final depths = _depthsOf(parts);
        expect(depths.reduce(math.min), closeTo(20 - 0.12, 1e-4));
        // The whole file leaves out what is never seen.
        if (sides) {
          expect(depths.reduce(math.max), closeTo(20 + 0.12, 1e-4));
        }
      }

      playTo(sim, 20);
      scene.draw(sim.state, 1);
      expectHeart(renderer.showing(models.pane(PaneType.heart)), sides: false);
      final reaches = <double>[];
      for (var left = 4; left > 0; left--) {
        expect(pane.hitsLeft, left);
        scene.draw(sim.state, 1);
        // With the rim, one line for each hit that it still takes.
        final lines = heartLines();
        expect(lines, hasLength(left - 1));
        for (final line in lines) {
          expect(line.look, ObstacleLooks.thickLine);
          expect(placeOf(line).y, inInclusiveRange(20 - 0.16, 20 - 0.13));
        }
        if (left == 4) {
          for (final line in lines) {
            final corner = _cornersOf(line).first;
            reaches.add(_length(corner.x, corner.z));
          }
          expect(reaches[0], greaterThan(reaches[1] + 0.3));
          expect(reaches[1], greaterThan(reaches[2] + 0.3));
          expect(remains(), isEmpty);
        } else {
          // The inner ones go first, and all shards are in place.
          final corner = _cornersOf(lines.isEmpty ? remains().first : lines[0]);
          if (lines.isNotEmpty) {
            expect(_length(corner[0].x, corner[0].z), closeTo(reaches[0], 0.1));
          }
          expect(renderer.showing(models.pane(PaneType.heart)), isEmpty);
          expect(remains(), hasLength(models.shardCount(pane)));
          expectHeart(remains());
          expectShards(remains(), pane);
        }
        throwAt(sim, 0.3, 20, 0.2);
        playUntil(sim, () => pane.hitsLeft < left);
      }
      expect(pane.isWhole, isFalse);
      scene.draw(sim.state, 1);
      expect(heartLines(), isEmpty);
      expect(flying(pane), isNotEmpty);
      expect(remains(), isNotEmpty);
      expectHeart([...flying(pane), ...remains()]);
      expectShards([...flying(pane), ...remains()], pane);
    });

    test('a crash breaks all of it, however many hits were left', () {
      final sim = only(panes: [ObstacleRooms.heart(6)]);
      final pane = sim.state.panes.first;
      playUntil(sim, () => !pane.isWhole);
      scene.draw(sim.state, 1);
      expect(heartLines(), isEmpty);
      expect(remains(), isEmpty);
      playTo(sim, sim.state.step + 6);
      scene.draw(sim.state, 1);
      expect(flying(pane), hasLength(models.shardCount(pane)));
    });
  });

  group('linked panes', () {
    test('lines join the first to the last, and no other panes', () {
      for (final (count, gap) in [(2, 0.95), (3, 2.0), (4, 1.2), (4, 4.9)]) {
        scene.restart();
        final last = 20 + (count - 1) * gap;
        final sim = only(
          panes: [
            ...ObstacleRooms.linked(20, count: count, gap: gap),
            ...ObstacleRooms.linked(last + 3, count: 2, gap: 1, group: 1),
            ObstacleRooms.iris(last + 7),
          ],
        );
        scene.draw(sim.state, 1);
        final first = [
          for (final part in links())
            if (_depthsOf([part]).first < last + 1) part,
        ];
        final depths = _depthsOf(first);
        expect(depths.reduce(math.min), closeTo(20, 1e-4));
        expect(depths.reduce(math.max), closeTo(last, 1e-4));
        // No hole between the pieces.
        final pieces = [
          for (final part in first)
            (
              _depthsOf([part]).reduce(math.min),
              _depthsOf([part]).reduce(math.max),
            ),
        ]..sort((a, b) => a.$1.compareTo(b.$1));
        for (var i = 1; i < pieces.length; i++) {
          expect(pieces[i].$1, lessThanOrEqualTo(pieces[i - 1].$2 + 1e-4));
        }
        final rest = _depthsOf(links().where((part) => !first.contains(part)));
        expect(rest.reduce(math.min), closeTo(last + 3, 1e-4));
        expect(rest.reduce(math.max), closeTo(last + 4, 1e-4));
        for (final part in links()) {
          expect(part.look, ObstacleLooks.linkLine(_look(12)));
          for (final corner in _cornersOf(part)) {
            expect(_length(corner.x, corner.z), inInclusiveRange(2.7, 2.9));
          }
        }
      }
    });

    test('each pane has marks on its rim, and no other pane has', () {
      final sim = only(
        panes: [
          ...ObstacleRooms.linked(20, count: 2, gap: 1),
          ObstacleRooms.frosted(24),
          ...ObstacleRooms.linked(30, count: 4, gap: 9, group: 1),
        ],
      );
      void expectMarks(List<double> depths) {
        final parts = marks()
          ..sort((a, b) => placeOf(a).y.compareTo(placeOf(b).y));
        expect(parts, hasLength(depths.length));
        for (final (i, part) in parts.indexed) {
          // Just above the glass.
          expect(placeOf(part).y, inInclusiveRange(depths[i] - 0.1, depths[i]));
          expect(part.look, ObstacleLooks.linkLine(_look(12)));
          final covered = <int>{};
          for (final corner in _cornersOf(part)) {
            expect(_length(corner.x, corner.z), inInclusiveRange(2.5, 2.95));
            covered.add(
              (math.atan2(corner.z, corner.x) * 180 / math.pi / 5).round(),
            );
          }
          // Four pieces and no ring: most of the 72 parts of a circle are free.
          expect(covered, hasLength(inInclusiveRange(12, 24)));
        }
      }

      scene.draw(sim.state, 1);
      expectMarks([20, 21, 30, 39, 48, 57]);
      final state = FakeState();
      for (final (i, depth) in [50.0, 60.0, 70.0].indexed) {
        state.panes.add(_LinkedPane(id: i, depth: depth, link: 0));
      }
      scene.draw(state, 1);
      expect(marks(), hasLength(2), reason: 'one is beyond the fog');
    });

    test(
      'the marks and lines are gone in the step in which a group breaks',
      () {
        for (final crash in [false, true]) {
          scene.restart();
          final sim = only(
            panes: [
              ...ObstacleRooms.linked(12, count: 2, gap: 1),
              ...ObstacleRooms.linked(30, gap: 1, group: 1),
            ],
          );
          playTo(sim, 5);
          if (!crash) throwAt(sim, 0.4, 12, 0.3);
          final first = sim.state.panes.first;
          while (first.isWhole) {
            scene.draw(sim.state, 1);
            expect(marks(), hasLength(5));
            expect(links(), isNotEmpty);
            step(sim);
          }
          scene.draw(sim.state, 0);
          expect(
            marks().map((part) => placeOf(part).y),
            everyElement(greaterThan(29)),
          );
          expect(marks(), hasLength(3));
          expect(_depthsOf(links()).reduce(math.min), closeTo(30, 1e-4));
        }
      },
    );

    test('two pieces are enough for every group in a segment', () {
      const lengths = ObstacleModels.linkLineLengths;
      for (var i = 0; i + 1 < lengths.length; i++) {
        expect(lengths[i + 1], closeTo(2 * lengths[i], 1e-9));
      }
      expect(2 * lengths.last, greaterThan(balance.levels.mostSegmentDepth));
    });

    test('shatter together: no glass or line is left, and each shows shards '
        'where it was', () {
      final sim = only(
        panes: [
          ...ObstacleRooms.linked(16, count: 4, gap: 1.5),
          ObstacleRooms.frosted(30),
        ],
      );
      playTo(sim, 20);
      final group = sim.state.panes.take(4).toList();
      throwAt(sim, 0.4, 16, 0.3);
      playUntil(sim, () => !group.first.isWhole);
      scene.draw(sim.state, 1);
      expect(group.map((pane) => pane.isWhole), everyElement(isFalse));
      expect(renderer.showing(models.pane(PaneType.linked)), isEmpty);
      expect(renderer.showing(models.pane(PaneType.frosted)), hasLength(1));
      expect(links(), isEmpty);
      expect(marks(), isEmpty);
      expect(remains(), isEmpty);
      expect(scene.liveShards, inInclusiveRange(50, FlyingShards.capacity));
      for (final pane in group) {
        final shards = [
          for (final part in named('shard_'))
            if ((placeOf(part).y - pane.depth).abs() < 0.1) part,
        ];
        expect(shards, hasLength(greaterThan(11)), reason: '${pane.depth}');
        expectShards(shards, pane);
      }
      // The glints are those of the pane that was hit and the next one.
      expect(scene.liveGlints, Glints.capacity);
      expect(
        renderer.glints.map((part) => placeOf(part).y),
        everyElement(lessThan(17.6)),
      );
    });

    test('says once when there are too many', () {
      final reported = <String>[];
      final before = FlutterError.onError;
      FlutterError.onError = (details) =>
          reported.add(details.exceptionAsString());
      addTearDown(() => FlutterError.onError = before);
      final state = FakeState();
      void add(int group) {
        for (var i = 0; i < 2; i++) {
          state.panes.add(
            _LinkedPane(
              id: 2 * group + i,
              depth: 5 + 4.0 * group + 1.7 * i,
              link: 2 * group,
            ),
          );
        }
      }

      for (var group = 0; group < 12; group++) {
        add(group);
      }
      scene.draw(state, 1);
      expect(reported, isEmpty, reason: 'exactly full');
      expect(links(), hasLength(24));
      expect(marks(), hasLength(24));
      add(12);
      scene
        ..draw(state, 1)
        ..draw(state, 1);
      expect(reported, [contains('12 groups of linked panes')]);
    });
  });

  group('circling gems', () {
    test('move smoothly round the axis', () {
      final sim = only(
        gems: const [
          GemPlacement.circling(kind: GemKind.jade, x: 2, depth: 40, z: 1),
          GemPlacement(kind: GemKind.star, x: -1, depth: 30, z: 0.5),
        ],
      );
      final model = models.gem(GemKind.jade);
      final start = math.atan2(1, 2);
      for (var i = 0; i < 310; i++) {
        step(sim);
        for (final alpha in [0.0, 0.4, 1.0]) {
          scene.draw(sim.state, alpha);
          final [still, circling] = renderer.showing(model)
            ..sort((a, b) => placeOf(a).y.compareTo(placeOf(b).y));
          final angle =
              start + (sim.state.step - 1 + alpha) / 300 * 2 * math.pi;
          final place = placeOf(circling);
          expect(place.x, closeTo(_length(2, 1) * math.cos(angle), 5e-4));
          expect(place.z, closeTo(_length(2, 1) * math.sin(angle), 5e-4));
          expect(place.y, closeTo(40, 1e-4));
          expect(placeOf(still).x, closeTo(-1, 1e-6));
        }
      }
    });

    test('are gone when they are hit', () {
      final sim = only(
        gems: const [
          GemPlacement.circling(kind: GemKind.jade, x: 1, depth: 12, z: 0),
        ],
      );
      playTo(sim, 10);
      // Where it is when a ball gets there, about 24 steps later.
      const angle = 34 / 300 * 2 * math.pi;
      throwAt(sim, math.cos(angle), 12, math.sin(angle));
      final gem = sim.state.gems.first;
      playUntil(sim, () => gem.isBroken);
      scene.draw(sim.state, 0.5);
      expect(renderer.showing(models.gem(GemKind.jade)), isEmpty);
    });
  });

  group('wind', () {
    test('dust fills each zone from top to bottom and nothing else', () {
      final sim = only(
        winds: const [
          WindPlacement(depth: 10, height: 12, turn: 0.6),
          WindPlacement(depth: 22, height: 8, turn: 4),
          WindPlacement(depth: 50, height: 16, turn: 2),
        ],
      );
      scene.draw(sim.state, 1);
      final places = [
        for (final part in dust()) (depth: placeOf(part).y, part: part),
      ]..sort((a, b) => a.depth.compareTo(b.depth));
      for (final (:depth, :part) in places) {
        // It points the way that it blows here.
        final turn = depth < 22 ? 0.6 : (depth < 30 ? 4.0 : 2.0);
        final way = part.matrix.transformed3(Vector3(1, 0, 0));
        final from = part.matrix.transformed3(Vector3.zero());
        expect(way.x - from.x, closeTo(math.cos(turn), 1e-5));
        expect(way.z - from.z, closeTo(math.sin(turn), 1e-5));
        expect(_length(from.x, from.z), lessThan(3));
      }
      for (final (top, bottom) in [(10, 22), (22, 30), (50, 64)]) {
        final here = [
          for (final (:depth, part: _) in places)
            if (depth > top - 1e-4 && depth < bottom - 1e-4) depth,
        ];
        expect(here.first, lessThan(top + 0.6));
        expect(here.last, greaterThan(bottom - 0.6));
        expect(here, hasLength(closeTo(2 * (bottom - top), 1)));
      }
      expect(places, hasLength(68));
    });

    test('dust moves the way it blows, at any frame rate', () {
      final sim = only(
        winds: const [WindPlacement(depth: 20, height: 16, turn: 2.2)],
      );
      const turn = 2.2;
      final cos = math.cos(turn);
      final sin = math.sin(turn);
      Map<PlacedPart, Vector3>? before;
      var forward = 0;
      var back = 0;
      for (var i = 0; i < 90; i++) {
        step(sim);
        for (final alpha in [0.0, 0.5]) {
          scene.draw(sim.state, alpha);
          final now = {for (final part in dust()) part: placeOf(part)};
          expect(now, isNotEmpty);
          if (before != null) {
            for (final MapEntry(key: part, value: at) in now.entries) {
              final last = before[part];
              if (last == null) continue;
              final way = at - last;
              final along = way.x * cos + way.z * sin;
              if (along < 0) {
                // From the far side back to where the wind comes from.
                back++;
                continue;
              }
              forward++;
              expect(along, closeTo(4 / 120, 1e-3));
              expect(way.z * cos - way.x * sin, closeTo(0, 1e-4));
              expect(way.y, closeTo(0, 1e-5));
            }
          }
          before = now;
        }
      }
      expect(forward, greaterThan(4000));
      expect(back, inInclusiveRange(1, 100));
    });

    test('dust stays away from the camera and ends with the zone', () {
      final sim = only(
        winds: const [WindPlacement(depth: 2, height: 9, turn: 0)],
      );
      var seen = 0;
      while (sim.state.cameraDepth < 11) {
        step(sim);
        scene.draw(sim.state, 1);
        for (final part in dust()) {
          seen++;
          final ahead = placeOf(part).y - sim.state.cameraDepth;
          expect(ahead, greaterThan(1.5 - 1e-4));
          if (ahead < 2.9) expect(part.fade, lessThan(1));
          if (ahead > 3.1) expect(part.fade, 1);
        }
      }
      expect(seen, greaterThan(500));
      expect(dust(), isEmpty);
    });
  });

  /// Plays careless throws in the test room, and calls [onPicture] for each
  /// picture, 90 a second.
  void playLateRoom(
    int seed,
    void Function(GameSim sim, List<GameEvent> events) onPicture,
  ) {
    scene.restart();
    final sim = rooms.start(rooms.lateRoom(), seed: seed);
    final random = SeededRandom(seed);
    var happened = <GameEvent>[];
    var time = 0.0;
    var next = 20 + random.nextInt(60);
    while (sim.state.phase == RunPhase.playing && sim.state.cameraDepth < 120) {
      time += 60 / 90;
      while (time >= 1) {
        time--;
        if (sim.state.step == next) {
          next += 8 + random.nextInt(50);
          final ahead = sim.state.panes.where(
            (pane) => pane.isWhole && pane.depth > sim.state.cameraDepth + 2,
          );
          // Every fourth player only looks.
          if (ahead.isNotEmpty && seed % 4 != 0) {
            throwAt(
              sim,
              random.nextDouble() * 3 - 1.5,
              ahead.first.depth,
              random.nextDouble() * 3 - 1.5,
            );
          }
        }
        happened = [...happened, ...step(sim)];
      }
      scene.draw(sim.state, time);
      onPicture(sim, happened);
      happened = [];
    }
  }

  test('the camera crashes into just what the last picture had in its way', () {
    final camera = balance.physics.cameraRadius;
    final crashed = <PaneType, int>{};
    final passed = <PaneType, int>{};
    for (var seed = 1; seed <= 16; seed++) {
      final lastSeen = <int, (PaneType, double, double)>{};
      playLateRoom(seed, (sim, events) {
        final broken = {
          for (final event in events)
            if (event is PaneBroken && event.cause == BreakCause.crash)
              event.paneId,
        };
        for (final id in [...lastSeen.keys]) {
          final (type, depth, nearest) = lastSeen[id]!;
          if (depth > sim.state.cameraDepth) continue;
          lastSeen.remove(id);
          // Blades move up to 0.05 m in a step, and a picture is up to a step
          // and a half old.
          if ((nearest - camera).abs() < 0.12) continue;
          expect(
            broken.contains(id),
            nearest < camera,
            reason: 'seed $seed: $type $id was open up to $nearest m',
          );
          final count = nearest < camera ? crashed : passed;
          count[type] = (count[type] ?? 0) + 1;
        }
        for (final pane in sim.state.panes.take(1)) {
          if (pane.depth <= sim.state.cameraDepth ||
              pane.depth - renderer.cameraDepth > 0.4) {
            continue;
          }
          lastSeen[pane.id] = (
            pane.type,
            pane.depth,
            [
              for (final part in [
                ...renderer.showing(models.pane(pane.type)),
                ...blades(),
                ...remains(),
              ])
                if ((placeOf(part).y - pane.depth).abs() < 0.07)
                  _nearestToAxis(part),
            ].fold(double.infinity, math.min),
          );
        }
      });
    }
    // Each of them happened both ways.
    for (final type in [
      PaneType.frosted,
      PaneType.iris,
      PaneType.linked,
      PaneType.heart,
    ]) {
      expect(crashed[type] ?? 0, greaterThan(0), reason: '$type $crashed');
      expect(passed[type] ?? 0, greaterThan(0), reason: '$type $passed');
    }
  });

  List<Object> picture() => [
    for (final part in [...renderer.slots, ...renderer.batched])
      if (part.visible) ...[part.matrix.clone(), part.fade],
  ];

  test('a picture drawn again without a step is the same', () {
    // This is what a pause is: no steps and the same share of the next one.
    var pictures = 0;
    playLateRoom(3, (sim, _) {
      if (pictures++ % 20 != 0) return;
      scene.draw(sim.state, 0.6);
      final first = picture();
      scene.draw(sim.state, 0.6);
      expect(picture(), first);
    });
    expect(pictures, greaterThan(300));
  });

  test('a restart leaves nothing of the old run', () {
    final fresh = rooms.start(rooms.lateRoom());
    scene.draw(fresh.state, 0);
    final wanted = picture();
    playLateRoom(5, (_, _) {});
    expect(picture(), isNot(wanted));
    scene
      ..restart()
      ..draw(rooms.start(rooms.lateRoom()).state, 0);
    expect(picture(), wanted);
  });

  test('blades and gems stand still once the run has ended', () {
    final sim = only(
      panes: [ObstacleRooms.iris(75)],
      gems: const [
        GemPlacement.circling(kind: GemKind.jade, x: 1, depth: 78, z: 0),
      ],
    );
    // All balls go to the wall.
    while (sim.state.phase == RunPhase.playing) {
      if (sim.state.step % 8 == 0) {
        sim.throwBall(Aim(x: 1, depth: 0.05, z: 0));
      }
      step(sim);
    }
    List<Vector3> places() => [
      for (final part in [
        ...blades(),
        ...renderer.showing(models.gem(GemKind.jade)),
      ])
        placeOf(part),
    ];
    step(sim);
    scene.draw(sim.state, 0.1);
    final before = places();
    expect(before, hasLength(9));
    step(sim);
    scene.draw(sim.state, 0.7);
    expect(places(), before);
  });

  test('looks match the style file', () {
    final glass = _json('tools/assets/style.json')['glass'] as Map;
    for (final type in [
      PaneType.frosted,
      PaneType.iris,
      PaneType.linked,
      PaneType.heart,
    ]) {
      final entry = glass[type.name] as Map;
      final color = int.parse(
        (entry['colour'] as String).substring(1),
        radix: 16,
      );
      final alpha = ((entry['opacity'] as num) * 255).round();
      final look = ItemLooks.glass(type);
      expect(look.color, Color(alpha << 24 | color), reason: type.name);
      expect(look.edgeStrength, 1);
      expect(look.isFrosted, type == PaneType.frosted);
    }
    expect((glass['heart'] as Map)['layers'], balance.heartPaneHits);
    expect(ItemLooks.glass(PaneType.flat).isFrosted, isFalse);
  });
}

WorldLook _look(int world) => WorldLook.of(world: world, room: 1);

extension on WellModels {
  int shardCount(PaneState pane) =>
      brokenPane(pane.type, pane.pattern).partNames.length;
}

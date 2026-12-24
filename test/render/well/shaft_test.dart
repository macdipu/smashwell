// Which wall and prop goes where, with the real models and no GPU.
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flame_3d/core.dart' show Vector3;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/shaft.dart';
import 'package:smashwell/render/well/well_models.dart';

import 'watched_renderer.dart';

const _shaftRadius = 3.0;

/// Every corner of a part, in the scene.
List<Vector3> _corners(PlacedPart part) {
  final positions = part.shape.surface.positions;
  return [
    for (var i = 0; i < positions.length; i += 3)
      part.matrix.transformed3(
        Vector3(positions[i], positions[i + 1], positions[i + 2]),
      ),
  ];
}

/// How far a line from [from] along [way] gets before it meets [part].
double _distanceTo(PlacedPart part, Vector3 from, Vector3 way) {
  final corners = _corners(part);
  final indices = part.shape.surface.indices;
  var nearest = double.infinity;
  for (var i = 0; i < indices.length; i += 3) {
    final a = corners[indices[i]];
    final ab = corners[indices[i + 1]] - a;
    final ac = corners[indices[i + 2]] - a;
    final p = way.cross(ac);
    final size = ab.dot(p);
    if (size.abs() < 1e-9) continue;
    final to = from - a;
    final u = to.dot(p) / size;
    final q = to.cross(ab);
    final v = way.dot(q) / size;
    final distance = ac.dot(q) / size;
    if (u >= 0 && v >= 0 && u + v <= 1 && distance > 0) {
      nearest = math.min(nearest, distance);
    }
  }
  return nearest;
}

double _radius(Vector3 at) => math.sqrt(at.x * at.x + at.z * at.z);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const look = SceneLook(color: Color(0xFFFFFFFF), finish: SceneFinish.wall);
  late WatchedRenderer renderer;
  late WellModels models;
  late Shaft shaft;

  setUp(() async {
    renderer = WatchedRenderer();
    models = await WellModels.load(renderer);
    shaft = Shaft(renderer, models, look);
  });

  void drawAt(double camera) {
    renderer.placeCamera(depth: camera);
    shaft.draw(camera, look);
  }

  /// From the top down.
  List<SlotPart> walls() =>
      renderer.walls(models)
        ..sort((a, b) => placeOf(a).y.compareTo(placeOf(b).y));

  /// Everything on the screen, and exactly where.
  Set<String> picture() => {
    for (final part in [...renderer.walls(models), ...renderer.props(models)])
      '${part.shape.hashCode} ${part.matrix}',
  };

  test('a section differs from both neighbours, and every wall is used', () {
    final counts = List.filled(4, 0);
    for (var number = 0; number < 4000; number++) {
      final variant = Shaft.variantOf(number, 4);
      counts[variant]++;
      expect(Shaft.variantOf(number + 1, 4), isNot(variant));
    }
    expect(counts, everyElement(inInclusiveRange(800, 1200)));
  });

  test('sections turn only in ways that fit, and use all of them', () {
    for (final odd in [0, 1]) {
      expect({
        for (var number = odd; number < 200; number += 2)
          (Shaft.turnOf(number) * 180 / math.pi).round(),
      }, odd == 0 ? {0, 120, 240} : {60, 180, 300});
    }
  });

  test('most sections have one prop, of every kind and in every place', () {
    final seen = <Object>{};
    var count = 0;
    for (var number = 0; number < 1000; number++) {
      final choice = Shaft.propOf(number, props: 3, spots: 2);
      if (choice == null) continue;
      count++;
      seen.add(choice);
    }
    expect(count, inInclusiveRange(700, 800));
    expect(seen, hasLength(6));
    expect(Shaft.propOf(1, props: 3, spots: 0), isNull);
  });

  test('neighbours meet without a gap, also where the scene moves back', () {
    for (final camera in [0.0, 31.0, 990.0, 1001.0, 2996.0]) {
      drawAt(camera);
      final sections = walls();
      expect(sections, hasLength(Shaft.sections));
      for (var i = 1; i < sections.length; i++) {
        final joint = (placeOf(sections[i - 1]).y + placeOf(sections[i]).y) / 2;
        List<Vector3> end(SlotPart part) => [
          for (final corner in _corners(part))
            if ((corner.y + joint).abs() < 1e-3) corner,
        ];
        final (above, below) = (end(sections[i - 1]), end(sections[i]));
        expect(above.length, greaterThan(30));
        for (final (from, to) in [(above, below), (below, above)]) {
          for (final corner in from) {
            expect(
              to.map(corner.distanceTo).reduce(math.min),
              lessThan(2e-3),
              reason: 'joint $i below $camera m',
            );
          }
        }
      }
    }
  });

  test('every prop stands in a niche, behind the shaft radius', () {
    final kinds = <Object>{};
    for (var camera = 0.0; camera < 300; camera += 30) {
      drawAt(camera);
      for (final prop in renderer.props(models)) {
        kinds.add(prop.shape);
        final base = prop.matrix.getTranslation();
        final wall = walls().firstWhere(
          (part) => (part.matrix.getTranslation().y - base.y).abs() < 3,
        );
        for (final corner in _corners(prop)) {
          expect(_radius(corner), greaterThanOrEqualTo(_shaftRadius - 1e-3));
        }
        // On the floor of the niche.
        final floor = _distanceTo(
          wall,
          base + Vector3(0, 0.1, 0),
          Vector3(0, -1, 0),
        );
        expect(floor, closeTo(0.1, 0.03), reason: '${prop.name} at $base');
        // Blocks and joints are at most 0.17 m behind the shaft radius.
        final out = Vector3(base.x, 0, base.z)..normalize();
        final back = _distanceTo(wall, Vector3(0, base.y + 0.3, 0), out);
        expect(back, greaterThan(_shaftRadius + 0.3), reason: '$base');
        // Its front looks at the middle of the shaft.
        final front = prop.matrix.transformed3(Vector3(0, 0, 1)) - base;
        expect(front.dot(out).abs(), greaterThan(0.98));
      }
    }
    expect(kinds, hasLength(3));
  });

  test('looks the same however the camera got there', () {
    for (final camera in [7.0, 100.0, 1003.0]) {
      drawAt(camera);
      final jumped = picture();
      for (var depth = camera - 90; depth < camera; depth += 0.37) {
        if (depth >= 0) drawAt(depth);
      }
      drawAt(camera);
      expect(picture(), jumped);
      drawAt(0);
    }
  });

  test('walls and props take the look of a new world at once', () {
    drawAt(0);
    const other = SceneLook(color: Color(0xFF8A5A3C), finish: SceneFinish.wall);
    shaft.draw(0, other);
    final props = renderer.props(models);
    expect(props, isNotEmpty);
    for (final part in [...renderer.walls(models), ...props]) {
      expect(part.look, other);
    }
  });

  test('a prop is there for at least 30 m, at most one in a section', () {
    for (var camera = 0.0; camera < 200; camera += 1.7) {
      drawAt(camera);
      final sections = [
        for (final prop in renderer.props(models)) placeOf(prop).y ~/ 6,
      ];
      expect(sections.toSet(), hasLength(sections.length));
      expect(sections.toSet(), {
        for (
          var number = camera ~/ 6;
          number < camera ~/ 6 + Shaft.propSections;
          number++
        )
          if (Shaft.propOf(number, props: 3, spots: 2) != null) number,
      });
    }
  });
}

import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_space.dart';

void main() {
  test('depth goes down in the scene, measured from the origin depth', () {
    final space = SceneSpace();
    expect(space.yFromDepth(12), -12);
    space.originDepth = 1000;
    expect(space.yFromDepth(1012), -12);
  });

  test(
    'a part turns around its own origin and keeps its place in the file',
    () {
      final surface = Surface(
        vertices: [
          for (final p in [Vector3.zero(), Vector3(1, 0, 0), Vector3(0, 0, 1)])
            Vertex(position: p, texCoord: Vector2.zero()),
        ],
        indices: [0, 1, 2],
      );
      final part = PlacedPart(
        ModelShape(
          name: 'shard_0',
          surface: surface,
          restTransform: Matrix4.translationValues(3, 0, 0),
        ),
        SceneSpace(),
      );

      expect(part.matrix.getTranslation(), Vector3(3, 0, 0));

      part
        ..moveTo(x: 1, depth: 10, z: 2)
        ..turnTo(x: 1, y: 2, z: 3);
      final moved = part.matrix.getTranslation();
      expect(moved.x, closeTo(4, 1e-6));
      expect(moved.y, closeTo(-10, 1e-6));
      expect(moved.z, closeTo(2, 1e-6));

      part.turnTo(x: 0, y: 0, z: 1.5707963);
      final corner = part.matrix.transformed3(Vector3(1, 0, 0));
      expect(corner.x, closeTo(4, 1e-5));
      expect(corner.y, closeTo(-9, 1e-5));
    },
  );

  test("a shape's radius includes the scale and turn in its file", () {
    final surface = Surface(
      vertices: [
        for (final p in [Vector3(-1, 0, 0), Vector3(1, 0, 0), Vector3.zero()])
          Vertex(position: p, texCoord: Vector2.zero()),
      ],
      indices: [0, 1, 2],
    );
    double radius(Matrix4 transform) => ModelShape(
      name: 'x',
      surface: surface,
      restTransform: transform,
    ).radius;
    expect(radius(Matrix4.identity()), closeTo(1, 1e-6));
    expect(
      radius(
        Matrix4.translationValues(9, 9, 9)
          ..rotateY(1)
          ..scaleByDouble(4, 1, 1, 1),
      ),
      closeTo(4, 1e-5),
    );
  });
}

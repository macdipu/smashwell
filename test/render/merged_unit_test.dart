import 'dart:ui' show Color;

import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_batch.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/scene_space.dart';

PlacedPart _partWith(int vertexCount) => PlacedPart(
  ModelShape(
    name: 'x',
    restTransform: Matrix4.identity(),
    surface: Surface(
      vertices: [
        for (var i = 0; i < vertexCount; i++)
          Vertex(position: Vector3(i % 2, 0, i % 3), texCoord: Vector2.zero()),
      ],
      indices: [0, 1, 2],
    ),
  ),
  SceneSpace(),
);

void main() {
  test('a merged batch holds 65,535 vertices and refuses one more', () {
    const look = SceneLook(color: Color(0xFFFFFFFF));
    final half = _partWith(32768);
    final unit = MergedUnit([half, _partWith(32767)], look);
    expect(unit.surface.vertexCount, 65535);
    expect(() => MergedUnit([half, half], look), throwsStateError);
  });

  test('a merged batch refuses the gem finish', () {
    MergedUnit make(SceneFinish finish) => MergedUnit([
      _partWith(3),
    ], SceneLook(color: const Color(0xFFFFFFFF), finish: finish));
    for (final finish in SceneFinish.values) {
      if (finish == SceneFinish.gem) {
        expect(() => make(finish), throwsAssertionError);
      } else {
        expect(make(finish).look.finish, finish);
      }
    }
  });
}

// T004a: what flame_3d's GLB loader does with files exported by Blender.
// Run: flutter test tool_spikes/glb_parser_test.dart
import 'package:flame/flame.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/model.dart';
import 'package:flame_3d/parser.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => Flame.assets.prefix = 'tool_spikes/fixtures/');
  tearDown(() => Flame.assets.prefix = 'assets/');

  Map<String, ModelNode> byName(Model model) => {
    for (final node in model.nodes.values)
      if (node.name != null) node.name!: node,
  };

  test('loads indices, transforms, normals and colour with alpha', () async {
    final nodes = byName(await ModelParser.parse('pane.glb'));
    expect(nodes.keys, ['shard_0', 'shard_1', 'shard_2', 'shard_3']);

    final shard = nodes['shard_0']!;
    expect(shard.transform.getTranslation(), Vector3(-1, 0, 1));
    final surface = shard.mesh!.surfaces.single;
    expect(surface.vertexCount, 24);
    expect(surface.indexCount, 36);
    expect(surface.aabb.max.y, closeTo(0.025, 1e-6));

    final material = surface.material as SpatialMaterial;
    expect(material.albedoColor.a, closeTo(0.25, 1 / 255));
    expect(material.cullMode.name, 'none');
    expect(material.metallic, 0);
    expect(material.roughness, 0.5);
  });

  test('applies parent transforms', () async {
    final model = await ModelParser.parse('gem.glb');
    final gem = byName(model)['gem']!;
    final world = model.processNodes(AnimationState())[gem.nodeIndex]!;
    // Tip is (0, 1, 0) in the gem. Root: scale 2, quarter turn, up 2.
    final tip = world.combinedTransform.transformed3(Vector3(0, 1, 0));
    expect(tip.x, closeTo(0, 1e-5));
    expect(tip.y, closeTo(4, 1e-5));
    expect(tip.z, closeTo(-2, 1e-5));
    // Model.aabb leaves node transforms out, so do not cull with it.
    expect(model.aabb.max.y, closeTo(1, 1e-6));
  });

  test('loads an embedded PNG; a missing material becomes magenta', () async {
    final nodes = byName(await ModelParser.parse('textured.glb'));
    final textured =
        nodes['textured']!.mesh!.surfaces.single.material as SpatialMaterial;
    expect(textured.albedoTexture.width, 4);
    final plain =
        nodes['no_material']!.mesh!.surfaces.single.material as SpatialMaterial;
    expect(plain.albedoColor.toARGB32(), 0xFFFF00FF);
  });

  test('Draco compression fails to load', () async {
    Object? error;
    try {
      await ModelParser.parse('pane_draco.glb');
    } on Object catch (e) {
      error = e;
    }
    // The message is part of the evidence.
    // ignore: avoid_print
    print('Draco: $error');
    expect(error, isNotNull);
  });

  test('indices above 65,535 wrap without an error', () {
    final vertices = List.generate(
      65538,
      (i) => Vertex(
        position: Vector3(i.toDouble(), 0, 0),
        texCoord: Vector2.zero(),
        normal: Vector3(0, 1, 0),
      ),
    );
    final surface = Surface(vertices: vertices, indices: [0, 1, 65537]);
    expect(surface.indices, [0, 1, 1]);
  }, skip: false);
}

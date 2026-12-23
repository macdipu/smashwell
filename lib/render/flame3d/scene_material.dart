import 'dart:ui' show Color;

import 'package:flame_3d/core.dart';
import 'package:flame_3d/graphics.dart';
import 'package:flame_3d/resources.dart';

const _single = 'assets/shaders/scene.shaderbundle';
const _batch = 'assets/shaders/scene_batch.shaderbundle';

/// Our own material. flame_3d's SpatialMaterial always writes alpha 1, and its
/// UnlitMaterial has no light, so neither can draw glass.
///
/// Set the public fields before each draw; flame_3d copies them into the frame.
class SceneMaterial extends Material {
  SceneMaterial.single() : this._(_single, 'SceneInfo');

  SceneMaterial.batched() : this._(_batch, 'BatchInfo');

  SceneMaterial._(String asset, String vertexSlot)
    : super(
        vertexShader: VertexShader.fromAsset(asset, slots: [vertexSlot]),
        fragmentShader: FragmentShader.fromAsset(
          asset,
          slots: const ['SurfaceLook'],
        ),
      );

  /// The same limit as MAX_PARTS in scene_batch.vert.
  static const maxParts = 32;

  final Vector4 color = Vector4.all(1);
  final Vector4 edgeColor = Vector4.zero();

  /// The fourth value is [rim].
  final Vector4 fogColor = Vector4.zero();

  /// Whether every face is drawn in plain [edgeColor], for a gem's rim.
  // Only ever written, like the vectors around it.
  // ignore: avoid_setters_without_getters
  set rim(bool value) => fogColor.w = value ? 1 : 0;

  /// Camera position, then fog start.
  final Vector4 camera = Vector4.zero();

  /// Direction towards the light, then fog end.
  final Vector4 light = Vector4.zero();

  @override
  void apply(RenderContext context) {
    fragmentShader
      ..setVector4('SurfaceLook.color', color)
      ..setVector4('SurfaceLook.edge_color', edgeColor)
      ..setVector4('SurfaceLook.fog_color', fogColor)
      ..setVector4('SurfaceLook.camera', camera)
      ..setVector4('SurfaceLook.light', light);
  }
}

extension ColorVector on Vector4 {
  void setColor(Color color, double w) =>
      setValues(color.r, color.g, color.b, w);
}

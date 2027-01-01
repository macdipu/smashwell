import 'dart:ui' show Color;

import 'package:flame_3d/core.dart';
import 'package:flame_3d/graphics.dart';
import 'package:flame_3d/resources.dart';
import 'package:smashwell/render/scene_renderer.dart' show SceneFinish;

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

  /// The fourth value is the kind of surface: see [setFinish] and [setRim].
  final Vector4 fogColor = Vector4.zero();

  /// surface_color.glsl numbers the kinds in the same order.
  void setFinish(SceneFinish finish) => fogColor.w = finish.index.toDouble();

  /// Draws every face in plain [edgeColor], for a gem's rim. The alpha of
  /// [color] is its fade.
  void setRim() => fogColor.w = SceneFinish.values.length.toDouble();

  /// Camera position, then fog start.
  final Vector4 camera = Vector4.zero();

  /// Direction towards the light, then fog end.
  final Vector4 light = Vector4.zero();

  /// The shade of a wall, the colour that metal mirrors, the heart of a gem or
  /// halo and its size, or whether glass is frosted.
  final Vector4 detail = Vector4.zero();

  /// Of an open world: its third colour, and the light on things near a part
  /// that glows. The second colour is in [detail], with the share of the haze
  /// over the far ground, or -1.
  final Vector4 landThird = Vector4.zero();
  final Vector4 landReceived = Vector4.zero();

  /// Of the turned world: see the same names in surface_color.glsl.
  final Vector4 sun = Vector4.zero();
  final Vector4 sunlight = Vector4.zero();

  /// The last value of [shade] is the veil over all surroundings.
  final Vector4 shade = Vector4.zero();
  final Vector4 up = Vector4.zero();

  @override
  void apply(RenderContext context) {
    fragmentShader
      ..setVector4('SurfaceLook.color', color)
      ..setVector4('SurfaceLook.edge_color', edgeColor)
      ..setVector4('SurfaceLook.fog_color', fogColor)
      ..setVector4('SurfaceLook.camera', camera)
      ..setVector4('SurfaceLook.light', light)
      ..setVector4('SurfaceLook.detail', detail)
      ..setVector4('SurfaceLook.land_third', landThird)
      ..setVector4('SurfaceLook.land_received', landReceived)
      ..setVector4('SurfaceLook.sun', sun)
      ..setVector4('SurfaceLook.sunlight', sunlight)
      ..setVector4('SurfaceLook.shade', shade)
      ..setVector4('SurfaceLook.up', up);
  }
}

extension ColorVector on Vector4 {
  void setColor(Color color, double w) =>
      setValues(color.r, color.g, color.b, w);
}

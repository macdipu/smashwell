import 'dart:ui' show Color;

import 'package:flutter/widgets.dart' show Widget;

/// Draws the well. Nothing outside `lib/render/` may know which engine is
/// behind it, and no engine type appears in this file.
///
/// Positions are metres: [ScenePart.moveTo] takes depth, positive going down.
abstract interface class SceneRenderer {
  /// Loads shaders. Call once, before anything else.
  Future<void> initialize();

  Widget buildView();

  /// While true, the view keeps its last picture and costs nothing.
  bool get paused;
  set paused(bool value);

  /// Loads a GLB file. [assetPath] is the full asset key.
  Future<SceneModel> loadModel(String assetPath);

  /// Adds one copy of every part of [model], each with its own draw call.
  List<ScenePart> add(SceneModel model, SceneLook look);

  /// Adds parts that share draw calls, up to 32 parts in each. Parts in one
  /// call share one look and are drawn in a fixed order, so see-through or
  /// fading parts of the same call can hide each other where they overlap.
  List<ScenePart> addBatched(SceneModel model, SceneLook look, {int copies});

  void clear();

  void placeCamera({required double depth, double fieldOfView});

  void setFog({
    required Color color,
    required double start,
    required double end,
  });

  SceneStats get stats;
}

/// The loaded shapes of one file.
abstract interface class SceneModel {
  List<String> get partNames;

  int get triangleCount;
}

/// One shape on screen that moves by itself.
abstract interface class ScenePart {
  String get name;

  bool get visible;
  set visible(bool value);

  /// From 0 (gone) to 1. Multiplies the opacity of the look.
  double get fade;
  set fade(double value);

  /// Moves the part by this much from where the model file put it.
  void moveTo({required double x, required double depth, required double z});

  void turnTo({required double x, required double y, required double z});
}

/// Colour of a surface. Colours come from the style file, not the GLB, because
/// flame_3d rounds GLB colours to 8 bits before gamma, which spoils dark ones.
class SceneLook {
  const SceneLook({
    required this.color,
    this.edgeColor = const Color(0xFFFFFFFF),
    this.edgeStrength = 0,
  });

  /// See-through if its alpha is under 1.
  final Color color;

  final Color edgeColor;

  /// How strongly bevels and sides take [edgeColor], from 0 to 1. Only for
  /// glass, which lies flat in its file. Leave it at 0 for gems and the ball,
  /// or nearly all of their faces turn white.
  final double edgeStrength;

  bool get isSeeThrough => color.a < 1;
}

/// What the last frame drew.
class SceneStats {
  int drawCalls = 0;
  int parts = 0;
  int triangles = 0;
}

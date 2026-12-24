import 'dart:ui' show Color, Offset;

import 'package:flutter/widgets.dart' show Widget;
import 'package:smashwell/render/scene_mesh.dart';

/// Draws the well. Nothing outside `lib/render/` may know which engine is
/// behind it, and no engine type appears in this file.
///
/// Positions are metres: [ScenePart.moveTo] takes depth, positive going down.
abstract interface class SceneRenderer {
  /// Loads shaders. Call once, before anything else.
  Future<void> initialize();

  /// Draws every loaded model once where nobody sees it. The first use of a
  /// shader is slow, and would freeze the first run. Holds up the app while it
  /// works, and does nothing for models that were drawn this way before.
  void warmUp();

  /// Forgets what is still loading, so that the next try starts it again. For
  /// a load that does not answer.
  void abandonLoading();

  Widget buildView();

  /// While true, the view keeps its last picture and costs nothing.
  bool get paused;
  set paused(bool value);

  /// Loads a GLB file. [assetPath] is the full asset key. With [openEnds], the
  /// faces that lie flat on the top and bottom of each shape are left out, for
  /// sections that stand on each other.
  Future<SceneModel> loadModel(String assetPath, {bool openEnds});

  /// Makes sparks for glints: one thin dart of 8 triangles for each of
  /// [lengths], in metres. It lies flat and points to +x, with its thickest
  /// place at its origin. Give them [SceneFinish.spark].
  SceneModel sparks(List<double> lengths);

  /// A model of our own shape, such as one from an open kit. Give it
  /// [SceneFinish.land] or [SceneFinish.halo]. It is freed with the last thing
  /// that holds it.
  SceneModel mesh(SceneMesh mesh);

  /// Adds one copy of every part of [model], each with its own draw call.
  List<ScenePart> add(SceneModel model, SceneLook look);

  /// Adds parts that share draw calls, up to 32 parts in each. Parts in one
  /// call share one look and are drawn in a fixed order, so see-through or
  /// fading parts of the same call can hide each other where they overlap.
  List<ScenePart> addBatched(SceneModel model, SceneLook look, {int copies});

  /// Adds [count] hidden parts whose shape and look can change at any time,
  /// so one pool serves every kind of thing. They start out as [model] and
  /// [look]. Each has its own draw call.
  List<SceneSlot> addSlots(int count, SceneModel model, SceneLook look);

  /// Takes away [parts] for good. Give all parts of a call to [addBatched].
  void remove(Iterable<ScenePart> parts);

  void clear();

  void placeCamera({required double depth, double fieldOfView});

  /// Leans the camera away from straight down, in metres sideways for each
  /// metre down. Used for shaking. Stays until it is changed.
  void tiltCamera({required double x, required double z});

  /// What the camera sees at [point], in logical pixels from the top left
  /// corner of the view: metres sideways for each metre down. The view must be
  /// on the screen.
  ({double x, double z}) slopeAt(Offset point);

  /// Called when a picture could not be drawn, while painting. The error is
  /// already reported. This renderer may not draw again after that.
  abstract void Function()? onDrawFailed;

  void setFog({
    required Color color,
    required double start,
    required double end,
  });

  /// The colour of [light] on small things that glow, and on large areas.
  void setLight(SceneLight light, {required Color bright, required Color wide});

  /// How much clearer flat glass is than its look says, from 0 to 1. The dark
  /// of an open world needs it, or glass fills it with grey.
  void setGlassClearness(double clearness);

  SceneStats get stats;
}

/// The loaded shapes of one file.
abstract interface class SceneModel {
  List<String> get partNames;

  int get triangleCount;

  /// Where the file puts a part's own origin, which is what it turns around.
  ({double x, double z}) originOf(int part);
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

/// A part that can be reused for something else.
abstract interface class SceneSlot implements ScenePart {
  /// Draws one [part] of [model] from now on. Does not make it visible.
  void show(SceneModel model, SceneLook look, {int part = 0});
}

/// What a surface is made of, which decides how it catches the light.
enum SceneFinish {
  /// Dull, in its own colour. The fog reaches it late.
  matte,

  /// Darker with depth from the camera on, with a soft shine on edges that
  /// face it. Shows the shadow that is baked into the model. Never see-through.
  wall,

  /// Brighter and less clear at flat angles, with the reflection of a window.
  /// Its bevels and sides are bands of thick glass with a bright line. Only the
  /// side towards the camera is drawn.
  glass,

  /// Polished. Mirrors a bright sky and [SceneLook.mirrorColor].
  metal,

  /// Lit from inside, with facets that flash as they turn, and seen from
  /// further away than the rest. Not for parts that are batched.
  gem,

  /// Glows in [SceneLook.edgeColor] and is white in the middle. Only for
  /// [SceneRenderer.sparks].
  spark,

  /// Something in an open world, from a [SceneMesh] that chooses between three
  /// colours and [SceneLook.light]. It turns into the haze with distance. With
  /// [SceneLook.edgeStrength] over 0 it is the far ground instead: gone in the
  /// haze in the middle of the view, and this clear at its edges. Never
  /// see-through: [ScenePart.fade] turns it into haze.
  land,

  /// Soft light around something that glows, on a flat disc in the colour of
  /// [SceneLook.light]. It is only added to the picture and hides nothing. The
  /// shade of its mesh and the alpha of its look, which must be under 1, say
  /// how strong it is.
  halo,
}

/// The lights of an open world. Their colours are set for the whole picture,
/// see [SceneRenderer.setLight].
enum SceneLight {
  first,
  second,

  /// Around the opening of a gap pane.
  opening,
}

/// Colour of a surface. Colours come from the style file, not the GLB, because
/// flame_3d rounds GLB colours to 8 bits before gamma, which spoils dark ones.
class SceneLook {
  const SceneLook({
    required this.color,
    SceneFinish? finish,
    this.mirrorColor = const Color(0xFF808080),
    this.shadeColor = const Color(0xFF000000),
    this.edgeColor = const Color(0xFFFFFFFF),
    this.edgeStrength = 0,
    this.rimWidth = 0,
    this.light = SceneLight.first,
  }) : finish =
           finish ?? (edgeStrength > 0 ? SceneFinish.glass : SceneFinish.matte);

  /// See-through if its alpha is under 1.
  final Color color;

  /// Glass if it has bright edges, otherwise matte, unless it was given.
  final SceneFinish finish;

  /// The walls around a metal thing. Only for [SceneFinish.metal].
  final Color mirrorColor;

  /// Its colour where little light comes, for [SceneFinish.wall], or the second
  /// colour of [SceneFinish.land].
  final Color shadeColor;

  /// The edges of glass, the light on the edges of a wall, the glow of a spark
  /// the rim of a gem, or the third colour of [SceneFinish.land].
  final Color edgeColor;

  /// How strongly bevels and sides take [edgeColor], from 0 to 1. Only for
  /// glass, which lies flat in its file. Leave it at 0 for gems and the ball,
  /// or nearly all of their faces turn white.
  final double edgeStrength;

  /// Width in metres of an outline in [edgeColor] around the whole shape, for
  /// gems that are close to the colour of the wall. It costs one more draw
  /// call. Only for solid parts that are not batched.
  final double rimWidth;

  /// Which light an open world's thing glows in.
  final SceneLight light;

  bool get isSeeThrough => color.a < 1;
}

/// What the last frame drew.
class SceneStats {
  int drawCalls = 0;
  int parts = 0;
  int triangles = 0;
}

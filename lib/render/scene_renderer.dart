import 'dart:typed_data' show Uint8List;
import 'dart:ui' show Color, Offset;

import 'package:flutter/widgets.dart' show Widget;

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

  /// Reads GLB files of open worlds from their bytes. Nearly all of the work is
  /// done beside the app, so no frame waits for it. All shapes of a file become
  /// one part, with the paint of its corners. The renderer does not keep these
  /// models: they are gone when nobody holds them. Give them
  /// [SceneFinish.land], or [SceneFinish.scenery] for the turned world.
  Future<List<SceneModel>> readLand(List<Uint8List> files);

  /// Makes a surface that fills the picture behind everything else. Place it
  /// where the camera is and give it [SceneFinish.sky].
  SceneModel sky();

  /// The light and the haze on [SceneFinish.scenery] and [SceneFinish.sky]. The
  /// colour of the haze is that of the fog.
  void setDaylight(Daylight light);

  /// How much more haze lies over all surroundings, from 0 to 1. At 1 they are
  /// all haze, so one place can be changed for another there. Glass, gems,
  /// balls and obstacles do not get it.
  void setVeil(double share);

  /// Sends the shape of [model] to the GPU now instead of when it is first
  /// drawn. With more than one of [copies], what [addGroup] needs for that many
  /// goes there too. Throws if they are too large for one draw call.
  void upload(SceneModel model, {int copies = 1});

  /// Makes a level disc of soft light with this [radius]. Give it
  /// [SceneFinish.halo].
  SceneModel halo(double radius);

  /// Makes a small solid grain of 8 triangles that glows, [width] metres wide.
  /// Give it [SceneFinish.land].
  SceneModel grain(double width);

  /// Makes sparks for glints: one thin dart of 8 triangles for each of
  /// [lengths], in metres. It lies flat and points to +x, with its thickest
  /// place at its origin. Give them [SceneFinish.spark].
  SceneModel sparks(List<double> lengths);

  /// Makes [count] parts, each the same level star with a reach of 1 m around
  /// its origin, seen only from above. Give them [SceneFinish.spark].
  SceneModel stars(int count);

  /// Makes a thin flat ring that lies level around its origin and is seen only
  /// from above. It begins [radius] metres from there and is [width] wide.
  SceneModel ring({required double radius, required double width});

  /// Makes level pieces of such a ring, one around each of the [directions], in
  /// radians from +x towards +z. Each covers an angle of [span].
  SceneModel arcs({
    required double radius,
    required double width,
    required double span,
    required List<double> directions,
  });

  /// Makes glowing lines that run straight down from the depth where they are
  /// placed, [radius] metres from the axis in each of the [directions], in
  /// radians from +x towards +z. There is one part for each of [lengths], in
  /// metres, with all directions in it. They are seen only from the axis.
  SceneModel hangingLines(
    List<double> lengths, {
    required double radius,
    required double width,
    required List<double> directions,
  });

  /// Adds one copy of every part of [model], each with its own draw call.
  List<ScenePart> add(SceneModel model, SceneLook look);

  /// Adds parts that share draw calls, up to 32 parts in each. Parts in one
  /// call share one look and are drawn in a fixed order, so see-through or
  /// fading parts of the same call can hide each other where they overlap.
  List<ScenePart> addBatched(SceneModel model, SceneLook look, {int copies});

  /// Like [addBatched] with this many [copies], up to 32, in one draw call. Its
  /// look can change, and [remove] takes it away again.
  SceneGroup addGroup(SceneModel model, SceneLook look, {required int copies});

  /// Takes parts out of the scene, together with all that share their draw
  /// call.
  void remove(Iterable<ScenePart> parts);

  /// Adds [count] hidden parts whose shape and look can change at any time,
  /// so one pool serves every kind of thing. They start out as [model] and
  /// [look]. Each has its own draw call.
  List<SceneSlot> addSlots(int count, SceneModel model, SceneLook look);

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

  SceneStats get stats;
}

/// The loaded shapes of one file.
abstract interface class SceneModel {
  List<String> get partNames;

  int get triangleCount;

  /// How far from the axis the origin must be, so that nothing of it is nearer
  /// to the axis than [free] metres, if it stands in the direction +x from
  /// there and is turned by [turn] around +y.
  double standOff({required double turn, required double free});

  /// Where the file puts a part's own origin, which is what it turns around.
  /// Its `up` is in metres above the origin of the file. That is 0 for all
  /// shards of glass, but not for the pieces of a gem.
  ({double x, double up, double z}) originOf(int part);

  /// How high above its origin it reaches, and how far from the upright line
  /// through its origin.
  ({double height, double radius}) get reach;

  /// How high its surface is at a place, seen from above, or null beside it.
  double? heightAt(double x, double z);
}

/// One shape on screen that moves by itself.
abstract interface class ScenePart {
  String get name;

  bool get visible;
  set visible(bool value);

  /// From 0 (gone) to 1. Multiplies the opacity of the look.
  double get fade;
  set fade(double value);

  /// How large it is around its own origin. 1 is the size in the model.
  double get size;
  set size(double value);

  /// Moves the part by this much from where the model file put it.
  void moveTo({required double x, required double depth, required double z});

  void turnTo({required double x, required double y, required double z});

  /// Makes the part stand in the turned world, where the flight goes down by
  /// this angle in radians below the horizon: y of its file is up in that land
  /// and -z is ahead. [turnTo] then turns it before it is leaned. Null, as at
  /// the start, for things of the play zone: y of their file is against the
  /// flight.
  double? get slope;
  set slope(double? value);
}

/// A part that can be reused for something else.
abstract interface class SceneSlot implements ScenePart {
  /// Draws one [part] of [model] from now on. Does not make it visible.
  void show(SceneModel model, SceneLook look, {int part = 0});
}

/// Parts that share one draw call and one look.
abstract interface class SceneGroup {
  List<ScenePart> get parts;
  SceneLook get look;
  set look(SceneLook value);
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
  /// [SceneRenderer.sparks] and [SceneRenderer.stars].
  spark,

  /// The ground and the things around an open world. Each corner of the model
  /// says which colour of [SceneLook.land] it has, how much shadow and how much
  /// light. The haze reaches it before other things.
  land,

  /// Soft light that is added to what is behind it. Its strength is the fade of
  /// the part. Only for [SceneRenderer.halo].
  halo,

  /// The ground and the things of the turned world, in the light of
  /// [SceneRenderer.setDaylight]. Its corners say the same as those of [land],
  /// but no light of glowing things falls on it.
  scenery,

  /// Goes from the colour of the fog at the horizon through the third and the
  /// second of [SceneLook.land] to [SceneLook.color] high up. Only for
  /// [SceneRenderer.sky].
  sky,

  /// Glass that stands out by day. Around the pane go the two lines of
  /// [SceneLook.rim], a bright one in [SceneLook.edgeColor] and a dark one in
  /// [SceneLook.shadeColor]. The sides of holes and cracks are bright. For
  /// panes in their place, whole or not.
  rimmedGlass,

  /// Polished, with a bright sky in [SceneLook.color] above a sharp line and
  /// [SceneLook.shadeColor] below it and around the edge.
  steel,

  /// A dull middle in [SceneLook.color] with a thick ring in
  /// [SceneLook.shadeColor] around it.
  pearl,
}

/// The light of the turned world. See "The turned world" in
/// `docs/architecture.md`.
class Daylight {
  const Daylight({
    required this.slope,
    required this.sunHeight,
    required this.sunTurn,
    required this.sunlight,
    required this.shade,
    required this.hazeEnd,
    required this.calm,
  });

  /// How far the flight goes down below the horizon, in radians.
  final double slope;

  /// How high the sun is above the horizon, and how far to the right of the
  /// way ahead, in radians.
  final double sunHeight;
  final double sunTurn;

  /// What the sun adds to the colour of a face that it shines straight on, and
  /// the light on faces that it does not reach. Together they should be white.
  final Color sunlight;
  final Color shade;

  /// All is haze from this many metres on.
  final double hazeEnd;

  /// How much more haze the middle of the picture gets, from 0 to 1.
  final double calm;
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
    this.rimOnly = false,
    this.rim,
    this.isFrosted = false,
    this.haloRing = 0,
    this.nearSideOnly = false,
    this.land,
  }) : finish =
           finish ?? (edgeStrength > 0 ? SceneFinish.glass : SceneFinish.matte);

  /// See-through if its alpha is under 1.
  final Color color;

  /// Glass if it has bright edges, otherwise matte, unless it was given.
  final SceneFinish finish;

  /// The walls around a metal thing. Only for [SceneFinish.metal].
  final Color mirrorColor;

  /// Its colour where little light comes, or its dark tone. Only for
  /// [SceneFinish.wall], [SceneFinish.rimmedGlass], [SceneFinish.steel] and
  /// [SceneFinish.pearl].
  final Color shadeColor;

  /// The edges of glass, the light on the edges of a wall, the glow of a spark
  /// or the rim of a gem.
  final Color edgeColor;

  /// How strongly bevels and sides take [edgeColor], from 0 to 1. Only for
  /// glass, which lies flat in its file. Leave it at 0 for gems and the ball,
  /// or nearly all of their faces turn white.
  final double edgeStrength;

  /// Width in metres of an outline in [edgeColor] around the whole shape, for
  /// gems that are close to the colour of the wall. It costs one more draw
  /// call. Only for solid parts that are not batched.
  final double rimWidth;

  /// Draws the rim and not the shape, for one draw call. Such a rim can fade.
  /// The rim of anything else is gone as soon as the thing starts to fade.
  final bool rimOnly;

  /// The lines around a pane. Only for [SceneFinish.rimmedGlass], and needed
  /// there.
  final RimLines? rim;

  /// Glass that is as hard to see through from afar as from close by. Other
  /// glass gets clearer with depth. Only for [SceneFinish.glass] and
  /// [SceneFinish.rimmedGlass].
  final bool isFrosted;

  /// Where a halo is brightest: 0 in its middle, or a ring at this share of its
  /// radius. Only for [SceneFinish.halo].
  final double haloRing;

  /// While it fades, a matte thing shows its far side too, for one more draw
  /// call. A ball does not need that. Of the other finishes only
  /// [SceneFinish.wall] and [SceneFinish.land] show their far side.
  final bool nearSideOnly;

  /// The other colours of [SceneFinish.land], [SceneFinish.scenery] and
  /// [SceneFinish.sky]. [color] is the first.
  final LandColours? land;

  bool get isSeeThrough => color.a < 1;
}

/// The two lines around a round pane, in metres: the dark one at its outer
/// edge, [radius] from its middle, and the bright one inside that.
class RimLines {
  const RimLines({
    required this.radius,
    required this.darkWidth,
    required this.brightWidth,
  });

  final double radius;
  final double darkWidth;
  final double brightWidth;
}

/// What the corners of an open world's models can choose from. See "Kits of
/// open worlds" in `docs/architecture.md`.
class LandColours {
  const LandColours({
    required this.second,
    required this.third,
    required this.glow,
    required this.received,
    this.hazeShare,
  });

  final Color second;
  final Color third;

  /// Of the parts that glow. They have no shade, and half of the haze.
  final Color glow;

  /// The light that falls on things near a part that glows.
  final Color received;

  /// How much haze lies over the far ground, from 0 to 1. Null for things that
  /// get more of it with their distance. For [SceneFinish.scenery] it is that
  /// over the highest parts of a backdrop.
  final double? hazeShare;
}

/// What the last frame drew.
class SceneStats {
  int drawCalls = 0;
  int parts = 0;
  int triangles = 0;
}

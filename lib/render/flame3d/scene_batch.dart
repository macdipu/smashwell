import 'dart:math' as math;
import 'dart:ui' show Canvas;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/graphics.dart';
import 'package:flame_3d/resources.dart';
import 'package:smashwell/render/flame3d/raw_surface.dart';
import 'package:smashwell/render/flame3d/scene_material.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';

/// Everything sent to the GPU in one or two draw calls.
sealed class DrawUnit {
  SceneLook get look;

  /// Whether the unit can never be in the solid pass.
  bool get alwaysSeeThrough => look.isSeeThrough;

  /// The middle of the parts counted by the last [measure].
  final Vector3 center = Vector3.zero();

  /// How many parts the last [measure] counted.
  int partCount = 0;

  Surface get surface;
  double get radius;

  /// Counts the parts that belong in the solid or the see-through pass.
  void measure({required bool seeThrough});

  /// Whether [part] is drawn in this pass. A solid part that is fading out is
  /// see-through for as long as it fades.
  bool draws(PlacedPart part, {required bool seeThrough}) {
    if (!part.visible) return false;
    final opacity = look.color.a * part.fade;
    return opacity > 0 && (opacity < 1) == seeThrough;
  }
}

/// A unit's place in one pass. Kept between frames.
class _Entry {
  _Entry(this.unit);

  final DrawUnit unit;
  double distance = 0;
}

class SingleUnit extends DrawUnit {
  SingleUnit(this.part, this.look);

  final PlacedPart part;

  @override
  final SceneLook look;

  @override
  Surface get surface => part.shape.surface;

  @override
  double get radius => part.shape.radius * part.size;

  @override
  void measure({required bool seeThrough}) {
    partCount = draws(part, seeThrough: seeThrough) ? 1 : 0;
    if (partCount > 0) part.writeCenter(center);
  }
}

/// A part that can change its shape and look between frames.
class SlotUnit extends SingleUnit {
  SlotUnit(SlotPart part) : _slot = part, super(part, part.look);

  final SlotPart _slot;

  @override
  SceneLook get look => _slot.look;

  @override
  bool get alwaysSeeThrough => false;
}

/// Up to [SceneMaterial.maxParts] parts merged into one surface.
class MergedUnit extends DrawUnit implements SceneGroup {
  /// Give [surface] if [merge] was already called for the same shapes.
  MergedUnit(this.parts, this.look, {Surface? surface})
    : surface = surface ?? merge(parts),
      assert(parts.length <= SceneMaterial.maxParts, 'too many parts'),
      assert(
        look.finish != SceneFinish.gem,
        'the glow of a gem needs the middle of each part',
      );

  @override
  final List<PlacedPart> parts;

  @override
  SceneLook look;

  @override
  final Surface surface;

  final Vector3 _partCenter = Vector3.zero();

  // Merged parts can spread out, so they are never skipped as off screen.
  @override
  double get radius => double.infinity;

  @override
  void measure({required bool seeThrough}) {
    center.setZero();
    partCount = 0;
    for (final part in parts) {
      if (!draws(part, seeThrough: seeThrough)) continue;
      part.writeCenter(_partCenter);
      center.add(_partCenter);
      partCount++;
    }
    if (partCount > 0) center.scale(1 / partCount);
  }

  static Surface merge(List<PlacedPart> parts) {
    final raw = [
      for (final part in parts)
        if (part.shape.surface case final RawSurface surface) surface,
    ];
    if (raw.isNotEmpty) {
      assert(raw.length == parts.length, 'no mix of both kinds');
      return RawSurface.merge(raw);
    }
    final vertices = <Vertex>[];
    final indices = <int>[];
    for (final (number, part) in parts.indexed) {
      final surface = part.shape.surface;
      final first = vertices.length;
      final positions = surface.positions;
      for (var i = 0; i < positions.length; i += 3) {
        vertices.add(
          Vertex(
            position: Vector3(positions[i], positions[i + 1], positions[i + 2]),
            texCoord: Vector2.zero(),
            color: ModelShape.shadeAsColor(part.shape.shades?[i ~/ 3] ?? 1),
            joints: Vector4(number.toDouble(), 0, 0, 0),
          ),
        );
      }
      for (final index in surface.indices) {
        indices.add(first + index);
      }
    }
    if (vertices.length > 65535) {
      throw StateError('A merged batch may hold at most 65,535 vertices');
    }
    // Surface keeps no public normals, so it works them out again here. Flat
    // faces come out the same, because Blender splits their vertices.
    return Surface(vertices: vertices, indices: indices);
  }
}

/// Draws all units itself, in a safe order. flame_3d would mix solid and
/// see-through objects in one far-to-near list, and depth writing cannot be
/// changed for a single object, so walls behind glass could vanish.
class SceneBatch extends Object3D {
  // Units with a solid look are in both lists, because a fading part moves to
  // the see-through pass.
  final List<_Entry> _solid = [];
  final List<_Entry> _seeThrough = [];
  final SceneStats stats = SceneStats();

  // Made on first use, because shaders must be loaded first. Shared by every
  // batch, because the first use of each is slow. All their values are set
  // again before each draw.
  static final SceneMaterial _single = SceneMaterial.single();
  static final SceneMaterial _merged = SceneMaterial.batched();

  final Matrix4 _viewProjection = Matrix4.zero();
  final Vector4 _fade = Vector4.zero();
  final Matrix4 _outline = Matrix4.zero();
  final Vector3 _heart = Vector3.zero();
  final Vector3 _middle = Vector3.zero();
  static final Matrix4 _hidden = Matrix4.zero();

  // Kept, because building the names in every frame makes a lot of garbage.
  static final List<String> _modelKeys = [
    for (var i = 0; i < SceneMaterial.maxParts; i++) 'BatchInfo.models[$i]',
  ];
  static final List<String> _fadeKeys = [
    for (var i = 0; i < SceneMaterial.maxParts; i++) 'BatchInfo.fades[$i]',
  ];

  final Vector4 fogColor = Vector4.zero();
  double fogStart = double.maxFinite;
  double fogEnd = double.maxFinite;
  final Vector3 lightDirection = Vector3(0.3, 0.9, 0.3)..normalize();

  void addUnit(DrawUnit unit) {
    if (!unit.alwaysSeeThrough) _solid.add(_Entry(unit));
    _seeThrough.add(_Entry(unit));
  }

  /// Every unit once.
  Iterable<DrawUnit> get units => _seeThrough.map((entry) => entry.unit);

  void removeUnits(bool Function(DrawUnit unit) test) {
    _solid.removeWhere((entry) => test(entry.unit));
    _seeThrough.removeWhere((entry) => test(entry.unit));
  }

  void clearUnits() {
    _solid.clear();
    _seeThrough.clear();
  }

  // Skips the check on this object's own box: units are checked one by one.
  @override
  void renderTree(Canvas canvas) {
    world.context.submitDraw(this, worldTransformMatrix);
  }

  @override
  void draw(covariant RenderContext3D context) {
    stats
      ..drawCalls = 0
      ..parts = 0
      ..triangles = 0;
    _viewProjection
      ..setFrom(context.projection)
      ..multiply(context.view);
    _prepare(_single, context);
    _prepare(_merged, context);
    _single.vertexShader.setMatrix4(
      'SceneInfo.view_projection',
      _viewProjection,
    );
    _merged.vertexShader.setMatrix4(
      'BatchInfo.view_projection',
      _viewProjection,
    );

    // Near to far, so hidden pixels are skipped.
    _measure(_solid, context.cameraPosition, seeThrough: false);
    _solid.sort((a, b) => a.distance.compareTo(b.distance));
    for (final entry in _solid) {
      if (!entry.unit.look.rimOnly) {
        _drawUnit(context, entry.unit, CullMode.backFace, seeThrough: false);
      }
      _drawRim(context, entry.unit);
    }
    // Far to near, and the far side of each shape before its near side.
    _measure(_seeThrough, context.cameraPosition, seeThrough: true);
    _seeThrough.sort((a, b) => b.distance.compareTo(a.distance));
    for (final entry in _seeThrough) {
      if (entry.unit.look.rimOnly) {
        _drawRim(context, entry.unit);
        continue;
      }
      if (!_nearSideOnly(entry.unit.look)) {
        _drawUnit(context, entry.unit, CullMode.frontFace, seeThrough: true);
      }
      _drawUnit(context, entry.unit, CullMode.backFace, seeThrough: true);
    }
  }

  /// Glass shows only its near side. The far side would hide more of what is
  /// behind it, and draw every pixel twice. A ball coming into view must not
  /// show two reflections, and sparks and halos have no far side to see. The
  /// pieces of a gem would cost twice the draw calls for a side that they hide.
  static bool _nearSideOnly(SceneLook look) =>
      look.nearSideOnly ||
      look.finish == SceneFinish.glass ||
      look.finish == SceneFinish.rimmedGlass ||
      look.finish == SceneFinish.steel ||
      look.finish == SceneFinish.pearl ||
      look.finish == SceneFinish.gem ||
      look.finish == SceneFinish.metal ||
      look.finish == SceneFinish.halo ||
      look.finish == SceneFinish.scenery ||
      look.finish == SceneFinish.sky ||
      look.finish == SceneFinish.spark;

  /// Up in the turned world, towards its sun, and its light.
  final Vector3 landUp = Vector3.zero();
  final Vector4 sun = Vector4.zero();
  final Vector4 sunlight = Vector4.zero();

  /// Its last value is the veil over all surroundings.
  final Vector4 shade = Vector4.zero();

  void _prepare(SceneMaterial material, RenderContext3D context) {
    // Reading `resource` loads the shader, which must come before uniforms.
    material.resource;
    final camera = context.cameraPosition;
    material
      ..fogColor.setFrom(fogColor)
      ..sun.setFrom(sun)
      ..sunlight.setFrom(sunlight)
      ..shade.setFrom(shade)
      ..up.setValues(landUp.x, landUp.y, landUp.z, -1)
      ..camera.setValues(camera.x, camera.y, camera.z, fogStart)
      ..light.setValues(
        lightDirection.x,
        lightDirection.y,
        lightDirection.z,
        fogEnd,
      );
  }

  void _measure(
    List<_Entry> entries,
    Vector3 camera, {
    required bool seeThrough,
  }) {
    for (final entry in entries) {
      final unit = entry.unit..measure(seeThrough: seeThrough);
      // A halo is wide and lies beside the axis. By the way to its middle it
      // would be drawn before glass that is below it, and then hide that,
      // because it writes depth. So only its height counts.
      entry.distance = unit.look.finish == SceneFinish.halo
          ? (unit.center.y - camera.y) * (unit.center.y - camera.y)
          : unit.center.distanceToSquared(camera);
    }
  }

  /// Uses what [_measure] just worked out for the same pass.
  void _drawUnit(
    RenderContext3D context,
    DrawUnit unit,
    CullMode cull, {
    required bool seeThrough,
  }) {
    if (unit.partCount == 0 || _isOffScreen(unit)) return;

    final SceneMaterial material;
    switch (unit) {
      case SingleUnit(:final part):
        material = _single;
        material.vertexShader.setMatrix4('SceneInfo.model', part.matrix);
        material.color.setColor(unit.look.color, unit.look.color.a * part.fade);
      case MergedUnit(parts: final list):
        material = _merged;
        // Near faces that come right after far ones have the same places.
        final placed =
            seeThrough &&
            cull == CullMode.backFace &&
            !_nearSideOnly(unit.look);
        if (!placed) {
          var last = 0;
          for (var i = 0; i < list.length; i++) {
            // Parts of the other pass shrink to nothing here.
            final drawn = unit.draws(list[i], seeThrough: seeThrough);
            if (drawn) last = i;
            _fade.x = drawn ? list[i].fade : 0;
            material.vertexShader
              ..setMatrix4(_modelKeys[i], drawn ? list[i].matrix : _hidden)
              ..setVector4(_fadeKeys[i], _fade);
          }
          // Hidden parts at the end cost nothing.
          if (unit.surface case final RawSurface joined) {
            joined.showParts(last + 1);
          }
        }
        material.color.setColor(unit.look.color, unit.look.color.a);
    }
    material
      ..edgeColor.setColor(unit.look.edgeColor, unit.look.edgeStrength)
      ..setFinish(unit.look.finish)
      ..cullMode = cull;
    switch (unit.look.finish) {
      case SceneFinish.metal:
        material.detail.setColor(unit.look.mirrorColor, 0);
      case SceneFinish.gem:
        // Never merged, see [MergedUnit].
        final part = (unit as SingleUnit).part..writeHeart(_heart);
        final reach = part.shape.glowReach;
        material.detail.setValues(
          _heart.x,
          _heart.y,
          _heart.z,
          1 / (reach * reach),
        );
      case SceneFinish.wall:
        material.detail.setColor(unit.look.shadeColor, 0);
      case SceneFinish.glass:
        material.detail.setValues(unit.look.isFrosted ? 1 : 0, 0, 0, 0);
      case SceneFinish.land:
        final land = unit.look.land!;
        material
          ..detail.setColor(land.second, land.hazeShare ?? -1)
          ..edgeColor.setColor(land.glow, 0)
          ..landThird.setColor(land.third, 0)
          ..landReceived.setColor(land.received, 0);
      case SceneFinish.halo:
        final middle = unit.center;
        material
          ..edgeColor.w = unit.look.haloRing
          // Its shape is a little wider than the disc, to hold all of it.
          ..detail.setValues(
            middle.x,
            middle.y,
            middle.z,
            ModelShape.haloReach / unit.radius,
          );
      case SceneFinish.scenery:
        final land = unit.look.land!;
        material
          ..detail.setColor(land.second, 0)
          ..edgeColor.setColor(land.glow, 0)
          ..landThird.setColor(land.third, 0)
          ..up.w = land.hazeShare ?? -1;
      case SceneFinish.sky:
        final land = unit.look.land!;
        material
          ..detail.setColor(land.second, 0)
          ..landThird.setColor(land.third, 0);
      case SceneFinish.rimmedGlass:
        final rim = unit.look.rim!;
        _firstDrawn(unit, seeThrough: seeThrough).writeMiddle(_middle);
        material
          ..edgeColor.w = rim.radius
          ..detail.setColor(unit.look.shadeColor, unit.look.isFrosted ? 1 : 0)
          ..landThird.setValues(
            rim.darkWidth,
            rim.brightWidth,
            _middle.x,
            _middle.z,
          );
      case SceneFinish.steel || SceneFinish.pearl:
        material.detail.setColor(unit.look.shadeColor, 0);
      case SceneFinish.matte || SceneFinish.spark:
    }
    _send(context, material, unit.surface);
    if (cull == CullMode.backFace) stats.parts += unit.partCount;
  }

  /// All shards of a pane in their place have the same middle of the file.
  static PlacedPart _firstDrawn(DrawUnit unit, {required bool seeThrough}) =>
      switch (unit) {
        SingleUnit(:final part) => part,
        MergedUnit(:final parts) => parts.firstWhere(
          (part) => unit.draws(part, seeThrough: seeThrough),
        ),
      };

  /// Draws the inside of a slightly larger copy of a solid shape, in plain
  /// edge colour. The shape itself hides all of it but a rim.
  void _drawRim(RenderContext3D context, DrawUnit unit) {
    final width = unit.look.rimWidth;
    if (width <= 0 || unit is! SingleUnit) return;
    if (unit.partCount == 0 || _isOffScreen(unit)) return;
    final grow = 1 + width / unit.radius;
    // Grows around the middle of the shape, which may not be its origin.
    _outline.setFrom(unit.part.matrix);
    final m = _outline.storage;
    final middle = unit.center.storage;
    for (var axis = 0; axis < 3; axis++) {
      m[axis] *= grow;
      m[4 + axis] *= grow;
      m[8 + axis] *= grow;
      m[12 + axis] = middle[axis] + (m[12 + axis] - middle[axis]) * grow;
    }
    _single.vertexShader.setMatrix4('SceneInfo.model', _outline);
    _single
      ..color.setColor(unit.look.color, unit.part.fade)
      ..edgeColor.setColor(unit.look.edgeColor, 0)
      ..setRim()
      ..cullMode = CullMode.frontFace;
    _send(context, _single, unit.surface);
  }

  void _send(RenderContext3D context, SceneMaterial material, Surface surface) {
    context.device.clearBindings();
    context.applyMaterial(material);
    context.device.bindGeometry(surface);
    stats
      ..drawCalls += 1
      ..triangles += surface.indexCount ~/ 3;
  }

  bool _isOffScreen(DrawUnit unit) {
    if (unit.radius == double.infinity) return false;
    // Clip-space test against the sides of the view and the camera itself.
    final m = _viewProjection.storage;
    final c = unit.center;
    final x = m[0] * c.x + m[4] * c.y + m[8] * c.z + m[12];
    final y = m[1] * c.x + m[5] * c.y + m[9] * c.z + m[13];
    final w = m[3] * c.x + m[7] * c.y + m[11] * c.z + m[15];
    // How far the edge of a ball of this radius can reach in clip space.
    final slackX = unit.radius * (1 + _length(m[0], m[4], m[8]));
    final slackY = unit.radius * (1 + _length(m[1], m[5], m[9]));
    return w < -unit.radius || x.abs() > w + slackX || y.abs() > w + slackY;
  }

  static double _length(double x, double y, double z) =>
      math.sqrt(x * x + y * y + z * z);
}

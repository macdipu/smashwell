import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show BlendMode, Canvas, Color, Offset, Size;

import 'package:flame/flame.dart';
import 'package:flame/game.dart' show GameWidget;
import 'package:flame_3d/camera.dart';
import 'package:flame_3d/game.dart';
import 'package:flame_3d/graphics.dart';
import 'package:flame_3d/model.dart';
import 'package:flame_3d/resources.dart' show Surface;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Builder, MediaQuery, Widget;
import 'package:smashwell/render/flame3d/land_reader.dart';
import 'package:smashwell/render/flame3d/scene_batch.dart';
import 'package:smashwell/render/flame3d/scene_material.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/flame3d/shaded_model.dart';
import 'package:smashwell/render/flame3d/smooth_backend.dart';
import 'package:smashwell/render/flame3d/well_camera.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/scene_space.dart';

/// [SceneRenderer] on top of flame_3d 0.3.2.
class Flame3dSceneRenderer implements SceneRenderer {
  Flame3dSceneRenderer({this.renderScale = 1});

  /// Under 1, the scene is drawn with fewer pixels and stretched.
  final double renderScale;

  final SceneSpace _space = SceneSpace();
  final SceneBatch _batch = SceneBatch();

  /// Shared by every renderer, so a new view of the well does not read and
  /// parse the files again. A model does not depend on its renderer.
  static final Map<String, LoadedModel> _models = {};

  /// Models that are being read now, so that none is read twice.
  static final Map<String, Future<LoadedModel>> _loading = {};

  late final WellCamera _camera = WellCamera(_space);

  late final _WellGame _game = _WellGame(
    onDrawFailed: () => onDrawFailed?.call(),
    world: World3D(children: [_batch]),
    camera: _camera,
  );

  /// The one start of flame_3d's backend, shared by every renderer.
  static Future<void>? _started;
  static bool _ready = false;

  /// Every call to flame_3d's own function puts a new global backend in place,
  /// without shaders until it is done. A second view would break the first.
  @override
  Future<void> initialize() async {
    if (_ready) return;
    try {
      await (_started ??= SmoothBackend.initialize());
      _ready = true;
    } on Object {
      _started = null;
      rethrow;
    }
  }

  @override
  Widget buildView() {
    // flame_3d sizes its image by the device pixel ratio it finds here.
    return Builder(
      builder: (context) {
        final data = MediaQuery.of(context);
        return MediaQuery(
          data: data.copyWith(
            devicePixelRatio: data.devicePixelRatio * renderScale,
          ),
          child: GameWidget(game: _game),
        );
      },
    );
  }

  @override
  bool get paused => _game.paused;

  @override
  set paused(bool value) => _game.paused = value;

  @override
  Future<SceneModel> loadModel(
    String assetPath, {
    bool openEnds = false,
  }) async {
    final key = openEnds ? '$assetPath open' : assetPath;
    if (_models[key] case final model?) return model;
    try {
      return _models[key] = await (_loading[key] ??= _parse(
        assetPath,
        openEnds: openEnds,
      ));
    } finally {
      unawaited(_loading.remove(key));
    }
  }

  Future<LoadedModel> _parse(String assetPath, {required bool openEnds}) async {
    // flame_3d adds this prefix to every path.
    final prefix = Flame.assets.prefix;
    final model = await ShadedModel.read(
      assetPath.startsWith(prefix)
          ? assetPath.substring(prefix.length)
          : assetPath,
    );
    final placed = model.model.processNodes(AnimationState());
    return LoadedModel([
      for (final MapEntry(:key, :value) in model.model.nodes.entries)
        for (final (i, surface) in (value.mesh?.surfaces ?? const []).indexed)
          if (model.shadesOf(key, i) case final shades)
            ModelShape(
              name: value.name ?? 'node_$key',
              surface: shades == null && !openEnds
                  ? surface
                  : model.rebuild(key, i, shades: shades, openEnds: openEnds),
              restTransform: placed[key]!.combinedTransform,
              shades: shades,
            ),
    ]);
  }

  /// Kept with the files, so that [warmUp] draws it too.
  @override
  SceneModel sparks(List<double> lengths) => _models['sparks $lengths'] ??=
      LoadedModel([for (final length in lengths) ModelShape.spark(length)]);

  @override
  SceneModel stars(int count) => _models['stars $count'] ??= LoadedModel([
    for (var i = 0; i < count; i++) ModelShape.star(),
  ]);

  @override
  SceneModel ring({required double radius, required double width}) =>
      _models['ring $radius $width'] ??= LoadedModel([
        ModelShape.ring(radius: radius, width: width),
      ]);

  @override
  SceneModel arcs({
    required double radius,
    required double width,
    required double span,
    required List<double> directions,
  }) => _models['arcs $radius $width $span $directions'] ??= LoadedModel([
    ModelShape.arcs(
      radius: radius,
      width: width,
      span: span,
      directions: directions,
    ),
  ]);

  @override
  SceneModel hangingLines(
    List<double> lengths, {
    required double radius,
    required double width,
    required List<double> directions,
  }) => _models['lines $lengths $radius $width $directions'] ??= LoadedModel([
    for (final length in lengths)
      ModelShape.hangingLines(
        length,
        radius: radius,
        width: width,
        directions: directions,
      ),
  ]);

  @override
  Future<List<SceneModel>> readLand(List<Uint8List> files) =>
      LandReader.read(files);

  @override
  SceneModel sky() => _models['sky'] ??= LoadedModel([ModelShape.sky()]);

  @override
  void setDaylight(Daylight light) {
    void direct(
      void Function(double x, double y, double z) set, {
      required double height,
      required double turn,
    }) {
      final (:x, :y, :z) = SceneSpace.fromLand(
        right: math.cos(height) * math.sin(turn),
        up: math.sin(height),
        ahead: math.cos(height) * math.cos(turn),
        slope: light.slope,
      );
      set(x, y, z);
    }

    direct(_batch.landUp.setValues, height: math.pi / 2, turn: 0);
    direct(
      (x, y, z) => _batch.sun.setValues(x, y, z, light.hazeEnd),
      height: light.sunHeight,
      turn: light.sunTurn,
    );
    _batch
      ..sunlight.setColor(light.sunlight, light.calm)
      // Its last value is the veil.
      ..shade.setColor(light.shade, _batch.shade.w);
  }

  @override
  void setVeil(double share) => _batch.shade.w = share;

  @override
  void upload(SceneModel model, {int copies = 1}) {
    for (final shape in (model as LoadedModel).shapes) {
      // Makes its buffer.
      shape.surface.resource;
    }
    if (copies > 1) {
      _repeat(model, _place(model, copies), copies).resource;
    }
  }

  @override
  SceneModel halo(double radius) =>
      _models['halo $radius'] ??= LoadedModel([ModelShape.halo(radius)]);

  @override
  SceneModel grain(double width) =>
      _models['grain $width'] ??= LoadedModel([ModelShape.grain(width)]);

  @override
  void abandonLoading() {
    if (!_ready) _started = null;
    _loading.clear();
  }

  static const _anyLand = LandColours(
    second: Color(0xFFFFFFFF),
    third: Color(0xFFFFFFFF),
    glow: Color(0xFFFFFFFF),
    received: Color(0xFFFFFFFF),
  );

  static const _anyRim = RimLines(radius: 1, darkWidth: 0.1, brightWidth: 0.1);

  /// Draw calls of the last [warmUp] that drew something.
  @visibleForTesting
  int warmUpDraws = 0;

  /// OpenGL ES builds a shader program at its first draw, once for each way of
  /// culling. A solid with a rim, and glass in one batch, use all of them. Some
  /// drivers may build another for each finish, so every finish is drawn too:
  /// all of them alone, and glass, the only one that is batched, in a batch.
  @override
  void warmUp() {
    final cold = _models.values.where((model) => !model.warm).toList();
    if (cold.isEmpty) return;
    const solid = SceneLook(color: Color(0xFFFFFFFF), rimWidth: 0.1);
    const glass = SceneLook(
      color: Color(0x80FFFFFF),
      finish: SceneFinish.glass,
    );
    const metresAway = 10.0;
    final space = SceneSpace();
    final batch = SceneBatch();
    for (final model in cold) {
      final parts = [
        for (final shape in model.shapes)
          PlacedPart(shape, space)..moveTo(x: 0, depth: metresAway, z: 0),
      ];
      for (final part in parts) {
        batch.addUnit(SingleUnit(part, solid));
      }
      if (parts.length > 1 && parts.length <= SceneMaterial.maxParts) {
        final joined = model.joined ??= MergedUnit.merge(parts);
        batch.addUnit(MergedUnit(parts, glass, surface: joined));
      }
    }
    for (final finish in SceneFinish.values) {
      // Side by side and in front, so that none of them is hidden. All are
      // inside the view, or they would be skipped.
      final sample = PlacedPart(cold.first.shapes.first, space)
        ..moveTo(x: 0.75 * finish.index - 4.5, depth: metresAway / 2, z: 0);
      batch
        ..addUnit(
          SingleUnit(
            sample,
            SceneLook(
              color: const Color(0xFFFFFFFF),
              finish: finish,
              land: _anyLand,
              rim: _anyRim,
            ),
          ),
        )
        // Things that fade are drawn in the see-through pass.
        ..addUnit(
          SingleUnit(
            sample,
            SceneLook(
              color: const Color(0x80FFFFFF),
              finish: finish,
              land: _anyLand,
              rim: _anyRim,
            ),
          ),
        );
    }
    final camera = WellCamera(space)..placeAt(depth: 0, fieldOfView: 90);
    final device = GraphicsDevice();
    final context = RenderContext3D(device)
      ..setCamera(
        camera.viewMatrix,
        Matrix4.zero()..setAsPerspective(
          camera.fovY,
          1,
          CameraComponent3D.distanceNear,
          CameraComponent3D.distanceFar,
        ),
      );
    device
      ..begin()
      ..beginPass(const Size.square(64));
    batch.draw(context);
    warmUpDraws = batch.stats.drawCalls;
    device.endPass().dispose();
    device.end();
    for (final model in cold) {
      model.warm = true;
    }
  }

  @override
  List<ScenePart> add(SceneModel model, SceneLook look) {
    final parts = _place(model, 1);
    for (final part in parts) {
      _batch.addUnit(SingleUnit(part, look));
    }
    return parts;
  }

  @override
  List<ScenePart> addBatched(
    SceneModel model,
    SceneLook look, {
    int copies = 1,
  }) {
    final parts = _place(model, copies);
    if (copies == 1 && parts.length <= SceneMaterial.maxParts) {
      final joined = (model as LoadedModel).joined ??= MergedUnit.merge(parts);
      _batch.addUnit(MergedUnit(parts, look, surface: joined));
      return parts;
    }
    for (var i = 0; i < parts.length; i += SceneMaterial.maxParts) {
      final end = i + SceneMaterial.maxParts;
      _batch.addUnit(
        MergedUnit(
          parts.sublist(i, end < parts.length ? end : parts.length),
          look,
        ),
      );
    }
    return parts;
  }

  @override
  SceneGroup addGroup(SceneModel model, SceneLook look, {required int copies}) {
    final parts = _place(model, copies);
    final joined = _repeat(model as LoadedModel, parts, copies);
    final unit = MergedUnit(parts, look, surface: joined);
    _batch.addUnit(unit);
    // Now, and not when it is first drawn.
    joined.resource;
    return unit;
  }

  static Surface _repeat(
    LoadedModel model,
    List<PlacedPart> parts,
    int copies,
  ) => model.repeated[copies] ??= MergedUnit.merge(parts);

  @override
  void remove(Iterable<ScenePart> parts) {
    final gone = Set<ScenePart>.identity()..addAll(parts);
    _batch.removeUnits(
      (unit) => switch (unit) {
        SingleUnit(:final part) => gone.contains(part),
        MergedUnit(:final parts) => parts.any(gone.contains),
      },
    );
  }

  List<PlacedPart> _place(SceneModel model, int copies) => [
    for (var i = 0; i < copies; i++)
      for (final shape in (model as LoadedModel).shapes)
        PlacedPart(shape, _space),
  ];

  @override
  List<SceneSlot> addSlots(int count, SceneModel model, SceneLook look) {
    final shape = (model as LoadedModel).shapes.first;
    final slots = [
      for (var i = 0; i < count; i++) SlotPart(shape, _space, look),
    ];
    for (final slot in slots) {
      _batch.addUnit(SlotUnit(slot));
    }
    return slots;
  }

  @visibleForTesting
  Iterable<DrawUnit> get units => _batch.units;

  @override
  void clear() => _batch.clearUnits();

  @override
  void placeCamera({required double depth, double fieldOfView = 60}) {
    _space.follow(depth);
    _camera.placeAt(depth: depth, fieldOfView: fieldOfView);
  }

  @override
  void tiltCamera({required double x, required double z}) {
    _camera
      ..tiltX = x
      ..tiltZ = z;
  }

  @override
  ({double x, double z}) slopeAt(Offset point) =>
      _camera.slopeAt(point.dx, point.dy);

  @override
  void Function()? onDrawFailed;

  @override
  void setFog({
    required Color color,
    required double start,
    required double end,
  }) {
    _game.background = color;
    _batch
      ..fogColor.setColor(color, 1)
      ..fogStart = start
      ..fogEnd = end;
  }

  @override
  SceneStats get stats => _batch.stats;
}

class _WellGame extends FlameGame3D<World3D, CameraComponent3D> {
  _WellGame({required this.onDrawFailed, super.world, super.camera});

  /// Fills the pixels that no shape covers, so far shapes fade into it.
  Color background = const Color(0xFF000000);

  final void Function() onDrawFailed;
  bool _failed = false;

  @override
  void render(Canvas canvas) {
    canvas.drawColor(background, BlendMode.src);
    // flame_3d cannot go on after an error in the middle of a picture.
    if (_failed) return;
    final saves = canvas.getSaveCount();
    try {
      super.render(canvas);
    } on Object catch (error, stack) {
      _failed = true;
      canvas.restoreToCount(saves);
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'smashwell render',
          context: ErrorDescription('while drawing the well'),
        ),
      );
      onDrawFailed();
    }
  }
}

import 'dart:ui' show BlendMode, Canvas, Color;

import 'package:flame/flame.dart';
import 'package:flame/game.dart' show GameWidget;
import 'package:flame_3d/camera.dart';
import 'package:flame_3d/game.dart';
import 'package:flame_3d/graphics.dart';
import 'package:flame_3d/model.dart';
import 'package:flame_3d/parser.dart';
import 'package:flutter/widgets.dart'
    show Builder, MediaQuery, Widget, visibleForTesting;
import 'package:smashwell/render/flame3d/scene_batch.dart';
import 'package:smashwell/render/flame3d/scene_material.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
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

  late final WellCamera _camera = WellCamera(_space);

  late final _WellGame _game = _WellGame(
    world: World3D(children: [_batch]),
    camera: _camera,
  );

  /// The one start of flame_3d's backend, shared by every renderer.
  static Future<void>? _started;

  /// Every call to flame_3d's own function puts a new global backend in place,
  /// without shaders until it is done. A second view would break the first.
  @override
  Future<void> initialize() async {
    try {
      await (_started ??= GpuBackend.initialize());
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
  Future<SceneModel> loadModel(String assetPath) async {
    return _models[assetPath] ??= await _parse(assetPath);
  }

  Future<LoadedModel> _parse(String assetPath) async {
    // flame_3d adds this prefix to every path.
    final prefix = Flame.assets.prefix;
    final model = await ModelParser.parse(
      assetPath.startsWith(prefix)
          ? assetPath.substring(prefix.length)
          : assetPath,
    );
    final placed = model.processNodes(AnimationState());
    return LoadedModel([
      for (final MapEntry(:key, :value) in model.nodes.entries)
        for (final surface in value.mesh?.surfaces ?? const <Never>[])
          ModelShape(
            name: value.name ?? 'node_$key',
            surface: surface,
            restTransform: placed[key]!.combinedTransform,
          ),
    ]);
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
  _WellGame({super.world, super.camera});

  /// Fills the pixels that no shape covers, so far shapes fade into it.
  Color background = const Color(0xFF000000);

  @override
  void render(Canvas canvas) {
    canvas.drawColor(background, BlendMode.src);
    super.render(canvas);
  }
}

import 'dart:ui' show BlendMode, Canvas, Color;

import 'package:flame/flame.dart';
import 'package:flame/game.dart' show GameWidget;
import 'package:flame_3d/camera.dart';
import 'package:flame_3d/game.dart';
import 'package:flame_3d/graphics.dart';
import 'package:flame_3d/model.dart';
import 'package:flame_3d/parser.dart';
import 'package:flutter/widgets.dart' show Builder, MediaQuery, Widget;
import 'package:smashwell/render/flame3d/scene_batch.dart';
import 'package:smashwell/render/flame3d/scene_material.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/scene_space.dart';

/// [SceneRenderer] on top of flame_3d 0.3.2.
class Flame3dSceneRenderer implements SceneRenderer {
  Flame3dSceneRenderer({this.renderScale = 1});

  /// Under 1, the scene is drawn with fewer pixels and stretched.
  final double renderScale;

  final SceneSpace _space = SceneSpace();
  final SceneBatch _batch = SceneBatch();
  final Map<String, LoadedModel> _models = {};

  late final CameraComponent3D _camera = CameraComponent3D(
    // Looks straight down the well. Up on screen is away from the player.
    up: Vector3(0, 0, -1),
  );

  late final _WellGame _game = _WellGame(
    world: World3D(children: [_batch]),
    camera: _camera,
  );

  @override
  Future<void> initialize() => GpuBackend.initialize();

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
  void clear() => _batch.clearUnits();

  @override
  void placeCamera({required double depth, double fieldOfView = 60}) {
    final y = _space.yFromDepth(depth);
    _camera
      ..fovY = fieldOfView
      ..position.setValues(0, y, 0)
      ..target.setValues(0, y - 1, 0);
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

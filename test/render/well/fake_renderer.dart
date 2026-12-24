import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:smashwell/render/scene_mesh.dart';
import 'package:smashwell/render/scene_renderer.dart';

class FakePart implements SceneSlot {
  double depth = 0;

  @override
  String get name => '';
  @override
  bool visible = false;
  @override
  double fade = 1;
  @override
  void moveTo({required double x, required double depth, required double z}) =>
      this.depth = depth;
  @override
  void turnTo({required double x, required double y, required double z}) {}
  @override
  void show(SceneModel model, SceneLook look, {int part = 0}) {}
}

class FakeModel implements SceneModel {
  FakeModel([this.partNames = const []]);

  @override
  final List<String> partNames;
  @override
  int get triangleCount => 0;
  @override
  ({double x, double z}) originOf(int part) => (x: 0, z: 0);
}

/// Draws nothing. Remembers what it was told.
class FakeRenderer implements SceneRenderer {
  bool fails = false;

  /// Never gets ready.
  bool hangs = false;
  double camera = -1;
  double tilt = 0;
  int cleared = 0;

  @override
  bool paused = false;
  @override
  final SceneStats stats = SceneStats();
  @override
  void Function()? onDrawFailed;

  /// How often everything was drawn once ahead of a run.
  int warmUps = 0;
  @override
  void warmUp() => warmUps++;

  /// Where taps were looked up. A point is also its own slope.
  final List<Offset> lookedAt = [];
  @override
  ({double x, double z}) slopeAt(Offset point) {
    lookedAt.add(point);
    return (x: point.dx, z: point.dy);
  }

  @override
  Future<void> initialize() async {
    if (fails) throw StateError('no GPU');
    if (hangs) await Completer<void>().future;
  }

  int abandoned = 0;
  @override
  void abandonLoading() => abandoned++;

  @override
  Widget buildView() => const Text('well', textDirection: TextDirection.ltr);
  @override
  Future<SceneModel> loadModel(
    String assetPath, {
    bool openEnds = false,
  }) async => FakeModel();
  @override
  SceneModel sparks(List<double> lengths) =>
      FakeModel(List.filled(lengths.length, 'spark'));
  @override
  List<ScenePart> add(SceneModel model, SceneLook look) => [FakePart()];
  @override
  List<ScenePart> addBatched(
    SceneModel model,
    SceneLook look, {
    int copies = 1,
  }) => List.generate(
    // Every broken pane here has 22 shards.
    model.partNames.isEmpty ? 22 : model.partNames.length,
    (_) => FakePart(),
  );
  @override
  List<SceneSlot> addSlots(int count, SceneModel model, SceneLook look) =>
      _keep(List.generate(count, (_) => FakePart()));

  /// Everything that moves by itself.
  final List<FakePart> slots = [];
  List<FakePart> _keep(List<FakePart> added) {
    slots.addAll(added);
    return added;
  }

  @override
  SceneModel mesh(SceneMesh mesh) => FakeModel();
  @override
  void remove(Iterable<ScenePart> parts) {
    final gone = parts.toSet();
    slots.removeWhere(gone.contains);
  }

  @override
  void setLight(
    SceneLight light, {
    required Color bright,
    required Color wide,
  }) {}
  @override
  void setGlassClearness(double clearness) {}
  @override
  void clear() => cleared++;
  @override
  void placeCamera({required double depth, double fieldOfView = 60}) =>
      camera = depth;
  @override
  void tiltCamera({required double x, required double z}) =>
      tilt = tilt > x.abs() ? tilt : x.abs();
  @override
  void setFog({
    required Color color,
    required double start,
    required double end,
  }) {}
}

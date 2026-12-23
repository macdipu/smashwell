import 'dart:async';

import 'package:flutter/widgets.dart';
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
  @override
  List<String> get partNames => const [];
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

  /// The strongest so far, and the one that the camera was last placed with.
  double tilt = 0;
  double placedTilt = 0;
  double _tiltX = 0;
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

  /// Where taps were looked up. A point is also its own slope, plus the tilt.
  final List<Offset> lookedAt = [];
  @override
  ({double x, double z}) slopeAt(Offset point) {
    lookedAt.add(point);
    return (x: point.dx + placedTilt, z: point.dy);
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
  Future<SceneModel> loadModel(String assetPath) async => FakeModel();
  @override
  List<ScenePart> add(SceneModel model, SceneLook look) => [FakePart()];
  @override
  List<ScenePart> addBatched(
    SceneModel model,
    SceneLook look, {
    int copies = 1,
  }) => List.generate(22, (_) => FakePart());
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
  void clear() => cleared++;
  @override
  void placeCamera({required double depth, double fieldOfView = 60}) {
    camera = depth;
    placedTilt = _tiltX;
  }

  @override
  void tiltCamera({required double x, required double z}) {
    _tiltX = x;
    if (x.abs() > tilt) tilt = x.abs();
  }

  @override
  void setFog({
    required Color color,
    required double start,
    required double end,
  }) {}
}

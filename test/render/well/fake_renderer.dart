import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:smashwell/render/scene_renderer.dart';

class FakePart implements SceneSlot {
  double x = 0;
  double depth = 0;
  double z = 0;

  /// Around the axis.
  double turn = 0;
  @override
  double? slope;
  SceneModel? model;
  SceneLook? look;

  @override
  String get name => '';
  @override
  bool visible = false;
  @override
  double fade = 1;
  @override
  double size = 1;
  @override
  void moveTo({required double x, required double depth, required double z}) {
    this
      ..x = x
      ..depth = depth
      ..z = z;
  }

  @override
  void turnTo({required double x, required double y, required double z}) =>
      turn = y;
  @override
  void show(SceneModel model, SceneLook look, {int part = 0}) {
    this
      ..model = model
      ..look = look;
  }
}

class FakeModel implements SceneModel {
  FakeModel([this.partNames = const [], this.triangleCount = 0]);

  @override
  final List<String> partNames;
  @override
  final int triangleCount;
  @override
  ({double x, double up, double z}) originOf(int part) => (x: 0, up: 0, z: 0);
  @override
  double standOff({required double turn, required double free}) => free;
  @override
  ({double height, double radius}) get reach => (height: 1, radius: 1);
  @override
  double? heightAt(double x, double z) => 0;
}

class FakeGroup implements SceneGroup {
  FakeGroup(this.model, this.parts, this.look);

  final SceneModel model;

  @override
  final List<FakePart> parts;
  @override
  SceneLook look;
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
  }) async => FakeModel([
    if (assetPath.endsWith('glass_iris_whole.glb'))
      for (var blade = 0; blade < 8; blade++) 'blade_$blade',
  ]);
  @override
  SceneModel sparks(List<double> lengths) =>
      FakeModel(List.filled(lengths.length, 'spark'));
  @override
  SceneModel stars(int count) => FakeModel(List.filled(count, 'star'));
  @override
  SceneModel ring({required double radius, required double width}) =>
      FakeModel(const ['ring']);
  @override
  SceneModel arcs({
    required double radius,
    required double width,
    required double span,
    required List<double> directions,
  }) => FakeModel(const ['arcs']);
  @override
  SceneModel hangingLines(
    List<double> lengths, {
    required double radius,
    required double width,
    required List<double> directions,
  }) => FakeModel(List.filled(lengths.length, 'line'));
  @override
  List<ScenePart> add(SceneModel model, SceneLook look) => [FakePart()];
  @override
  List<ScenePart> addBatched(
    SceneModel model,
    SceneLook look, {
    int copies = 1,
  }) {
    final added = List.generate(
      // Every broken pane here has 22 shards.
      model.partNames.isEmpty ? 22 : model.partNames.length,
      (_) => FakePart()..show(model, look),
    );
    batched.addAll(added);
    return added;
  }

  /// The parts that share a draw call, each with its look.
  final List<FakePart> batched = [];
  @override
  List<SceneSlot> addSlots(int count, SceneModel model, SceneLook look) =>
      _keep(List.generate(count, (_) => FakePart()..show(model, look)));

  /// Everything that moves by itself.
  final List<FakePart> slots = [];
  List<FakePart> _keep(List<FakePart> added) {
    slots.addAll(added);
    return added;
  }

  /// Of each model of an open world.
  int landTriangles = 1000;

  @override
  Future<List<SceneModel>> readLand(List<Uint8List> files) async => [
    for (final _ in files) FakeModel(const ['land'], landTriangles),
  ];
  @override
  SceneModel sky() => FakeModel(const ['sky'], 2);
  @override
  void setDaylight(Daylight light) => daylight = light;
  Daylight? daylight;
  @override
  void setVeil(double share) => veil = share;
  double veil = 0;
  @override
  void upload(SceneModel model, {int copies = 1}) {}
  @override
  SceneModel halo(double radius) => FakeModel(const ['halo']);
  @override
  SceneModel grain(double width) => FakeModel(const ['grain']);
  @override
  SceneGroup addGroup(SceneModel model, SceneLook look, {required int copies}) {
    final group = FakeGroup(
      model,
      List.generate(copies, (_) => FakePart()),
      look,
    );
    groups.add(group);
    return group;
  }

  final List<FakeGroup> groups = [];

  @override
  void remove(Iterable<ScenePart> parts) {
    slots.removeWhere(parts.contains);
    groups.removeWhere((group) => group.parts.any(parts.contains));
  }

  @override
  void clear() {
    cleared++;
    slots.clear();
    groups.clear();
  }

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
  }) => fog = color;

  Color? fog;
}

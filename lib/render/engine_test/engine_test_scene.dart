import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/services.dart' show rootBundle;
import 'package:smashwell/render/engine_test/shard_pool.dart';
import 'package:smashwell/render/scene_renderer.dart';

/// The two looks the tester can choose. Copied from `tools/assets/style.json`,
/// and a test fails if they differ.
enum TestWorld {
  w03('w03, dark', Color(0xFF8A5A3C), Color(0xFF1F1626), Color(0xFFFFB347)),
  w01('w01, light', Color(0xFFA9D3EE), Color(0xFF35566E), Color(0xFFFFD9A0));

  TestWorld(this.label, this.main, this.dark, this.accent);

  final String label;
  final Color main;
  final Color dark;
  final Color accent;
}

/// The models the scene draws, loaded once.
class EngineTestModels {
  EngineTestModels({
    required this.wall,
    required this.ring,
    required this.pane,
    required this.shards,
    required this.shardCentres,
    required this.gem,
    required this.ball,
  });

  static Future<EngineTestModels> load(SceneRenderer renderer) async {
    Future<SceneModel> model(String name) =>
        renderer.loadModel('assets/models/$name.glb');
    final data = jsonDecode(
      await rootBundle.loadString('assets/models/glass_flat_break_01.json'),
    ) as Map<String, dynamic>;
    return EngineTestModels(
      wall: await model('test_wall'),
      ring: await model('test_ring'),
      pane: await model('glass_flat_whole'),
      shards: await model('glass_flat_break_01'),
      shardCentres: [
        for (final shard
            in (data['shards'] as List).cast<Map<String, dynamic>>())
          _point((shard['centre'] as List).cast<num>()),
      ],
      gem: await model('gem_amber_whole'),
      ball: await model('item_ball_01'),
    );
  }

  static (double, double) _point(List<num> pair) =>
      (pair[0].toDouble(), pair[1].toDouble());

  final SceneModel wall;
  final SceneModel ring;
  final SceneModel pane;
  final SceneModel shards;

  /// x and z of each shard in [shards], from the middle of the pane.
  final List<(double, double)> shardCentres;
  final SceneModel gem;
  final SceneModel ball;
}

/// A scripted fall for gate 1. It has no game rules and takes no input.
///
/// Everything follows from the time alone, so slow phones see the same scene
/// with fewer frames. The scene repeats every [loopMetres].
///
/// It is meant to be harder than a real room: the fall is at the highest speed
/// in the specs, a pane breaks every half second, and all of its shards come
/// loose at once. That keeps the pool of 60 full. It is easier in one way: no
/// glass comes closer than 7 m, so none fills the screen.
class EngineTestScene {
  EngineTestScene(this._renderer, this._models, this.world) {
    _build();
  }

  // From docs/gameplay.md and docs/architecture.md. The test scene keeps
  // its own copies, so that tuning the game does not change what gate 1
  // measured. A test compares them with the specs.
  static const fallSpeed = 12.0; // endlessMaxSpeed
  static const fieldOfView = 75.0;
  static const ballSpeed = 30.0; // Relative to the camera.
  static const ballSpeedKept = 0.6; // After breaking glass.
  static const gravity = 4.0; // ballGravity
  static const throwRing = 0.25; // Radius of the circle of extra balls.
  static const ballsPerThrow = 4; // The highest streak level.
  static const poolSize = 60;
  static const shardLife = 1.5;
  static const sectionMetres = 6.0;

  // Chosen for this test only. They are not game values.
  static const paneCount = 10;
  static const double loopMetres = paneCount * sectionMetres;

  /// How far ahead of the camera a pane breaks. The closer the glass, the more
  /// pixels it covers. Any closer and a narrow screen would cut off shards.
  static const breakDistance = 9.0;

  /// Shards start downwards at this speed and stay 7 to 9 m ahead of the
  /// camera while they live. Slower ones would be off screen, and so cost
  /// nothing, for much of their life.
  static const shardSpeed = 8.0;

  /// How much closer to the middle a shard gets each second, as a part of its
  /// distance. Without this, shards from the rim turn through the wall and
  /// disappear behind it.
  static const shardPull = 0.25;
  static const fogStart = 36.0;

  /// Past the last of the 10 panes, which is 63 to 69 m ahead. The specs only
  /// say where fog starts: beyond 30 m.
  static const fogEnd = 84.0;
  static const _wallSections = 15;
  static const _ringsPerSection = 2;
  static const _gemCount = 10;

  /// Shards of 3 panes can be alive at once: 1.5 s of life, 0.5 s apart.
  static const _shardCopies = 3;
  static const _goldenAngle = 2.39996;

  final SceneRenderer _renderer;
  final EngineTestModels _models;
  final TestWorld world;

  late final List<ScenePart> _walls;
  late final List<ScenePart> _rings;
  late final List<ScenePart> _panes;
  late final List<ScenePart> _shards;
  late final List<ScenePart> _gems;
  late final List<ScenePart> _balls;

  late final ShardPool _pool = ShardPool(
    capacity: poolSize,
    lifeSeconds: shardLife,
    onFreed: (id) => _shards[id].visible = false,
  );

  /// The next pane to break. Pane n is at depth 6n + 3.
  int _nextPane = 0;

  int get liveShards => _pool.live;

  /// Whole panes ahead of the camera. The same 10 parts are used over again.
  int get panes => _panes.length;

  void _build() {
    List<ScenePart> many(int count, SceneModel model, SceneLook look) => [
      for (var i = 0; i < count; i++) ..._renderer.add(model, look),
    ];
    const glass = SceneLook(color: Color(0x40E6F7FF), edgeStrength: 1);
    _renderer
      ..clear()
      ..setFog(color: world.dark, start: fogStart, end: fogEnd);
    _walls = many(_wallSections, _models.wall, SceneLook(color: world.main));
    _rings = many(
      _wallSections * _ringsPerSection,
      _models.ring,
      SceneLook(color: world.accent),
    );
    _panes = many(paneCount, _models.pane, glass);
    _shards = many(_shardCopies, _models.shards, glass);
    _gems = many(
      _gemCount,
      _models.gem,
      const SceneLook(color: Color(0xFFFFB000)),
    );
    _balls = many(
      2 * ballsPerThrow,
      _models.ball,
      const SceneLook(color: Color(0xFFD9DDE2)),
    );
    restart();
  }

  /// Starts again at time 0.
  void restart() {
    _pool.clear();
    for (final shard in _shards) {
      shard.visible = false;
    }
    _nextPane = 0;
    while (_breakTime(_nextPane) < 0) {
      _nextPane++;
    }
    update(0);
  }

  static double _paneDepth(int pane) => pane * sectionMetres + 3;

  static double _breakTime(int pane) =>
      (_paneDepth(pane) - breakDistance) / fallSpeed;

  /// Places everything for a time in seconds. Time may not go back, except
  /// through [restart].
  void update(double time) {
    final fallen = time * fallSpeed;
    // Scene numbers stay under one loop, so they never lose precision.
    final base = (fallen / loopMetres).floorToDouble() * loopMetres;
    _renderer.placeCamera(depth: fallen - base, fieldOfView: fieldOfView);
    _placeShaft(fallen, base);
    _breakPanes(time);
    _placePanes(base);
    _placeShards(time, base);
    _placeBalls(time, base);
  }

  void _placeShaft(double fallen, double base) {
    final first = fallen ~/ sectionMetres;
    for (var section = first; section < first + _wallSections; section++) {
      final top = section * sectionMetres - base;
      _walls[section % _wallSections].moveTo(x: 0, depth: top + 3, z: 0);
      for (var i = 0; i < _ringsPerSection; i++) {
        final angle =
            (section % paneCount * _ringsPerSection + i) * _goldenAngle;
        _rings[section % _wallSections * _ringsPerSection + i].moveTo(
          x: math.cos(angle) * 2.4,
          depth: top + 1.5 + i * 3,
          z: math.sin(angle) * 2.4,
        );
      }
    }
    // Gems hang halfway between panes and pass close by the camera.
    final firstGem = (fallen / sectionMetres).ceil();
    for (var gem = firstGem; gem < firstGem + _gemCount; gem++) {
      final angle = gem % paneCount * _goldenAngle + 1;
      _gems[gem % _gemCount]
        ..moveTo(
          x: math.cos(angle) * 1.6,
          depth: gem * sectionMetres - base,
          z: math.sin(angle) * 1.6,
        )
        ..turnTo(x: 0, y: fallen * math.pi / 30, z: 0);
    }
  }

  void _breakPanes(double time) {
    final shapes = _models.shardCentres.length;
    while (_breakTime(_nextPane) <= time) {
      final broken = _breakTime(_nextPane);
      _pool.expire(broken);
      final copy = _nextPane % _shardCopies;
      for (var shape = 0; shape < shapes; shape++) {
        final id = copy * shapes + shape;
        _pool.release(id: id, pane: _nextPane, now: broken);
        _shards[id].visible = true;
      }
      _nextPane++;
    }
    _pool.expire(time);
  }

  void _placePanes(double base) {
    for (var pane = _nextPane; pane < _nextPane + paneCount; pane++) {
      _panes[pane % paneCount].moveTo(
        x: 0,
        depth: _paneDepth(pane) - base,
        z: 0,
      );
    }
  }

  void _placeShards(double time, double base) {
    final shapes = _models.shardCentres.length;
    for (var i = 0; i < _pool.live; i++) {
      final shard = _pool[i];
      final shape = shard.id % shapes;
      final (x, z) = _models.shardCentres[shape];
      final age = time - shard.born;
      final drift = -shardPull * age;
      // From 2 to 5 radians per second, different for each shard.
      final spin =
          2 + (shard.pane % paneCount * shapes + shape) * 0.618 % 1 * 3;
      _shards[shard.id]
        ..fade = 1 - age / shardLife
        ..moveTo(
          x: x * drift,
          depth:
              _paneDepth(shard.pane) -
              base +
              shardSpeed * age +
              gravity * age * age / 2,
          z: z * drift,
        )
        ..turnTo(
          x: spin * age,
          y: shape.isEven ? age : -age,
          z: (spin - 3.5) * age,
        );
    }
  }

  void _placeBalls(double time, double base) {
    const flight = breakDistance / ballSpeed;
    const slowed = (ballSpeed + fallSpeed) * ballSpeedKept;
    // Gone when it would reach the next pane, which breaks later.
    const after = sectionMetres / slowed;
    for (var pane = _nextPane - 1; pane <= _nextPane; pane++) {
      final age = time - _breakTime(pane);
      final visible = age >= -flight && age < after;
      final depth =
          _paneDepth(pane) +
          (age < 0 ? (ballSpeed + fallSpeed) * age : slowed * age);
      for (var i = 0; i < ballsPerThrow; i++) {
        final angle = i * 2 * math.pi / ballsPerThrow + math.pi / 4;
        _balls[pane % 2 * ballsPerThrow + i]
          ..visible = visible
          ..moveTo(
            x: math.cos(angle) * throwRing,
            depth: depth - base,
            z: math.sin(angle) * throwRing,
          );
      }
    }
  }
}

// Draws the scripted run through the app's own view and reads the pixels back.
//
// To look at the pictures as well, add --dart-define=PICTURES=<folder>. With
// it, one more test draws the run in a light and in a dark world.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_3d/core.dart' show Vector3;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_batch.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/flame3d/smooth_backend.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/scene_space.dart';
import 'package:smashwell/render/well/shaft.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import '../well/watched_renderer.dart';
import 'harness.dart';
import 'in_world.dart';

const _pictures = String.fromEnvironment('PICTURES');
const _width = 360;
const _height = 780;

typedef _Spot = ({double x, double y});

/// The pixels that differ between two pictures.
class _Change {
  _Change(ByteData a, ByteData b) {
    for (var y = 0; y < _height; y++) {
      for (var x = 0; x < _width; x++) {
        final p = pixel(a, x, y, _width);
        final q = pixel(b, x, y, _width);
        if ([for (var c = 0; c < 3; c++) (p[c] - q[c]).abs()].reduce(math.max) <
            6) {
          continue;
        }
        count++;
        left = math.min(left, x);
        right = math.max(right, x);
        top = math.min(top, y);
        bottom = math.max(bottom, y);
      }
    }
  }

  int count = 0;
  int left = _width;
  int right = -1;
  int top = _height;
  int bottom = -1;

  _Spot get middle => (x: (left + right + 1) / 2, y: (top + bottom + 1) / 2);

  @override
  String toString() => '$count pixels, x $left to $right, y $top to $bottom';
}

/// A run on the screen, and where to find things in the picture.
class _Stage {
  _Stage(this._tester);

  final WidgetTester _tester;
  final GlobalKey _key = GlobalKey();
  final WatchedRenderer renderer = WatchedRenderer();
  final Balance balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  late GameSim sim = ScriptedGameSim(balance);
  late final WellModels models;
  late final WellScene scene;

  Future<void> open() async {
    _tester.view
      ..physicalSize = Size(_width.toDouble(), _height.toDouble())
      ..devicePixelRatio = 1;
    addTearDown(_tester.view.reset);
    await _tester.runAsync(() async {
      models = await WellModels.load(renderer);
      scene = WellScene(
        renderer,
        models,
        balance,
        // Always the walled well, also in a world that has its own kit.
        kits: KitLibrary(AssetKits(const {})),
      )..draw(sim.state, 0);
    });
    await _tester.pumpWidget(
      RepaintBoundary(key: _key, child: renderer.buildView()),
    );
    await _tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }

  void playTo(int step) {
    while (sim.state.step < step) {
      final events = sim.step();
      scene.afterStep(sim.state, events);
    }
  }

  /// The picture of the last step.
  Future<ByteData> draw([String? name]) {
    scene.draw(sim.state, 1);
    return picture(name);
  }

  /// The picture as things are placed now.
  Future<ByteData> picture([String? name]) async {
    await _tester.pump(const Duration(milliseconds: 16));
    await _tester.pump(const Duration(milliseconds: 16));
    final data = await _tester.runAsync(() async {
      final boundary =
          _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      if (_pictures != '' && name != null) {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$_pictures/$name.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      }
      return await image.toByteData();
    });
    return data!;
  }

  /// What disappears from the picture without [parts].
  Future<_Change> without(Iterable<PlacedPart> parts) async {
    final all = await picture();
    final shown = [
      for (final part in parts)
        if (part.visible) part,
    ];
    for (final part in shown) {
      part.visible = false;
    }
    final change = _Change(all, await picture());
    for (final part in shown) {
      part.visible = true;
    }
    return change;
  }

  /// Pixels for a metre at [depth].
  double scaleAt(double depth) =>
      _height /
      2 /
      math.tan(balance.physics.verticalFovDegrees * math.pi / 360) /
      (depth - sim.state.cameraDepth);

  _Spot spot(double x, double depth, double z) =>
      (x: _width / 2 + x * scaleAt(depth), y: _height / 2 + z * scaleAt(depth));
}

void _expectNear(_Change change, _Spot place, double slack) {
  expect(change.count, greaterThan(0), reason: '$change');
  expect(change.middle.x, closeTo(place.x, slack), reason: '$change');
  expect(change.middle.y, closeTo(place.y, slack), reason: '$change');
}

bool _isWhite(List<int> p) => p.take(3).reduce(math.min) > 235;

/// How much of [main] and [dark] together come closest to the pixel [p], and by
/// how much the worst channel still misses it, in steps of 255.
({double main, double dark, double miss}) _mixOf(
  List<int> p,
  Color main,
  Color dark,
) {
  final a = Vector3(main.r, main.g, main.b);
  final b = Vector3(dark.r, dark.g, dark.b);
  final seen = Vector3(p[0] / 255, p[1] / 255, p[2] / 255);
  final (aa, ab, bb) = (a.dot(a), a.dot(b), b.dot(b));
  final (sa, sb) = (seen.dot(a), seen.dot(b));
  final size = aa * bb - ab * ab;
  final (ofMain, ofDark) = (
    (sa * bb - sb * ab) / size,
    (sb * aa - sa * ab) / size,
  );
  final rest = seen - a * ofMain - b * ofDark;
  final miss =
      [rest.x.abs(), rest.y.abs(), rest.z.abs()].reduce(math.max) * 255;
  return (main: ofMain, dark: ofDark, miss: miss);
}

/// How much amber, jade and star gems must stand out in each world, from world
/// 1 on, as distances in OKLab: 10 m away, 20 and 35 m away, and 20 m away
/// behind three panes. In the open it is what the gems had before their facets
/// were cut, so that the cut never makes them harder to see. Those numbers came
/// from the amber shape. Where the own shape of jade or star has less, it is a
/// little under what that shape has. Worlds 13 to 24 are a little under what
/// was measured when they came in. `docs/style-old.md` asks for 0.14.
const List<({List<double> near, List<double> far, List<double> behind})>
_gemLimits = [
  (
    near: [0.357, 0.235, 0.283],
    far: [0.39, 0.265, 0.311],
    behind: [0.34, 0.24, 0.258],
  ),
  (
    near: [0.412, 0.355, 0.37],
    far: [0.448, 0.4, 0.397],
    behind: [0.36, 0.32, 0.282],
  ),
  (
    near: [0.543, 0.403, 0.448],
    far: [0.574, 0.43, 0.443],
    behind: [0.39, 0.295, 0.302],
  ),
  (
    near: [0.443, 0.372, 0.372],
    far: [0.473, 0.413, 0.396],
    behind: [0.36, 0.323, 0.284],
  ),
  (
    near: [0.558, 0.415, 0.453],
    far: [0.597, 0.443, 0.456],
    behind: [0.39, 0.303, 0.31],
  ),
  (
    near: [0.571, 0.413, 0.448],
    far: [0.602, 0.44, 0.45],
    behind: [0.4, 0.302, 0.305],
  ),
  (
    near: [0.295, 0.329, 0.243],
    far: [0.325, 0.392, 0.263],
    behind: [0.32, 0.274, 0.238],
  ),
  (
    near: [0.462, 0.363, 0.389],
    far: [0.504, 0.409, 0.426],
    behind: [0.37, 0.279, 0.291],
  ),
  (
    near: [0.429, 0.32, 0.344],
    far: [0.479, 0.368, 0.391],
    behind: [0.36, 0.269, 0.281],
  ),
  (
    near: [0.551, 0.399, 0.452],
    far: [0.582, 0.43, 0.448],
    behind: [0.39, 0.295, 0.305],
  ),
  (
    near: [0.513, 0.381, 0.457],
    far: [0.555, 0.415, 0.495],
    behind: [0.38, 0.286, 0.347],
  ),
  (
    near: [0.337, 0.247, 0.263],
    far: [0.388, 0.28, 0.294],
    behind: [0.36, 0.244, 0.257],
  ),
  (
    near: [0.582, 0.404, 0.45],
    far: [0.595, 0.428, 0.443],
    behind: [0.414, 0.296, 0.303],
  ),
  (
    near: [0.485, 0.331, 0.354],
    far: [0.529, 0.379, 0.383],
    behind: [0.374, 0.266, 0.264],
  ),
  (
    near: [0.541, 0.461, 0.428],
    far: [0.57, 0.502, 0.431],
    behind: [0.397, 0.345, 0.297],
  ),
  (
    near: [0.583, 0.418, 0.448],
    far: [0.601, 0.439, 0.447],
    behind: [0.417, 0.303, 0.305],
  ),
  (
    near: [0.554, 0.351, 0.389],
    far: [0.598, 0.4, 0.41],
    behind: [0.422, 0.281, 0.285],
  ),
  (
    near: [0.59, 0.412, 0.466],
    far: [0.606, 0.438, 0.458],
    behind: [0.416, 0.298, 0.31],
  ),
  (
    near: [0.577, 0.378, 0.398],
    far: [0.612, 0.414, 0.416],
    behind: [0.435, 0.292, 0.288],
  ),
  (
    near: [0.567, 0.391, 0.5],
    far: [0.587, 0.419, 0.502],
    behind: [0.408, 0.289, 0.352],
  ),
  (
    near: [0.595, 0.426, 0.473],
    far: [0.61, 0.447, 0.463],
    behind: [0.42, 0.305, 0.314],
  ),
  (
    near: [0.515, 0.357, 0.38],
    far: [0.552, 0.399, 0.402],
    behind: [0.389, 0.279, 0.277],
  ),
  (
    near: [0.571, 0.391, 0.46],
    far: [0.592, 0.425, 0.451],
    behind: [0.408, 0.29, 0.308],
  ),
  (
    near: [0.551, 0.373, 0.419],
    far: [0.582, 0.416, 0.427],
    behind: [0.404, 0.288, 0.292],
  ),
];

typedef _Corner = ({double x, double z});

/// The outline of each shard in the file of a pattern.
List<List<_Corner>> _outlines(int pattern, {String type = 'flat'}) {
  final json = jsonDecode(
    File('assets/models/glass_${type}_break_0$pattern.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  return [
    for (final shard in (json['shards'] as List).cast<Map<String, dynamic>>())
      [
        for (final corner in (shard['outline'] as List).cast<List<dynamic>>())
          (x: (corner[0] as num).toDouble(), z: (corner[1] as num).toDouble()),
      ],
  ];
}

/// Where a point of the shard file is in the picture.
_Spot _shardSpot(_Stage stage, PaneState pane, double x, double z) {
  final cos = math.cos(pane.angle);
  final sin = math.sin(pane.angle);
  return stage.spot(x * cos - z * sin, pane.depth, x * sin + z * cos);
}

/// The share of these shards' edges with a bright line half way along, for
/// edges that are inside the pane and on the screen.
///
/// The line lies on the inner side of the 0.025 m bevel. This picture is so
/// small that the line can be thinner than a pixel, so it need not be white.
double _brightEdges(
  _Stage stage,
  ByteData image,
  PaneState pane,
  List<List<_Corner>> shards,
  Iterable<int> ids,
) {
  var seen = 0;
  var found = 0;
  for (final id in ids) {
    final outline = shards[id];
    for (var i = 0; i < outline.length; i++) {
      final a = outline[i];
      final b = outline[(i + 1) % outline.length];
      final x = (a.x + b.x) / 2;
      final z = (a.z + b.z) / 2;
      if (math.sqrt(x * x + z * z) > 2.5) continue;
      final along = math.sqrt(math.pow(b.x - a.x, 2) + math.pow(b.z - a.z, 2));
      final (acrossX, acrossZ) = ((a.z - b.z) / along, (b.x - a.x) / along);
      final spots = [
        for (final side in [-0.02, 0.0, 0.02])
          _shardSpot(stage, pane, x + acrossX * side, z + acrossZ * side),
      ];
      if (spots.any(
        (s) => s.x < 2 || s.y < 2 || s.x > _width - 3 || s.y > _height - 3,
      )) {
        continue;
      }
      seen++;
      final near = [
        for (final spot in spots)
          for (var dx = -1; dx <= 1; dx++)
            for (var dy = -1; dy <= 1; dy++)
              pixel(image, spot.x.round() + dx, spot.y.round() + dy, _width),
      ];
      if (near.any((p) => p.take(3).reduce(math.min) > 180)) found++;
    }
  }
  expect(seen, greaterThan(8));
  return found / seen;
}

/// How different two colours look: their distance in OKLab, as for the gems in
/// docs/style-old.md. Under 0.02 is hard to see.
double _distance(List<double> a, List<double> b) {
  List<double> lab(List<double> rgb) {
    num light(double v) =>
        v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4);
    final [r, g, b] = [for (final v in rgb) light(v)];
    final [l, m, s] = [
      for (final v in [
        0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b,
        0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b,
        0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b,
      ])
        math.pow(v, 1 / 3).toDouble(),
    ];
    return [
      0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
      1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
      0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    ];
  }

  final (p, q) = (lab(a), lab(b));
  var sum = 0.0;
  for (var i = 0; i < 3; i++) {
    sum += (p[i] - q[i]) * (p[i] - q[i]);
  }
  return math.sqrt(sum);
}

void main() {
  if (!setUpGpuTests('scripted run')) return;

  void stageTest(String name, Future<void> Function(_Stage stage) body) =>
      testWidgets(name, (tester) async {
        final stage = _Stage(tester);
        await stage.open();
        await body(stage);
      });

  stageTest('the shaft is in the colours of world 1', (stage) async {
    stage.playTo(60);
    final image = await stage.draw('start');
    final look = WorldLook.of(world: 1, room: 1);
    final brightness = <double>[];
    for (final (x, y) in [(180, 40), (180, 740), (8, 390), (351, 390)]) {
      final p = pixel(image, x, y, _width);
      // Light, baked shadow and fog only change how much of the two colours of
      // the world is there. The light on the edges adds a little of its own.
      final fit = _mixOf(p, look.wall.color, look.wall.shadeColor);
      expect(fit.miss, lessThan(3), reason: '$p $fit');
      expect(fit.main, inInclusiveRange(-0.06, 1), reason: '$p $fit');
      // The light on the edges takes from this share, as both are blue. The
      // colours of world 12 would need less than -1 of it.
      expect(fit.dark, inInclusiveRange(-0.25, 1.1), reason: '$p $fit');
      // These places are not in deep shadow, where only 0.2 would be left.
      expect(fit.main + fit.dark, inInclusiveRange(0.4, 1.15), reason: '$p');
      brightness.add(fit.main + fit.dark);

      // The check can tell worlds apart: brown is not a mix of these blues.
      final brown = WorldLook.of(world: 3, room: 1).wall;
      final wrong = _mixOf(p, brown.color, brown.shadeColor);
      expect(wrong.miss, greaterThan(10), reason: '$p $wrong');
    }
    expect(brightness.reduce(math.max), greaterThan(0.7));
  });

  // The background shows blue through any hole. The walls have none in them.
  gpuTest('no gap shows between the sections of the shaft', () async {
    final renderer = WatchedRenderer();
    final models = await WellModels.load(renderer);
    final shaft = Shaft(renderer, models, ItemLooks.ball);
    const red = SceneLook(
      color: Color(0xFFFF0000),
      finish: SceneFinish.wall,
      edgeColor: Color(0xFFFF0000),
    );
    const size = 720;
    for (final camera in [0.0, 3.0, 47.0, 1002.0, 2999.0]) {
      renderer.placeCamera(depth: camera);
      shaft.draw(camera, red);
      final batch = SceneBatch()..fogEnd = 200;
      for (final wall in renderer.walls(models)) {
        batch.addUnit(SingleUnit(wall, red));
      }
      final height = camera % SceneSpace.originStep;
      final image = await render(
        batch,
        size: size,
        height: -height,
        fieldOfView: 75,
      );
      // The far end of the last section is a hole 54 m or more away.
      const hole = size / 2 / 0.767 * 3.6 / 53 + 2;
      var blue = 0;
      for (var y = 0; y < size; y++) {
        for (var x = 0; x < size; x++) {
          final (dx, dy) = (x - size / 2, y - size / 2);
          if (dx * dx + dy * dy < hole * hole) continue;
          if (pixel(image, x, y, size)[2] > 8) blue++;
        }
      }
      expect(blue, 0, reason: 'camera at $camera m');
    }
  });

  stageTest('an empty shaft darkens smoothly to the dark colour', (
    stage,
  ) async {
    for (final world in [1, 3]) {
      stage.sim = FakeSim()..state.world = world;
      final image = await stage.draw('empty_w0$world');
      final dark = WorldLook.of(world: world, room: 1).fog;

      /// How far a ring of the picture is from the dark colour, from 0 to 3.
      double brightness(int radius) {
        var sum = 0.0;
        for (var i = 0; i < 360; i++) {
          final angle = i * math.pi / 180;
          final p = pixel(
            image,
            (_width / 2 + radius * math.cos(angle)).round(),
            (_height / 2 + radius * math.sin(angle)).round(),
            _width,
          );
          sum += (p[0] + p[1] + p[2]) / 255 - dark.r - dark.g - dark.b;
        }
        return sum / 360;
      }

      // The wall is 9, 15, 25 and 38 m down at these distances.
      final rings = [
        for (final r in [170, 100, 60, 40]) brightness(r),
      ];
      for (var i = 1; i < rings.length; i++) {
        expect(rings[i], lessThan(rings[i - 1] * 0.85), reason: '$rings');
      }
      expect(rings.last, greaterThan(0), reason: '$rings');
      expect(brightness(5), closeTo(0, 0.02));
    }
  });

  stageTest('gems, balls and the power-up are where the state says', (
    stage,
  ) async {
    // The first gem is in front of all glass.
    stage.playTo(100);
    await stage.draw();
    final gem = stage.sim.state.gems.first;
    final gemSlot = stage.renderer
        .showing(stage.models.gem(gem.kind))
        .reduce((a, b) => placeOf(a).y < placeOf(b).y ? a : b);
    final gemPlace = stage.spot(gem.x, gem.depth, gem.z);
    final gemChange = await stage.without([gemSlot]);
    _expectNear(gemChange, gemPlace, 8);
    expect(gemChange.right - gemChange.left, inInclusiveRange(20, 80));
    final amber = pixel(
      await stage.picture(),
      gemPlace.x.round(),
      gemPlace.y.round(),
      _width,
    );
    expect(amber[0], greaterThan(130));
    expect(amber[1], inInclusiveRange(amber[2] + 40, amber[0]));
    // The light at its heart adds at most 0.25 of white.
    expect(amber[2], inInclusiveRange(10, 105));

    // Its ball is on the way.
    stage.playTo(130);
    await stage.draw('ball_and_gem');
    final ball = stage.sim.state.balls.singleWhere((b) => b.active);
    final ballChange = await stage.without(
      stage.renderer.showing(stage.models.ball),
    );
    _expectNear(ballChange, stage.spot(ball.x, ball.depth, ball.z), 3);
    expect(
      ballChange.right - ballChange.left,
      closeTo(0.3 * stage.scaleAt(ball.depth), 5),
    );

    // Before a ball hides it.
    stage.playTo(405);
    await stage.draw('power_up');
    final item = stage.sim.state.powerUps.single;
    final feather = stage.renderer.showing(stage.models.powerUp(item.kind));
    _expectNear(
      await stage.without(feather),
      stage.spot(item.x, item.depth, item.z),
      6,
    );
  });

  stageTest('a whole pane fills the shaft at its depth', (stage) async {
    stage.playTo(100);
    await stage.draw();
    final pane = stage.sim.state.panes.first;
    final whole = stage.renderer
        .showing(stage.models.pane(pane.type))
        .reduce((a, b) => placeOf(a).y < placeOf(b).y ? a : b);
    final change = await stage.without([whole]);
    _expectNear(change, (x: _width / 2, y: _height / 2), 2);
    final across = 6 * stage.scaleAt(pane.depth);
    expect(change.right - change.left, closeTo(across, 6), reason: '$change');
    expect(change.bottom - change.top, closeTo(across, 6), reason: '$change');
  });

  stageTest('cracks and broken edges follow the shard file and the angle', (
    stage,
  ) async {
    final shards = _outlines(1);
    final thickShards = _outlines(1, type: 'thick');
    double white(ByteData image, PaneState pane, Iterable<int> ids) =>
        _brightEdges(
          stage,
          image,
          pane,
          pane.type == PaneType.thick ? thickShards : shards,
          ids,
        );
    final all = [for (var id = 0; id < shards.length; id++) id];
    PaneState thick() =>
        stage.sim.state.panes.firstWhere((p) => p.type == PaneType.thick);

    stage.playTo(655);
    // With jagged edges, a pixel in a few more places is bright by chance: 0.13
    // of them, not under 0.1.
    final smooth = SmoothBackend.enabled && SmoothBackend.supported;
    expect(
      white(await stage.draw('thick_whole'), thick(), all),
      lessThan(smooth ? 0.1 : 0.15),
    );
    stage.playTo(685);
    expect(thick().hitsLeft, 1);
    expect(
      white(await stage.draw('thick_cracked'), thick(), all),
      greaterThan(0.9),
    );

    // From the start again: pane 2 loses its middle and two shards more.
    stage.scene.restart();
    stage
      ..sim = ScriptedGameSim(stage.balance)
      ..playTo(340);
    final image = await stage.draw('partly_broken');
    final pane = stage.sim.state.panes.firstWhere((p) => !p.isWhole);
    final left = all.where((id) => !pane.isReleased(id));
    expect(left, hasLength(12));
    expect(white(image, pane, left), greaterThan(0.9));
    final change = await stage.without(stage.renderer.inPlace);
    expect(change.count, greaterThan(20000));
    final middle = await stage.without(
      stage.renderer.showing(stage.models.brokenPane(PaneType.flat, 1)),
    );
    expect(middle.count, greaterThan(1000), reason: 'flying shards');
    expect(middle.bottom - middle.top, lessThan(change.bottom - change.top));
  });

  for (final pattern in [1, 2, 3, 4]) {
    stageTest('flat pattern $pattern draws its own shards', (stage) async {
      const released = [0, 1, 5];
      final sim = FakeSim((state) {
        state.panes.single.released.addAll(released);
        return const [
          PaneBroken(
            paneId: 1,
            type: PaneType.flat,
            cause: BreakCause.ball,
            releasedShards: released,
            x: 0,
            depth: 9,
            z: 0,
          ),
        ];
      });
      final pane = FakePane(id: 1, depth: 9, angle: 0.8, pattern: pattern);
      sim.state.panes.add(pane);
      // Without the glints, which cover the tips of the shards at the hit.
      stage.scene.reducedMotion = true;
      stage
        ..sim = sim
        ..playTo(1);
      // The released shards are still where they were in this picture.
      final image = await stage.draw('pattern_$pattern');

      for (var other = 1; other <= 4; other++) {
        final outlines = _outlines(other);
        final share = _brightEdges(stage, image, pane, outlines, [
          for (var id = 0; id < outlines.length; id++) id,
        ]);
        expect(
          share,
          other == pattern ? greaterThan(0.95) : lessThan(0.7),
          reason: 'the edges of pattern $other',
        );
      }

      final outlines = _outlines(pattern);
      final inPlace = stage.renderer.inPlace;
      final flying = stage.renderer.showing(
        stage.models.brokenPane(PaneType.flat, pattern),
      );
      expect(flying.map((p) => int.parse(p.name.substring(6))), released);
      expect(inPlace, hasLength(outlines.length - released.length));
      final all = [...inPlace, ...flying];
      for (final part in all) {
        // Alone, because what is missing changes the order of the rest.
        for (final other in all) {
          other.visible = identical(other, part);
        }
        final spots = [
          for (final corner in outlines[int.parse(part.name.substring(6))])
            _shardSpot(stage, pane, corner.x, corner.z),
        ];
        final xs = spots.map((s) => s.x);
        final ys = spots.map((s) => s.y);
        final change = await stage.without([part]);
        final reason = '${part.name}: $change';
        expect(change.left, closeTo(xs.reduce(math.min), 3), reason: reason);
        expect(change.right, closeTo(xs.reduce(math.max), 3), reason: reason);
        expect(change.top, closeTo(ys.reduce(math.min), 3), reason: reason);
        expect(change.bottom, closeTo(ys.reduce(math.max), 3), reason: reason);
      }
    });
  }

  stageTest('a crash sends shards ahead of the camera', (stage) async {
    stage.playTo(1319);
    await stage.draw('before_crash');
    stage.playTo(1326);
    await stage.draw('crash');
    stage.scene.reducedMotion = true;
    stage.playTo(1335);
    await stage.draw('after_crash');
    expect(stage.scene.liveShards, greaterThanOrEqualTo(17));
    final change = await stage.without(
      stage.renderer.showing(stage.models.brokenPane(PaneType.flat, 1)),
    );
    // All over the screen.
    expect(change.count, greaterThan(_width * _height ~/ 5));
    expect(change.right - change.left, greaterThan(_width * 0.9));
    expect(change.bottom - change.top, greaterThan(_height * 0.8));
  });

  stageTest('only the gem that needs it has a white rim', (stage) async {
    final sim = FakeSim();
    sim.state.gems.addAll([
      FakeGem(id: 1, depth: 5, z: -1.2),
      FakeGem(id: 2, depth: 5, kind: GemKind.jade),
      FakeGem(id: 3, depth: 5, z: 1.2, kind: GemKind.star),
    ]);
    stage.sim = sim;

    /// White pixels around each gem.
    Future<List<int>> white(int world) async {
      sim.state.world = world;
      final image = await stage.draw('rim_w$world');
      return [
        for (final gem in sim.state.gems)
          () {
            final at = stage.spot(gem.x, gem.depth, gem.z);
            var count = 0;
            for (var y = at.y.round() - 60; y < at.y + 60; y++) {
              for (var x = at.x.round() - 60; x < at.x + 60; x++) {
                if (_isWhite(pixel(image, x, y, _width))) count++;
              }
            }
            return count;
          }(),
      ];
    }

    for (final (world, rimmed) in [
      (1, null),
      (2, 1),
      (4, 1),
      (11, 2),
      (12, 0),
    ]) {
      final counts = await white(world);
      for (var i = 0; i < 3; i++) {
        expect(
          counts[i],
          // Without a rim, only a flash on a facet is white.
          i == rimmed ? inInclusiveRange(200, 3000) : lessThan(60),
          reason: 'world $world: $counts',
        );
      }
    }
  });

  stageTest('3,000 m down things look the same as at the top', (stage) async {
    FakeSim at(double depth) => FakeSim()
      ..state.cameraDepth = depth
      ..state.previousCameraDepth = depth
      ..state.panes.add(FakePane(id: 1, depth: depth + 9)..released.add(0))
      ..state.gems.add(FakeGem(id: 1, depth: depth + 6, x: 1));
    // Without the walls, because every section has its own shape and turn.
    Future<ByteData> withoutShaft() {
      stage.scene.draw(stage.sim.state, 1);
      final shaft = [
        ...stage.renderer.walls(stage.models),
        ...stage.renderer.props(stage.models),
      ];
      for (final part in shaft) {
        part.fade = 0;
      }
      return stage.picture();
    }

    stage.sim = at(0);
    final top = await withoutShaft();
    stage.scene.restart();
    stage.sim = at(3000);
    expect(_Change(top, await withoutShaft()).count, 0);
  });

  stageTest('glass is clear to see in every world, and gems behind it too', (
    stage,
  ) async {
    /// The mean of a circle of the picture, or of a small square around [at].
    List<double> mean(ByteData image, {double radius = 0, _Spot? at}) {
      final middle = at ?? (x: _width / 2, y: _height / 2);
      final sum = [0.0, 0.0, 0.0];
      var count = 0;
      void add(double x, double y) {
        final p = pixel(image, x.round(), y.round(), _width);
        for (var c = 0; c < 3; c++) {
          sum[c] += p[c] / 255;
        }
        count++;
      }

      if (at == null) {
        for (var i = 0; i < 360; i++) {
          final angle = i * math.pi / 180;
          add(
            middle.x + radius * math.cos(angle),
            middle.y + radius * math.sin(angle),
          );
        }
      } else {
        for (var i = 0; i < 25; i++) {
          add(middle.x + i % 5 - 2, middle.y + i ~/ 5 - 2);
        }
      }
      return [for (final value in sum) value / count];
    }

    /// Panes and gem are this far below the camera.
    Future<ByteData> look(
      int world,
      List<double> panes, {
      double? gem,
      GemKind kind = GemKind.amber,
      double camera = 0,
    }) {
      final sim = FakeSim();
      sim.state
        ..world = world
        ..cameraDepth = camera
        ..previousCameraDepth = camera;
      for (final (id, depth) in panes.indexed) {
        sim.state.panes.add(FakePane(id: id, depth: camera + depth));
      }
      if (gem != null) {
        sim.state.gems.add(
          FakeGem(id: 9, depth: camera + gem, z: 1, kind: kind),
        );
      }
      stage.scene.restart();
      stage.sim = sim;
      return stage.draw();
    }

    // The sections of the shaft differ, so this looks from several places.
    const cameras = [0.0, 8.0, 16.0, 24.0, 32.0, 40.0];
    const depths = [10.0, 20.0, 30.0, 45.0];
    for (var world = 1; world <= stage.balance.worldCount; world++) {
      // For each depth, then for the body and the stripe of a near pane.
      final found = List.generate(depths.length + 2, (_) => <double>[]);
      for (final camera in cameras) {
        final bare = await look(world, const [], camera: camera);
        for (final (i, depth) in depths.indexed) {
          // Well inside the edge, where only the body of the pane is seen.
          final radius = 0.8 * 3 * stage.scaleAt(camera + depth);
          final pane = await look(world, [depth], camera: camera);
          found[i].add(
            _distance(mean(bare, radius: radius), mean(pane, radius: radius)),
          );
        }

        // So near that its edge is off the screen: it must still be noticed,
        // by its body and even more by its stripe, and not wash out the well.
        final near = await look(world, const [3], camera: camera);
        found[4].add(
          _distance(mean(bare, radius: 150), mean(near, radius: 150)),
        );
        var stripe = 0.0;
        for (var i = 0; i < 170; i++) {
          final at = (x: _width / 2 + i, y: _height / 2 + i);
          stripe = math.max(
            stripe,
            _distance(mean(bare, at: at), mean(near, at: at)),
          );
        }
        found[5].add(stripe);
      }
      final least = [for (final values in found) values.reduce(math.min)];
      final average = [
        for (final values in found)
          values.reduce((a, b) => a + b) / values.length,
      ];
      String text(List<double> values) =>
          values.map((v) => v.toStringAsFixed(3)).join(' ');
      debugPrint(
        'pane against wall, world $world, at 10, 20, 30 and 45 m, then body '
        'and stripe at 3 m: average ${text(average)}, least ${text(least)}',
      );
      // Rule R1 needs 30 m of clear view. Fog hides glass further away.
      expect(least.take(3).reduce(math.min), greaterThan(0.08));
      expect(least[3], greaterThan(0.06));
      expect(least[4], greaterThan(0.05));
      for (final (i, body) in found[4].indexed) {
        expect(found[5][i], greaterThan(body * 1.3));
      }
    }

    const depth = 20.0;
    final gems = <double>[];
    for (final panes in [
      const <double>[],
      const [12.0],
      const [8.0, 12.0, 16.0],
      const [3.0, 8.0, 12.0, 16.0],
    ]) {
      final without = await look(1, panes);
      final at = stage.spot(0, depth, 1);
      gems.add(
        _distance(
          mean(without, at: at),
          mean(await look(1, panes, gem: depth), at: at),
        ),
      );
    }
    debugPrint(
      'amber gem in world 1 behind 0, 1, 3 and 4 panes: '
      '${gems.map((v) => v.toStringAsFixed(3)).join(' ')}',
    );
    expect(gems[1], greaterThan(0.38));
    expect(gems[2], greaterThan(0.2));
    expect(gems[3], greaterThan(0.13));
  });

  stageTest('there are limits for the gems of every world', (stage) async {
    expect(_gemLimits, hasLength(stage.balance.worldCount));
  });

  // A test for each world: together they can take longer than the ten minutes
  // that one test has, on a busy computer.
  for (final (i, limits) in _gemLimits.indexed) {
    final world = i + 1;
    stageTest('every gem stands out in world $world', (stage) async {
      final sim = FakeSim();
      const facetsTurn = [0, 20, 40, 60, 80, 100];

      /// How far the pixels of a gem are from what is behind it, on average
      /// over the whole gem and several turns of it.
      Future<double> contrast(ByteData behind, double depth) async {
        final at = stage.spot(0, depth, 1);
        final reach = (0.5 * stage.scaleAt(depth)).ceil();
        var sum = 0.0;
        var count = 0;
        for (final step in facetsTurn) {
          sim.state.step = step;
          final image = await stage.draw();
          for (var y = at.y.round() - reach; y <= at.y.round() + reach; y++) {
            for (var x = at.x.round() - reach; x <= at.x.round() + reach; x++) {
              final p = pixel(behind, x, y, _width);
              final q = pixel(image, x, y, _width);
              final most = [for (var c = 0; c < 3; c++) (p[c] - q[c]).abs()]
                  .reduce(math.max);
              if (most < 6) continue;
              sum += _distance(
                [for (var c = 0; c < 3; c++) p[c] / 255],
                [for (var c = 0; c < 3; c++) q[c] / 255],
              );
              count++;
            }
          }
        }
        expect(count, greaterThan(0));
        return sum / count;
      }

      for (final (depth, panes, least) in [
        (10.0, const <double>[], limits.near),
        (20.0, const <double>[], limits.far),
        (35.0, const <double>[], limits.far),
        (20.0, const [8.0, 12.0, 16.0], limits.behind),
      ]) {
        stage.scene.restart();
        stage.sim = sim;
        sim.state
          ..world = world
          ..step = 0;
        sim.state.gems.clear();
        sim.state.panes
          ..clear()
          ..addAll([
            for (final (id, depth) in panes.indexed)
              FakePane(id: id, depth: depth),
          ]);
        final behind = await stage.draw();
        final found = <double>[];
        for (final kind in GemKind.values) {
          stage.scene.restart();
          sim.state.gems
            ..clear()
            ..add(FakeGem(id: 9, depth: depth, z: 1, kind: kind));
          found.add(await contrast(behind, depth));
        }
        final where =
            'world $world, $depth m away behind ${panes.length} panes';
        debugPrint(
          'amber, jade and star gem in $where: '
          '${found.map((v) => v.toStringAsFixed(3)).join(' ')}',
        );
        for (final kind in GemKind.values) {
          expect(
            found[kind.index],
            greaterThanOrEqualTo(least[kind.index]),
            reason: '${kind.name} in $where',
          );
        }
      }
    });
  }

  stageTest('glints burst from the hit, for one more draw call', (stage) async {
    for (final cause in BreakCause.values) {
      final event = PaneBroken(
        paneId: 1,
        type: PaneType.flat,
        cause: cause,
        releasedShards: const [],
        x: 0.8,
        depth: cause == BreakCause.ball ? 9 : 0.5,
        z: -0.6,
      );
      final sim = FakeSim((state) => state.step == 1 ? [event] : const []);
      // The pool finds the pane, but it is too far away to be drawn.
      sim.state.panes.add(FakePane(id: 1, depth: 90));
      stage.scene.restart();
      stage
        ..sim = sim
        ..playTo(6);
      await stage.draw();
      final calls = stage.renderer.stats.drawCalls;
      final glints = stage.renderer.glints;
      expect(glints, hasLength(cause == BreakCause.ball ? 12 : 24));
      final change = await stage.without(glints);
      expect(change.count, inInclusiveRange(100, _width * _height ~/ 25));
      if (cause == BreakCause.ball) {
        _expectNear(change, stage.spot(event.x, event.depth, event.z), 25);
      }
      for (final part in glints) {
        part.visible = false;
      }
      await stage.picture();
      expect(calls - stage.renderer.stats.drawCalls, 1);
    }
  });

  if (_pictures != '') {
    stageTest('pictures of the run in worlds 1 and 3', (stage) async {
      for (final world in [1, 3]) {
        stage.scene.restart();
        stage.sim = ScriptedGameSim(stage.balance);
        for (final step in [60, 130, 215, 340, 425, 655, 685, 1000, 1326]) {
          stage.playTo(step);
          stage.scene.draw(InWorld(world, stage.sim.state), 1);
          await stage.picture('run_w0${world}_$step');
        }
        // Right after a ball breaks glass, and right after a crash.
        for (final cause in BreakCause.values) {
          stage.scene.restart();
          stage.sim = ScriptedGameSim(stage.balance);
          var broken = false;
          while (!broken) {
            final events = stage.sim.step();
            stage.scene.afterStep(stage.sim.state, events);
            broken = events.whereType<PaneBroken>().any(
              (event) => event.cause == cause,
            );
          }
          final first = stage.sim.state.step;
          for (final later in [0, 2, 4, 6, 9, 12, 15, 18]) {
            stage.playTo(first + later);
            stage.scene.draw(InWorld(world, stage.sim.state), 1);
            await stage.picture('break_w0${world}_${cause.name}_+$later');
          }
        }
        // Gems at 20 m behind no glass, and behind one and three panes.
        // The fourth is so near that its edge is off the screen.
        for (final panes in [0, 1, 3, 4]) {
          final sim = FakeSim()..state.world = world;
          for (var i = 0; i < panes; i++) {
            sim.state.panes.add(
              FakePane(
                id: i,
                depth: panes == 1
                    ? 12
                    : i == 3
                    ? 3
                    : 8.0 + 4 * i,
              ),
            );
          }
          for (final kind in GemKind.values) {
            sim.state.gems.add(
              FakeGem(
                id: 10 + kind.index,
                depth: 20,
                x: 1.3 * (kind.index - 1),
                kind: kind,
              ),
            );
          }
          stage.scene.restart();
          stage.sim = sim;
          await stage.draw('stack_w0${world}_$panes');
        }
        // Close enough to see how each thing catches the light.
        final near = FakeSim();
        near.state
          ..world = world
          ..panes.add(FakePane(id: 1, depth: 11, pattern: 2)..released.add(0))
          ..gems.addAll([
            FakeGem(id: 1, depth: 4, x: -0.8, z: -1.4),
            FakeGem(id: 2, depth: 4, x: 0.8, z: -1.4, kind: GemKind.jade),
            FakeGem(id: 3, depth: 4, z: -2.2, kind: GemKind.star),
            FakeGem(id: 4, depth: 24, x: -1.5),
            FakeGem(id: 5, depth: 45, x: 1.5, kind: GemKind.jade),
            FakeGem(id: 6, depth: 54, x: -1.5, z: 1.5),
          ]);
        for (final (i, x, depth) in [(0, -0.4, 2.6), (1, 0.4, 3.5)]) {
          near.state.balls[i]
            ..active = true
            ..x = x
            ..previousX = x
            ..z = 0.9
            ..previousZ = 0.9
            ..depth = depth
            ..previousDepth = depth;
        }
        stage.scene.restart();
        stage.sim = near;
        await stage.draw('near_w0$world');
      }
    });
    stageTest('pictures of props, and of panes that cross niches', (
      stage,
    ) async {
      for (final world in [1, 3]) {
        var made = 0;
        for (var number = 1; made < 4; number++) {
          final sim = FakeSim()..state.world = world;
          void cameraAt(double depth) => sim.state
            ..cameraDepth = depth
            ..previousCameraDepth = depth;
          cameraAt(number * 6);
          stage.scene.restart();
          stage.sim = sim;
          stage.scene.draw(sim.state, 1);
          final prop = stage.renderer
              .props(stage.models)
              .where((p) => placeOf(p).y ~/ 6 == number)
              .firstOrNull;
          if (prop == null) continue;
          made++;
          final place = placeOf(prop);
          // Nearer if it is above or below the middle, where more is seen.
          final away = place.z.abs() > place.x.abs() ? 5.0 : 9.5;
          cameraAt(place.y - away);
          sim.state.panes.add(FakePane(id: 1, depth: place.y - 0.4));
          await stage.draw('niche_w0${world}_${made}_pane');
          sim.state.panes.clear();
          await stage.draw('niche_w0${world}_$made');
        }
      }
    });
  }

  stageTest('stays inside the limits for the whole run', (stage) async {
    var calls = 0;
    var triangles = 0;
    var callsAt = 0;
    var trianglesAt = 0;
    while (stage.sim.state.phase == RunPhase.playing) {
      stage.playTo(math.min(1800, stage.sim.state.step + 5));
      stage.scene.draw(stage.sim.state, 1);
      await stage._tester.pump(const Duration(milliseconds: 16));
      final stats = stage.renderer.stats;
      if (stats.drawCalls > calls) {
        calls = stats.drawCalls;
        callsAt = stage.sim.state.step;
      }
      if (stats.triangles > triangles) {
        triangles = stats.triangles;
        trianglesAt = stage.sim.state.step;
      }
    }
    debugPrint(
      'most draw calls $calls at step $callsAt, '
      'most triangles $triangles at step $trianglesAt',
    );
    expect(calls, inInclusiveRange(30, 200));
    expect(triangles, inInclusiveRange(16000, 60000));
  });
}

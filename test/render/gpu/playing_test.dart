// The view of a real run on a GPU: taps, warming up, and a picture that fails.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Canvas, PictureRecorder;

import 'package:flame/game.dart' show Game, GameWidget;
import 'package:flame_3d/core.dart' show Vector2, Vector3;
import 'package:flame_3d/graphics.dart' show GpuBuffer;
import 'package:flame_3d/resources.dart' show Surface, Vertex;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/screens/room_runs.dart';
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_view.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import 'harness.dart';

/// Cannot be drawn.
class _BadSurface extends Surface {
  _BadSurface()
    : super(
        vertices: [
          for (final (x, z) in [(0.0, 0.0), (1.0, 0.0), (0.0, 1.0)])
            Vertex(position: Vector3(x, 0, z), texCoord: _zero),
        ],
        indices: [0, 1, 2],
      );

  static final Vector2 _zero = Vector2.zero();

  @override
  GpuBuffer createResource() => throw StateError('no memory');
}

void main() {
  if (!setUpGpuTests('a real run')) return;

  final balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  final runs = RoomRuns(balance, [
    for (final pattern in WellModels.flatPatterns)
      ShardLayout.parse(
        File('assets/models/glass_flat_break_0$pattern.json')
            .readAsStringSync(),
      ),
  ], File(RoomRuns.roomPath).readAsStringSync());
  final key = GlobalKey();
  // A file cached in one test never arrives in the next one.
  setUp(rootBundle.clear);

  Future<void> show(
    WidgetTester tester, {
    SceneRenderer? renderer,
    VoidCallback? onFailed,
    GameSim? sim,
  }) async {
    sim ??= runs.start(3);
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: WellView(
          key: ObjectKey(sim),
          sim: sim,
          renderer: renderer,
          onEvents: (_) {},
          onFailed: onFailed,
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
  }

  Future<void> frames(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
  }

  Future<ByteData> picture(WidgetTester tester) async {
    final data = await tester.runAsync<ByteData?>(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      return await image.toByteData();
    });
    return data!;
  }

  // First, while no model is loaded yet.
  testWidgets('a load that never answers can be started again', (tester) async {
    const path = 'assets/models/test_ring.glb';
    final messenger = tester.binding.defaultBinaryMessenger;
    final renderer = Flame3dSceneRenderer();
    await tester.runAsync(() async {
      var stuck = true;
      // Reads files as Flutter's own handler for tests does. That one cannot
      // be put back.
      messenger.setMockMessageHandler('flutter/assets', (message) async {
        if (stuck) await Completer<void>().future;
        final name = Uri.decodeFull(
          utf8.decode(message!.buffer.asUint8List(message.offsetInBytes)),
        );
        final folder = Platform.environment['UNIT_TEST_ASSETS']!;
        final file = File('$folder/$name');
        return file.existsSync()
            ? ByteData.sublistView(file.readAsBytesSync())
            : null;
      });
      var answered = false;
      unawaited(renderer.loadModel(path).then((_) => answered = true));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(answered, isFalse);
      stuck = false;
      renderer.abandonLoading();
      await renderer.loadModel(path).timeout(const Duration(seconds: 5));
    });
  });

  /// A notch and a bar for gestures, and two kinds of screen.
  for (final (size, ratio) in const [
    (Size(360, 780), 1.0),
    (Size(393, 851), 2.75),
  ]) {
    testWidgets('a tap throws a ball at the pixel touched, at $size x $ratio', (
      tester,
    ) async {
      final insets = FakeViewPadding(top: 40 * ratio, bottom: 24 * ratio);
      tester.view
        ..devicePixelRatio = ratio
        ..physicalSize = size * ratio
        ..padding = insets
        ..viewPadding = insets;
      addTearDown(tester.view.reset);
      final width = size.width.round();
      final height = size.height.round();

      Future<ByteData> after(Offset? tap) async {
        await show(tester);
        await frames(tester, 5);
        if (tap != null) await tester.tapAt(tap);
        await frames(tester, 16);
        return await picture(tester);
      }

      final without = await after(null);
      for (final tap in [
        Offset(size.width * 0.5, size.height * 0.5),
        Offset(size.width * 0.8, size.height * 0.4),
        Offset(size.width * 0.35, size.height * 0.7),
      ]) {
        // The same run, but for the ball.
        final image = await after(tap);
        var count = 0;
        var x = 0.0;
        var y = 0.0;
        for (var py = 0; py < height; py++) {
          for (var px = 0; px < width; px++) {
            final p = pixel(image, px, py, width);
            final q = pixel(without, px, py, width);
            var most = 0;
            for (var c = 0; c < 3; c++) {
              most = math.max(most, (p[c] - q[c]).abs());
            }
            if (most < 6) continue;
            count++;
            x += px + 0.5;
            y += py + 0.5;
          }
        }
        expect(count, inInclusiveRange(100, 1500), reason: 'one ball');
        expect(
          (Offset(x / count, y / count) - tap).distance,
          lessThan(8),
          reason: 'tapped $tap, the ball is at ${x / count}, ${y / count}',
        );
      }
    });
  }

  testWidgets('a crash shakes the very next picture, and the shaft still fills '
      'it', (tester) async {
    const size = Size(360, 780);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    final width = size.width.round();
    final height = size.height.round();

    /// The picture [later] frames after step 5, which crashes or not.
    Future<ByteData> after(int later, {required bool crash}) async {
      final sim = FakeSim(
        (state) => crash && state.step == 5
            ? const [
                Crashed(
                  paneId: 1,
                  type: PaneType.flat,
                  ballsLost: 8,
                  ballsLeft: 9,
                ),
              ]
            : const [],
      );
      await show(tester, sim: sim);
      while (sim.state.step < 5) {
        await frames(tester, 1);
      }
      await frames(tester, later);
      return await picture(tester);
    }

    int changed(ByteData a, ByteData b) {
      var count = 0;
      for (var i = 0; i < a.lengthInBytes; i += 4) {
        for (var c = 0; c < 3; c++) {
          if ((a.getUint8(i + c) - b.getUint8(i + c)).abs() < 6) continue;
          count++;
          break;
        }
      }
      return count;
    }

    final calm = await after(0, crash: false);
    final dark = WorldLook.of(world: 1, room: 1).dark;
    final outside = [
      for (final part in [dark.r, dark.g, dark.b]) (part * 255).round(),
      255,
    ];
    for (final later in [0, 1, 2, 3, 6]) {
      final image = await after(later, crash: true);
      expect(changed(image, calm), greaterThan(1000), reason: '$later later');
      for (var y = 0; y < height; y++) {
        for (final x in [0, width - 1]) {
          expect(pixel(image, x, y, width), isNot(near(outside)));
        }
      }
      for (var x = 0; x < width; x++) {
        for (final y in [0, height - 1]) {
          expect(pixel(image, x, y, width), isNot(near(outside)));
        }
      }
    }
    expect(changed(await after(30, crash: true), calm), 0);
  });

  gpuTest('warming up draws every shape before a run needs it', () async {
    final renderer = Flame3dSceneRenderer();
    final models = await WellView.prepare(renderer);
    final loaded = [
      models.wall,
      models.ball,
      models.pane(PaneType.flat),
      models.gem(GemKind.amber),
      models.powerUp(PowerUpKind.rain),
      for (final pattern in WellModels.flatPatterns)
        models.brokenPane(PaneType.flat, pattern),
    ].cast<LoadedModel>();
    for (final model in loaded) {
      expect(model.warm, isTrue);
      final surfaces = [
        for (final shape in model.shapes) shape.surface,
        if (model.shapes.length > 1) model.joined!,
      ];
      for (final surface in surfaces) {
        expect(surface.recreateResource, isFalse, reason: 'on the GPU');
      }
    }
  });

  gpuTest('warming up draws rims too', () async {
    final renderer = Flame3dSceneRenderer();
    await WellView.prepare(renderer);
    final models = [
      for (final name in ['item_ball_01', 'glass_flat_break_01'])
        await renderer.loadModel('assets/models/$name.glb') as LoadedModel,
    ];
    var draws = 0;
    for (final model in models) {
      model.warm = false;
      // Each shape with its rim, and all together from both sides.
      draws += model.shapes.length * 2 + (model.shapes.length > 1 ? 2 : 0);
    }
    renderer.warmUp();
    expect(renderer.warmUpDraws, draws);
  });

  testWidgets('a picture that cannot be drawn ends the run, and the next one '
      'is drawn', (tester) async {
    var failures = 0;
    final renderer = Flame3dSceneRenderer();
    await show(tester, renderer: renderer, onFailed: () => failures++);
    await frames(tester, 5);
    expect(failures, 0);
    final models = (await tester.runAsync(() => WellModels.load(renderer)))!;
    // Drawn by hand, because Flutter hides what a failure leaves behind.
    final game = tester
        .widget<GameWidget<Game>>(
          find.byWidgetPredicate((widget) => widget is GameWidget<Game>),
        )
        .game!;
    final broken = LoadedModel([
      ModelShape(
        name: 'broken',
        surface: _BadSurface(),
        restTransform: (models.ball as LoadedModel).shapes.first.restTransform,
      ),
    ]);
    renderer
        .addSlots(1, broken, const SceneLook(color: Color(0xFFFF0000)))
        .single
      ..moveTo(x: 0, depth: 5, z: 0)
      ..visible = true;
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)..save();
    game.render(canvas);
    expect(canvas.getSaveCount(), 2, reason: 'as it was before');
    recorder.endRecording().dispose();
    await frames(tester, 3);
    expect(tester.takeException(), isStateError);
    expect(failures, 1);
    await frames(tester, 3);
    expect(tester.takeException(), isNull);

    await show(tester, onFailed: () => failures++);
    await frames(tester, 5);
    expect(tester.takeException(), isNull);
    expect(failures, 1);
    final image = await picture(tester);
    // Not one plain colour: the shaft is there.
    final width =
        tester.view.physicalSize.width ~/ tester.view.devicePixelRatio;
    expect({
      for (var x = 5; x < 200; x += 5) '${pixel(image, x, 50, width)}',
    }, hasLength(greaterThan(2)));
  });
}

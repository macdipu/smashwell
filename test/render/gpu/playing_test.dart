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
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell/render/well/well_view.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../open_world/kits.dart';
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

  /// What happened in the run that is shown.
  final events = <GameEvent>[];

  Future<void> show(
    WidgetTester tester, {
    SceneRenderer? renderer,
    VoidCallback? onFailed,
    KitLibrary? kits,
  }) async {
    final sim = runs.start(3);
    events.clear();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: WellView(
          key: ObjectKey(sim),
          sim: sim,
          seed: 3,
          renderer: renderer,
          kits: kits,
          onEvents: (now, _) => events.addAll(now),
          onFailed: onFailed,
        ),
      ),
    );
    Future<void> wait(int milliseconds) async {
      await tester.runAsync(
        () => Future<void>.delayed(Duration(milliseconds: milliseconds)),
      );
      // Takes no time of the run.
      await tester.pump();
    }

    await wait(300);
    if (kits == null) return;
    // On a busy PC a kit takes longer. Until then only haze is shown.
    final watch = Stopwatch()..start();
    bool isHere() => kits.turned(sim.state.world) != null;
    while (!isHere() && watch.elapsed < KitLibrary.loadLimit) {
      await wait(20);
    }
    expect(isHere(), isTrue);
    // Lets the view hear of it.
    await wait(20);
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

  bool isHit(GameEvent event) => switch (event) {
    PaneBroken(:final cause) => cause == BreakCause.ball,
    PaneCracked() || GemBroken() || PowerUpCollected() => true,
    _ => false,
  };

  /// A notch and a bar for gestures, and two kinds of screen.
  /// The turned world is one too.
  for (final (size, ratio, slope) in const [
    (Size(360, 780), 1.0, null),
    (Size(393, 851), 2.75, null),
    (Size(360, 780), 1.0, 0.0),
    (Size(393, 851), 2.75, 10.0),
  ]) {
    final land = slope == null ? '' : ' over land at a slope of $slope';
    testWidgets('a tap throws a ball at the pixel touched, at $size x $ratio'
        '$land', (tester) async {
      final insets = FakeViewPadding(top: 40 * ratio, bottom: 24 * ratio);
      tester.view
        ..devicePixelRatio = ratio
        ..physicalSize = size * ratio
        ..padding = insets
        ..viewPadding = insets;
      addTearDown(tester.view.reset);
      final width = size.width.round();
      final height = size.height.round();

      Future<void> showAndTap(Offset? tap) async {
        await show(
          tester,
          kits: slope == null
              ? null
              : KitLibrary(BorrowedKits.allTurned(slope: slope)),
        );
        await frames(tester, 5);
        if (tap != null) await tester.tapAt(tap);
      }

      Future<ByteData> after(Offset? tap, [int count = 16]) async {
        await showAndTap(tap);
        await frames(tester, count);
        return await picture(tester);
      }

      /// Where the only ball is, by what it changes in the picture.
      (Offset, int) ballIn(ByteData image, ByteData without) {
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
        return (Offset(x / count, y / count), count);
      }

      final without = await after(null);
      for (final tap in [
        Offset(size.width * 0.5, size.height * 0.5),
        Offset(size.width * 0.8, size.height * 0.4),
        Offset(size.width * 0.35, size.height * 0.7),
      ]) {
        // The same run, but for the ball.
        final image = await after(tap);
        final (ball, count) = ballIn(image, without);
        expect(count, inInclusiveRange(100, 1500), reason: 'one ball');
        final reason = 'tapped $tap, the ball is at $ball';
        if (slope == null) {
          expect((ball - tap).distance, lessThan(8), reason: reason);
          continue;
        }
        // Over land it is on its way in an arc, straight over the place that
        // was tapped.
        final most =
            BorrowedKits.allTurned(slope: slope).turned[1]!.mostRise /
            math.tan(75 * math.pi / 360) *
            size.height /
            2;
        // A tap far out meets the wall of the shaft before any glass. Instead
        // of that bounce the ball bends inwards all the way, so it is a little
        // nearer to the middle by now, and never further out.
        final isFarOut = (tap.dx / size.width - 0.5).abs() > 0.25;
        final inwards = (ball.dx - tap.dx) * (size.width / 2 - tap.dx).sign;
        expect(
          isFarOut ? inwards : (ball.dx - tap.dx).abs(),
          isFarOut ? inInclusiveRange(-2, 12) : lessThan(8),
          reason: reason,
        );
        expect(
          tap.dy - ball.dy,
          inInclusiveRange(-8, most + 8),
          reason: reason,
        );
      }
      if (slope == null) return;
      // It comes down where the tap was: there it is in the last picture before
      // it hits the glass. These taps meet no wall, and no gem hides the ball.
      for (final tap in [
        Offset(size.width * 0.5, size.height * 0.5),
        Offset(size.width * 0.52, size.height * 0.53),
      ]) {
        await showAndTap(tap);
        var steps = 0;
        while (!events.any(isHit)) {
          expect(steps, lessThan(150), reason: 'tapped $tap');
          await frames(tester, 1);
          steps++;
        }
        final (ball, pixels) = ballIn(
          await after(tap, steps - 1),
          await after(null, steps - 1),
        );
        final reason = 'tapped $tap, hits after $steps steps at $ball';
        debugPrint(reason);
        expect(pixels, greaterThan(5), reason: reason);
        expect((ball - tap).distance, lessThan(4), reason: reason);
      }
    });
  }

  gpuTest('warming up draws every shape before a run needs it', () async {
    final renderer = Flame3dSceneRenderer();
    final models = await WellView.prepare(renderer);
    final loaded = [
      for (final wall in models.walls) wall.model,
      ...models.props,
      models.ball,
      models.glints,
      models.obstacles.door,
      models.obstacles.button,
      models.obstacles.rods,
      models.obstacles.openingRing,
      models.obstacles.thickLine,
      ...models.obstacles.heartLines,
      models.obstacles.linkLines,
      models.obstacles.linkMarks,
      models.obstacles.dust,
      for (final kind in GemKind.values) ...[
        models.gem(kind),
        models.brokenGem(kind),
      ],
      for (final kind in PowerUpKind.values) models.powerUp(kind),
      for (final type in PaneType.values)
        if (models.patterns(type).isNotEmpty) ...[
          models.pane(type),
          for (final pattern in models.patterns(type))
            models.brokenPane(type, pattern),
        ],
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

    // The scene makes no shapes of its own, which would still be cold.
    WellScene(
      renderer,
      models,
      Balance.parse(File('assets/config/balance.json').readAsStringSync()),
    );
    renderer
      ..warmUpDraws = 0
      ..warmUp();
    expect(renderer.warmUpDraws, 0);
  });

  gpuTest('warming up draws rims and every finish too', () async {
    final renderer = Flame3dSceneRenderer();
    await WellView.prepare(renderer);
    final models = [
      for (final name in ['item_ball_01', 'glass_flat_break_01'])
        await renderer.loadModel('assets/models/$name.glb') as LoadedModel,
    ];
    // Every finish as a solid, and see-through from both sides, but glass,
    // metal, gems, sparks, halos, scenery, sky and the three finishes of things
    // by day only from the near one.
    var draws = SceneFinish.values.length * 3 - 10;
    for (final model in models) {
      model.warm = false;
      // Each shape with its rim, and all together as glass.
      draws += model.shapes.length * 2 + (model.shapes.length > 1 ? 1 : 0);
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
    final ball =
        (await tester.runAsync(
              () => renderer.loadModel('assets/models/item_ball_01.glb'),
            ))!
            as LoadedModel;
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
        restTransform: ball.shapes.first.restTransform,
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

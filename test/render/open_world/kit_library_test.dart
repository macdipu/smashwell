import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/kit.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/scene_renderer.dart';

import '../well/fake_renderer.dart';
import 'kits.dart';

class _Uploads extends FakeRenderer {
  final List<SceneModel> sent = [];

  /// The most copies of a model that fit into a draw call here.
  int most = 32;

  @override
  void upload(SceneModel model, {int copies = 1}) {
    sent.add(model);
    if (copies > most) throw StateError('too large');
  }
}

void main() {
  late _Uploads renderer;
  late BorrowedKits source;
  late KitLibrary kits;

  setUp(() {
    renderer = _Uploads();
    source = BorrowedKits({2, 3, 4});
    kits = KitLibrary(source);
  });

  void uploadAll() {
    for (var i = 0; i < 40; i++) {
      kits.uploadOne(renderer);
    }
  }

  test('the only open world of the app is world 2', () {
    expect(KitLibrary.made, {2});
    // Without the switch for tests.
    if (const String.fromEnvironment('KIT') == '') {
      expect(
        [
          for (var world = 0; world <= 24; world++)
            if (KitLibrary.shared.has(world)) world,
        ],
        [2],
      );
    }
  });

  test('a folder says itself which kits it has', () {
    expect(FolderKits(kitFolder).worlds, {2});
  });

  test(
    'one model goes to the GPU in a frame, and then the kit is ready',
    () async {
      kits.want(renderer, {2});
      expect(kits[2], isNull);
      await kits.settled(2);
      expect(kits[2], isNull);
      for (var sent = 1; sent <= 9; sent++) {
        kits.uploadOne(renderer);
        expect(renderer.sent, hasLength(sent));
        expect(kits[2], sent < 9 ? isNull : isNotNull);
      }
      kits.uploadOne(renderer);
      expect(renderer.sent, hasLength(9));
      expect(renderer.sent, kits[2]!.all);
    },
  );

  test('asking again reads nothing, and what is not wanted is freed', () async {
    for (var frame = 0; frame < 5; frame++) {
      kits.want(renderer, {2, 3});
    }
    await kits.settled(2);
    await kits.settled(3);
    uploadAll();
    expect(kits.loaded, {2, 3});
    expect(source.files, hasLength(20));
    kits.want(renderer, {3, 1});
    expect(kits.loaded, {3});
    expect(kits[2], isNull);
    expect(source.files, hasLength(20));
  });

  test('a kit that arrives too late is dropped', () async {
    final gate = Completer<void>();
    source.gate = gate.future;
    kits.want(renderer, {2});
    final settled = kits.settled(2);
    kits.want(renderer, {1});
    gate.complete();
    await settled;
    expect(kits.loaded, isEmpty);
  });

  test(
    'a world whose kit cannot be read is walled until the next run',
    () async {
      final errors = <FlutterErrorDetails>[];
      final report = FlutterError.onError;
      FlutterError.onError = errors.add;
      addTearDown(() => FlutterError.onError = report);
      source.broken.add(3);
      await kits.prepare(renderer, 3);
      FlutterError.onError = report;
      expect(errors, hasLength(1));
      expect(kits.has(3), isFalse);
      expect(kits.has(2), isTrue);
      final read = source.files.length;
      kits.want(renderer, {3});
      expect(source.files, hasLength(read));

      source.broken.clear();
      kits.forgetFailures();
      await kits.prepare(renderer, 3);
      expect(kits[3], isNotNull);
    },
  );

  testWidgets('a kit that takes too long counts as failed', (tester) async {
    final errors = <FlutterErrorDetails>[];
    final report = FlutterError.onError;
    source.gate = Completer<void>().future;
    kits.want(renderer, {2});
    FlutterError.onError = errors.add;
    await tester.pump(KitLibrary.loadLimit);
    FlutterError.onError = report;
    expect(errors.single.exception, isA<TimeoutException>());
    expect(kits.has(2), isFalse);
  });

  test('a frame too large to be joined walls its world, once', () async {
    final errors = <FlutterErrorDetails>[];
    final report = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = report);
    renderer.most = OpenKit.framesTogether - 1;
    kits.want(renderer, {2});
    await kits.settled(2);
    uploadAll();
    expect(errors.single.exception, isStateError);
    expect(kits.has(2), isFalse);
    expect(kits.loaded, isEmpty);
    // The ground and the frame.
    expect(renderer.sent, hasLength(2));
    kits.want(renderer, {2, 3});
    await kits.settled(3);
    expect(kits.loaded, {3}, reason: 'the others still load');
  });

  test('the kit where runs begin stays, all others are freed', () async {
    kits.enter(renderer);
    await kits.prepare(renderer, 2);
    final kit = kits[2];
    kits.want(renderer, {4, 3});
    await kits.settled(3);
    await kits.settled(4);
    uploadAll();
    expect(kits.loaded, {2, 3, 4});
    kits.leave(renderer);
    expect(kits.loaded, {2});
    final read = source.files.length;
    await kits.prepare(renderer, 2);
    expect(kits[2], same(kit));
    expect(source.files, hasLength(read));
    // A run from another world.
    await kits.prepare(renderer, 1);
    expect(kits.loaded, isEmpty);
  });

  test('only the first run of the app may wait long', () {
    expect(kits.enter(1), KitLibrary.loadLimit);
    kits.leave(1);
    expect(kits.enter(2), KitLibrary.againLimit);
    expect(KitLibrary.againLimit, lessThan(const Duration(seconds: 1)));
  });

  testWidgets('a run that was replaced does not wall the next one', (
    tester,
  ) async {
    final gate = Completer<void>();
    source.gate = gate.future;
    const limit = KitLibrary.againLimit;
    unawaited(kits.prepare(renderer, 2, limit: limit));
    await tester.pump(limit ~/ 2);
    final second = kits.prepare(renderer, 2, limit: limit);
    // The limit of the first run is over, that of the second is not.
    await tester.pump(limit * 0.6);
    expect(kits.has(2), isTrue);
    gate.complete();
    await tester.runAsync(() => second);
    expect(kits[2], isNotNull);
  });

  test('preparing a walled world does nothing', () async {
    await kits.prepare(renderer, 1);
    await kits.prepare(renderer, 0);
    expect(source.files, isEmpty);
  });

  test('names in the plan are in the order of the models', () async {
    await kits.prepare(renderer, 2);
    final kit = kits[2]!;
    expect(kit.marks, hasLength(3));
    expect(kit.things, hasLength(4));
    expect(kit.marks.first.halos, hasLength(3));
    expect(kit.things.last.halos, hasLength(1));
    expect(kit.things.last.model, same(kit.all.last));
    expect(kit.plan.models.indexOf(KitPlan.markName(1)), 2);
  });
}

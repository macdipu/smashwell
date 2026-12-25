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

  @override
  void upload(SceneModel model) => sent.add(model);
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

  test('the app has no open world until a kit is approved', () {
    expect(KitLibrary.made, isEmpty);
    // Without the switch for tests.
    if (const String.fromEnvironment('KIT') == '') {
      expect(KitLibrary.shared.isEmpty, isTrue);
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

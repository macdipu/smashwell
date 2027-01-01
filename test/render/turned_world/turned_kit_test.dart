// The files of the turned world, and that its style is that of the style file.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/kit.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/turned_world/turned_kit.dart';
import 'package:smashwell/render/turned_world/turned_style.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../open_world/kits.dart';
import '../well/fake_renderer.dart';

Color _colour(Object? text) =>
    Color(0xFF000000 | int.parse((text! as String).substring(1), radix: 16));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final daylight =
      (jsonDecode(File('tools/assets/style.json').readAsStringSync())
              as Map<String, dynamic>)['daylight']
          as Map<String, dynamic>;
  final placeFile = File('$kitFolder/w01_place.json').readAsStringSync();

  test('the style of every turned world is that of the style file', () {
    for (final MapEntry(key: world, value: style) in TurnedStyle.made.entries) {
      final own =
          (daylight['worlds']
                  as Map<String, dynamic>)['w${'$world'.padLeft(2, '0')}']
              as Map<String, dynamic>;
      final sun = own['sun'] as Map<String, dynamic>;
      final sky = own['sky'] as Map<String, dynamic>;
      expect(style.slopeDegrees, own['slope']);
      expect(style.sunHeightDegrees, sun['elevation']);
      expect(style.sunTurnDegrees, sun['azimuth']);
      expect(style.skyTop, _colour(sky['top']));
      expect(style.skyMiddle, _colour(sky['middle']));
      expect(style.skyHorizon, _colour(sky['horizon']));
      expect(
        style.haze,
        _colour((own['haze'] as Map<String, dynamic>)['colour']),
      );
    }
  });

  test('the things of play by day are those of the style file', () {
    final play = daylight['play'] as Map<String, dynamic>;
    Map<String, dynamic> part(String name) =>
        play[name] as Map<String, dynamic>;
    final glass = part('glass');
    final bodies = glass['bodies'] as Map<String, dynamic>;
    for (final (type, name) in [
      (PaneType.flat, 'glass'),
      (PaneType.thick, 'thick'),
      (PaneType.frosted, 'frosted'),
    ]) {
      final body = bodies[name] as Map<String, dynamic>;
      for (final look in [DayLooks.glass(type), DayLooks.shard(type)]) {
        expect(look.color.withAlpha(255), _colour(body['colour']));
        expect(look.color.a, closeTo(body['opacity'] as num, 0.003));
      }
    }
    const look = DayLooks.flatGlass;
    expect(look.edgeColor, _colour(glass['line']));
    expect(look.shadeColor, _colour(glass['darkLine']));
    expect(look.rim!.brightWidth, glass['lineM']);
    expect(look.rim!.darkWidth, glass['darkLineM']);
    for (final (name, look) in [
      ('ball', DayLooks.ball),
      ('freeBall', DayLooks.freeBall),
    ]) {
      expect(look.color, _colour(part(name)['bright']));
      expect(look.shadeColor, _colour(part(name)['dark']));
    }
    expect(DayLooks.rimColor, _colour(part('rim')['day']));
    expect(DayLooks.rimWidth, part('rim')['widthM']);
  });

  test('the list of world 1 names files that are there', () {
    final plan = TurnedPlan.parse(placeFile);
    expect(plan.models, hasLength(3 + 2 + 8 + 3));
    expect(plan.models.toSet(), hasLength(plan.models.length));
    for (final name in plan.models) {
      expect(
        File('$kitFolder/${KitPlan.fileName(1, '$name.glb')}').existsSync(),
        isTrue,
        reason: name,
      );
    }
  });

  test('a list with a mistake is refused', () {
    Map<String, dynamic> file() =>
        jsonDecode(placeFile) as Map<String, dynamic>;
    for (final (what, spoil) in <(String, void Function(Map<String, dynamic>))>[
      ('no ground', (own) => own['grounds'] = 0),
      ('no paint', (own) => (own['paints'] as Map).remove('hold')),
      (
        'three colours',
        (own) {
          ((own['paints'] as Map)['ground'] as List).removeLast();
        },
      ),
      (
        'too many copies',
        (own) {
          ((own['pieces'] as List).first as Map)['copies'] = 33;
        },
      ),
    ]) {
      final own = file();
      spoil(own);
      expect(
        () => TurnedPlan.parse(jsonEncode(own)),
        throwsFormatException,
        reason: what,
      );
    }
  });

  test('pieces that would appear in front of the haze are refused', () async {
    final renderer = FakeRenderer();
    final own = jsonDecode(placeFile) as Map<String, dynamic>;
    ((own['pieces'] as List).first as Map)['metresApart'] = 2;
    final plan = TurnedPlan.parse(jsonEncode(own));
    final models = await renderer.readLand([
      for (final _ in plan.models)
        File('$kitFolder/w01_place.json').readAsBytesSync(),
    ]);
    expect(
      () => TurnedKit(1, TurnedStyle.snowVillage, plan, models),
      throwsFormatException,
    );
  });

  test('the library reads turned land beside open worlds', () async {
    final renderer = FakeRenderer();
    final source = BorrowedKits.ofGame();
    final kits = KitLibrary(source)..want(renderer, {1, 2});
    await kits.allSettled();
    for (var i = 0; i < 40; i++) {
      kits.uploadOne(renderer);
    }
    expect(kits.has(1), isTrue);
    expect(kits.turned(1)!.all, hasLength(16));
    expect(kits.turnedStyle(1), TurnedStyle.snowVillage);
    expect(kits[1], isNull);
    expect(kits.turned(2), isNull);
    expect(kits.turnedStyle(2), isNull);
    expect(kits[2], isNotNull);
    expect(kits.has(3), isFalse);
    // If it cannot be read, the world is a well as it was.
    kits.want(renderer, const {});
    source.broken.add(1);
    final errors = <Object>[];
    final report = FlutterError.onError;
    FlutterError.onError = (details) => errors.add(details.exception);
    await kits.prepare(renderer, 1);
    FlutterError.onError = report;
    expect(errors, hasLength(1));
    expect(kits.has(1), isFalse);
    expect(kits.turnedStyle(1), isNull);
  });

  test('pieces share the draw calls that their copies need', () async {
    final kit = await readTurnedKit(FakeRenderer());
    expect(kit.copiesOf(kit.grounds.first), 1);
    expect(kit.copiesOf(kit.pieces.first), kit.plan.pieces.first.copies);
    expect(kit.copiesOf(kit.gates.last), TurnedKit.gatesTogether);
  });

  test('the game shows it only with the switch', () {
    if (const bool.hasEnvironment('TURNED')) return;
    expect(TurnedStyle.ofBuild, isEmpty);
    expect(KitLibrary.shared.turnedStyle(1), isNull);
    expect(KitLibrary.shared.has(1), isFalse);
  });

  test('day glass needs its lines', () {
    for (final type in PaneType.values) {
      final look = DayLooks.glass(type);
      expect(look.finish, SceneFinish.rimmedGlass);
      expect(look.rim, isNotNull);
    }
  });
}

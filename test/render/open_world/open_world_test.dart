import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart' show Vertex;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/mesh_surface.dart';
import 'package:smashwell/render/open_world/halo_pool.dart';
import 'package:smashwell/render/open_world/kit_file.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/open_world/open_colors.dart';
import 'package:smashwell/render/open_world/open_world.dart';
import 'package:smashwell/render/open_world/room_light.dart';
import 'package:smashwell/render/open_world/world_span.dart';
import 'package:smashwell/render/scene_mesh.dart';
import 'package:smashwell/render/scene_renderer.dart';

import '../well/fake_renderer.dart';
import '../well/fake_sim.dart';
import '../well/watched_renderer.dart';

/// One upright triangle, [height] metres high.
SceneMesh _mesh(double height) => SceneMesh(
  positions: Float32List.fromList([-1, 0, 0, 1, 0, 0.5, 0, height, 0]),
  normals: Float32List.fromList([0, 1, 0, 0, 1, 0, 0, 1, 0]),
  colors: Float32List.fromList([1, 0, 0, 0.5, 0.25, 0, 0, 1, 0]),
  indices: Uint16List.fromList([0, 1, 2]),
);

/// The same as a GLB file, with blue in [slot] of 255.
Uint8List _glb({int slot = 85, bool moved = false}) {
  final data = BytesBuilder()
    ..add(
      Float32List.fromList([
        ...[-1, 0, 0, 1, 0, 0.5, 0, 2, 0],
        ...[0, 1, 0, 0, 1, 0, 0, 1, 0],
      ]).buffer.asUint8List(),
    )
    ..add([255, 0, slot, 255, 128, 64, slot, 255, 0, 255, slot, 255])
    ..add([0, 0, 1, 0, 2, 0, 0, 0]);
  Map<String, Object> accessor(int view, int kind, int count, String type) => {
    'bufferView': view,
    'componentType': kind,
    'count': count,
    'type': type,
    if (kind == 5121) 'normalized': true,
  };
  var json = jsonEncode({
    'nodes': [
      {
        'mesh': 0,
        if (moved) 'translation': [1, 0, 0],
      },
    ],
    'meshes': [
      {
        'primitives': [
          {
            'attributes': {'POSITION': 0, 'NORMAL': 1, 'COLOR_0': 2},
            'indices': 3,
          },
        ],
      },
    ],
    'accessors': [
      accessor(0, 5126, 3, 'VEC3'),
      accessor(1, 5126, 3, 'VEC3'),
      accessor(2, 5121, 3, 'VEC4'),
      accessor(3, 5123, 3, 'SCALAR'),
    ],
    'bufferViews': [
      for (final (from, length) in [(0, 36), (36, 36), (72, 12), (84, 6)])
        {'byteOffset': from, 'byteLength': length},
    ],
  });
  json = json.padRight((json.length + 3) ~/ 4 * 4);
  final body = data.toBytes();
  Uint8List words(List<int> list) =>
      Uint32List.fromList(list).buffer.asUint8List();
  return Uint8List.fromList([
    ...words([0x46546C67, 2, 28 + json.length + body.length]),
    ...words([json.length, 0x4E4F534A]),
    ...utf8.encode(json),
    ...words([body.length, 0x004E4942]),
    ...body,
  ]);
}

class _Files extends CachingAssetBundle {
  bool broken = false;

  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
    key.endsWith('.json')
        ? utf8.encode('{"landmarks":2,"props":1,"goesOn":[1],"halos":{}}')
        : broken
        ? Uint8List(8)
        : _glb(),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a file of a kit', () {
    test('is read with its colours', () {
      final mesh = readKitModel(_glb());
      expect(mesh.positions, _mesh(2).positions);
      expect(mesh.indices, [0, 1, 2]);
      expect(mesh.colors[2], closeTo(1 / 3, 1e-6));
      expect(mesh.colors[3], closeTo(128 / 255, 1e-6));
      expect(mesh.high, 2);
    });

    test('is refused if it breaks a rule', () {
      expect(() => readKitModel(_glb(slot: 40)), throwsFormatException);
      expect(() => readKitModel(_glb(moved: true)), throwsFormatException);
      expect(() => readKitModel(Uint8List(30)), throwsFormatException);
    });
  });

  test('a mesh has the bytes that flame_3d would write', () {
    final mesh = _mesh(2);
    final vertex = Vertex(
      position: Vector3(1, 0, 0.5),
      texCoord: Vector2.zero(),
      color: const Color.from(alpha: 1, red: 0.5, green: 0.25, blue: 0),
      normal: Vector3(0, 1, 0),
      joints: Vector4(1, 0, 0, 0),
    );
    final both = MeshSurface.merge([MeshSurface(mesh), MeshSurface(mesh)]);
    expect(both.interleaved().sublist(4 * 20, 5 * 20), vertex.storage);
  });

  group('the library', () {
    test('holds only the kits near the camera', () async {
      final kits = KitLibrary(FakeRenderer(), bundle: _Files(), worlds: {2, 3});
      await kits.load(2);
      expect(kits.inMemory, [2]);
      kits.keep(2, 3);
      await kits.load(3);
      expect(kits.inMemory, [2, 3]);
      kits.keep(3, null);
      expect(kits.inMemory, [3]);
      await kits.load(5);
      expect(kits[5], isNull);
    });

    test('reports a bad kit once, and goes on without it', () async {
      final errors = <FlutterErrorDetails>[];
      final before = FlutterError.onError;
      FlutterError.onError = errors.add;
      addTearDown(() => FlutterError.onError = before);
      final kits = KitLibrary(
        FakeRenderer(),
        bundle: _Files()..broken = true,
        worlds: {2},
      );
      await kits.load(2);
      await kits.load(2);
      expect(kits[2], isNull);
      expect(errors, hasLength(1));
    });
  });

  test('worlds follow each other every six rooms', () {
    final state = FakeState()
      ..world = 2
      ..room = 3
      ..roomStartDepth = 960
      ..roomEndDepth = 1080;
    expect(WorldSpans.of(state), (world: 2, start: 720, end: 1440));
    expect(WorldSpans.after(state, repeats: false), 3);
    expect(WorldSpans.after(state, repeats: true), 2);
    state.world = 0;
    expect(WorldSpans.after(state, repeats: false), isNull);
  });

  test('colours and rooms are those of the style file', () {
    final style =
        (jsonDecode(File('tools/assets/style.json').readAsStringSync())
                as Map<String, dynamic>)['openWorlds']
            as Map<String, dynamic>;
    int hex(Object? color) =>
        0xFF000000 | int.parse((color! as String).substring(1), radix: 16);
    final worlds = (style['worlds'] as Map<String, dynamic>).values.toList();
    expect(OpenColors.all, hasLength(worlds.length));
    for (final (i, world) in worlds.cast<Map<String, dynamic>>().indexed) {
      final own = OpenColors.all[i];
      expect(
        [
          own.light,
          own.second,
          own.ground,
          own.ground2,
          own.haze,
        ].map((color) => color.toARGB32()),
        [
          for (final name in [
            'light',
            'second',
            'groundColour',
            'groundColour2',
            'haze',
          ])
            hex(world[name]),
        ],
      );
    }
    final rooms = (style['rooms'] as List).cast<Map<String, dynamic>>();
    for (final (i, room) in rooms.indexed) {
      final own = RoomLight.rooms[i];
      expect(
        [own.glow, own.second, own.landmarks, own.halos, own.points, own.props],
        [
          for (final name in [
            'glow',
            'second',
            'landmarks',
            'halos',
            'points',
            'props',
          ])
            room[name],
        ],
      );
    }
  });

  test('derived colours are those of looks.py', () {
    // Printed by glow_seen, kit_colours and gap_ring.
    String hex(Color color) =>
        color.toARGB32().toRadixString(16).substring(2).toUpperCase();
    final moss = OpenColors.of(2);
    expect(
      [
        moss.lightWide,
        moss.lightBright,
        moss.secondWide,
        moss.secondBright,
        moss.opening,
        moss.groundLook.edgeColor,
        moss.firstLook.color,
        moss.firstLook.shadeColor,
        moss.firstLook.edgeColor,
        moss.secondLook.color,
        moss.secondLook.edgeColor,
      ].map(hex),
      [
        ...['00755D', '50D9B4', '8C5500', '8C5500', '50D9B4', '0A5763'],
        ...['004853', '004142', '316354', '632E21', '6C5330'],
      ],
    );
    expect(hex(OpenColors.of(5).opening), 'FFCDB9');
  });

  group('halos', () {
    test('never go over their limits, and never jump', () {
      final renderer = WatchedRenderer();
      final model = renderer.mesh(_mesh(1));
      final pool = HaloPool(renderer, model);
      final slots = [...renderer.slots];
      final random = math.Random(3);
      final lights = [
        for (var i = 0; i < 200; i++)
          (
            x: random.nextDouble() * 10 - 5,
            depth: random.nextDouble() * 400,
            z: random.nextDouble() * 20 - 10,
            radius: 2 + random.nextDouble() * 3,
          ),
      ];
      var before = <double, double>{};
      var most = 0;
      for (var camera = 0.0; camera < 340; camera += 0.2) {
        pool.begin(camera: camera, slopeX: 0.33, slopeZ: 0.767, allowed: 8);
        for (final (i, light) in lights.indexed) {
          pool.offer(
            key: i,
            model: model,
            light: SceneLight.first,
            x: light.x,
            depth: light.depth,
            z: light.z,
            radius: light.radius,
            strength: 1,
          );
        }
        pool.end();
        expect(pool.share, lessThanOrEqualTo(HaloPool.shareTogether + 1e-9));
        final now = {
          for (final slot in slots)
            if (slot.visible) placeOf(slot).x: slot.fade,
        };
        most = math.max(most, now.length);
        if (camera > 0) {
          for (final x in {...now.keys, ...before.keys}) {
            expect(
              ((now[x] ?? 0) - (before[x] ?? 0)).abs(),
              lessThan(0.2),
              reason: 'at $camera',
            );
          }
        }
        before = now;
      }
      expect(most, inInclusiveRange(3, HaloPool.most));
    });
  });

  test('a world keeps out of the shaft and inside its pools', () {
    final renderer = WatchedRenderer();
    KitPiece piece(double height, {bool goesOn = false}) {
      final mesh = _mesh(height);
      return KitPiece(renderer.mesh(mesh), mesh, goesOn: goesOn);
    }

    final kit = OpenKit(
      ground: piece(1),
      frame: piece(0.1),
      landmarks: [piece(24, goesOn: true), piece(16), piece(16)],
      props: [piece(2), piece(1)],
    );
    final world = OpenWorld(renderer, kit, (world: 2, start: 720, end: 1440));
    expect(renderer.units.length, lessThanOrEqualTo(1 + 10 + 26 + 2 + 3));
    for (var camera = 720.0; camera < 1440; camera += 3) {
      world.draw(camera, clear: 1, seconds: 0);
      for (final slot in renderer.slots.skip(1)) {
        if (!slot.visible) continue;
        final at = slot.matrix.getTranslation();
        final away = math.sqrt(at.x * at.x + at.z * at.z);
        expect(away, greaterThan(OpenWorld.free + 1));
      }
    }
    world.remove();
    expect(renderer.units, isEmpty);
  });
}

// The baked shadow of a model, read from a file made here. Needs no GPU.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';

/// The numbers of glTF for the type of each value.
const _byte = 5121;
const _short = 5123;
const _float = 5126;

/// A box without a front and a back: two sides, a top and a bottom.
const _corners = [
  [-1.0, -3.0, 0.0],
  [1.0, -3.0, 0.0],
  [1.0, 3.0, 0.0],
  [-1.0, 3.0, 0.0],
  [-1.0, -3.0, 1.0],
  [1.0, -3.0, 1.0],
  [1.0, 3.0, 1.0],
  [-1.0, 3.0, 1.0],
];
const _triangles = [
  [0, 4, 7], [0, 7, 3], [1, 2, 6], [1, 6, 5], //
  [3, 7, 6], [3, 6, 2], [0, 1, 5], [0, 5, 4],
];

/// The red channel of each corner.
const _shades = [0.0, 0.2, 0.4, 0.6, 0.8, 1.0, 1.0, 1.0];

/// The box as a GLB file. [type] is that of its colours, which have [parts]
/// parts. Without a type it has no colours.
Uint8List _glb({int? type, int parts = 4}) {
  final data = BytesBuilder();
  final views = <Map<String, Object>>[];
  final accessors = <Map<String, Object>>[];
  void add(
    Uint8List bytes,
    int type,
    int count,
    String shape, {
    int? stride,
    bool normalized = false,
  }) {
    views.add({
      'buffer': 0,
      'byteOffset': data.length,
      'byteLength': bytes.length,
      'byteStride': ?stride,
    });
    accessors.add({
      'bufferView': views.length - 1,
      'componentType': type,
      'count': count,
      'type': shape,
      if (normalized) 'normalized': true,
    });
    data.add(bytes);
    while (data.length % 4 != 0) {
      data.addByte(0);
    }
  }

  final positions = Float32List.fromList([for (final c in _corners) ...c]);
  add(positions.buffer.asUint8List(), _float, 8, 'VEC3');
  final indices = Uint16List.fromList([for (final t in _triangles) ...t]);
  add(indices.buffer.asUint8List(), _short, 24, 'SCALAR');
  if (type != null) {
    final size = {_byte: 1, _short: 2, _float: 4}[type]!;
    // Every vertex starts at a multiple of 4 bytes, as glTF asks.
    final stride = (size * parts + 3) ~/ 4 * 4;
    final colors = ByteData(stride * 8);
    for (var i = 0; i < 8; i++) {
      for (var part = 0; part < parts; part++) {
        // The other parts must not count.
        final value = part == 0 ? _shades[i] : 0.5;
        final at = i * stride + part * size;
        switch (type) {
          case _byte:
            colors.setUint8(at, (value * 255).round());
          case _short:
            colors.setUint16(at, (value * 65535).round(), Endian.little);
          default:
            colors.setFloat32(at, value, Endian.little);
        }
      }
    }
    add(
      colors.buffer.asUint8List(),
      type,
      8,
      'VEC$parts',
      stride: stride,
      normalized: type != _float,
    );
  }
  final json = BytesBuilder()
    ..add(
      utf8.encode(
        jsonEncode({
          'asset': {'version': '2.0'},
          'scene': 0,
          'scenes': [
            {
              'nodes': [0],
            },
          ],
          'nodes': [
            {'mesh': 0, 'name': 'box'},
          ],
          'meshes': [
            {
              'primitives': [
                {
                  'attributes': {'POSITION': 0, if (type != null) 'COLOR_0': 2},
                  'indices': 1,
                },
              ],
            },
          ],
          'buffers': [
            {'byteLength': data.length},
          ],
          'bufferViews': views,
          'accessors': accessors,
        }),
      ),
    );
  while (json.length % 4 != 0) {
    json.addByte(0x20);
  }
  Uint8List words(List<int> values) =>
      Uint32List.fromList(values).buffer.asUint8List();
  final body = BytesBuilder()
    ..add(words([json.length, 0x4E4F534A]))
    ..add(json.toBytes())
    ..add(words([data.length, 0x004E4942]))
    ..add(data.toBytes());
  return (BytesBuilder()
        ..add(words([0x46546C67, 2, 12 + body.length]))
        ..add(body.toBytes()))
      .toBytes();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var files = 0;
  Future<ModelShape> load(Uint8List glb, {bool openEnds = false}) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMessageHandler(
            'flutter/assets',
            (_) async => ByteData.sublistView(glb),
          );
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));
    rootBundle.clear();
    // Every file needs its own name, because loaded models are kept.
    final model = await Flame3dSceneRenderer().loadModel(
      'assets/models/made_up_${files++}.glb',
      openEnds: openEnds,
    );
    return (model as LoadedModel).shapes.single;
  }

  test('the baked shadow is the red channel, in every number type', () async {
    for (final type in [_byte, _short, _float]) {
      for (final parts in [3, 4]) {
        final shape = await load(_glb(type: type, parts: parts));
        expect(shape.shades, hasLength(8), reason: 'type $type');
        for (final (i, shade) in _shades.indexed) {
          expect(
            shape.shades![i],
            closeTo(shade, 0.003),
            reason: 'type $type with $parts parts, corner $i',
          );
        }
        expect(shape.triangleCount, 8);
      }
    }
  });

  test('a model without vertex colours has no baked shadow', () async {
    expect((await load(_glb())).shades, isNull);
  });

  test('a shade leaves a vertex opaque', () {
    expect(ModelShape.shadeAsColor(0).a, 1);
    expect(ModelShape.shadeAsColor(0.3).r, closeTo(0.3, 1e-6));
  });

  test(
    'open ends leave out the flat top and bottom, and keep shades',
    () async {
      for (final type in [null, _short]) {
        final shape = await load(_glb(type: type), openEnds: true);
        expect(shape.triangleCount, 4);
        expect(shape.surface.positions, hasLength(8 * 3));
        expect(shape.shades, type == null ? isNull : hasLength(8));
      }
    },
  );
}

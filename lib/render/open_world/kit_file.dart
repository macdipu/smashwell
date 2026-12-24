import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:smashwell/render/scene_mesh.dart';

/// Reads one model of an open kit: a GLB file with one object, one material and
/// the layout of `COLOR_0` from docs/assets.md. flame_3d's own reader leaves the
/// colours out and cannot work in the background.
///
/// Throws a [FormatException] if the file is anything else.
SceneMesh readKitModel(Uint8List file) {
  final bytes = ByteData.sublistView(file);
  if (file.length < 20 || bytes.getUint32(0, Endian.little) != 0x46546C67) {
    throw const FormatException('not a GLB file');
  }
  Map<String, Object?>? json;
  ByteData? data;
  for (var at = 12; at + 8 <= file.length;) {
    final length = bytes.getUint32(at, Endian.little);
    final body = Uint8List.sublistView(file, at + 8, at + 8 + length);
    switch (bytes.getUint32(at + 4, Endian.little)) {
      case 0x4E4F534A:
        json = jsonDecode(utf8.decode(body)) as Map<String, Object?>;
      case 0x004E4942:
        data = ByteData.sublistView(body);
    }
    at += 8 + length;
  }
  if (json == null || data == null) {
    throw const FormatException('a part of the GLB file is missing');
  }
  return _Reader(json, data).read();
}

class _Reader {
  _Reader(this._json, this._data);

  final Map<String, Object?> _json;
  final ByteData _data;

  List<Map<String, Object?>> _list(Map<String, Object?> from, String key) =>
      ((from[key] ?? const <Object>[]) as List<Object?>).cast();

  SceneMesh read() {
    final meshes = _list(_json, 'meshes');
    final parts = [for (final mesh in meshes) ..._list(mesh, 'primitives')];
    if (parts.length != 1) {
      throw FormatException('one object with one material, not $parts');
    }
    for (final node in _list(_json, 'nodes')) {
      if (const [
        'translation',
        'rotation',
        'scale',
        'matrix',
      ].any(node.containsKey)) {
        throw FormatException('its place must be applied: $node');
      }
    }
    final part = parts.single;
    final attributes = part['attributes']! as Map<String, Object?>;
    int accessor(String name) => switch (attributes[name]) {
      final int number => number,
      _ => throw FormatException('there is no $name'),
    };
    final indices = switch (part['indices']) {
      final int number => _numbers(number, 1),
      _ => throw const FormatException('there are no indices'),
    };
    final colors = _numbers(accessor('COLOR_0'), 3);
    for (var i = 2; i < colors.length; i += 3) {
      final slot = colors[i] * 3;
      if ((slot - slot.roundToDouble()).abs() > 0.02) {
        throw FormatException('blue is no colour slot: ${colors[i]}');
      }
      colors[i] = slot.roundToDouble() / 3;
    }
    return SceneMesh(
      positions: _numbers(accessor('POSITION'), 3),
      normals: _numbers(accessor('NORMAL'), 3),
      colors: colors,
      indices: Uint16List.fromList([for (final i in indices) i.toInt()]),
    );
  }

  /// The first [size] numbers of each entry.
  Float32List _numbers(int number, int size) {
    final accessor = _list(_json, 'accessors')[number];
    final view = _list(_json, 'bufferViews')[accessor['bufferView']! as int];
    final count = accessor['count']! as int;
    final parts = const {
      'SCALAR': 1,
      'VEC2': 2,
      'VEC3': 3,
      'VEC4': 4,
    }[accessor['type']]!;
    final type = accessor['componentType']! as int;
    final wide = const {5121: 1, 5123: 2, 5125: 4, 5126: 4}[type];
    if (wide == null || parts < size) {
      throw FormatException('cannot read $accessor');
    }
    final stride = view['byteStride'] as int? ?? wide * parts;
    final start =
        (view['byteOffset'] as int? ?? 0) +
        (accessor['byteOffset'] as int? ?? 0);
    final full = accessor['normalized'] == true ? math.pow(2, 8 * wide) - 1 : 1;
    final all = Float32List(count * size);
    for (var i = 0; i < count; i++) {
      for (var k = 0; k < size; k++) {
        final at = start + i * stride + k * wide;
        all[i * size + k] =
            switch (type) {
              5121 => _data.getUint8(at),
              5123 => _data.getUint16(at, Endian.little),
              5125 => _data.getUint32(at, Endian.little),
              _ => _data.getFloat32(at, Endian.little),
            } /
            full;
      }
    }
    return all;
  }
}

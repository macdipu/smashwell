import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show FontLoader;

/// Loads the font of the phone. Tests have a font of plain blocks.
Future<void> loadRoboto() async {
  final loader = FontLoader('Roboto');
  for (final weight in ['regular', 'medium', 'bold', 'black']) {
    final file = File(
      '${Platform.environment['FLUTTER_ROOT']}'
      '/bin/cache/artifacts/material_fonts/roboto-$weight.ttf',
    );
    loader.addFont(
      Future.syncValue(ByteData.sublistView(file.readAsBytesSync())),
    );
  }
  await loader.load();
}

/// The family of [loadUnevenFont].
const unevenFont = 'Uneven';

/// Loads a font with digits of different widths, and digits of one width for
/// text that asks for tabular figures. Some phones have such a font. The digits
/// of Roboto and of the test font always have one width.
Future<void> loadUnevenFont() async {
  final loader = FontLoader(unevenFont)
    ..addFont(Future.syncValue(ByteData.sublistView(_unevenFont())));
  await loader.load();
}

/// A TrueType font with nothing but empty digits: glyphs 1 to 10 are 300 to
/// 750 wide, and glyphs 11 to 20, for tabular figures, are all 600 wide.
Uint8List _unevenFont() {
  const glyphs = 21;
  List<int> u16(List<int> values) => [
    for (final v in values) ...[(v >> 8) & 255, v & 255],
  ];
  List<int> u32(int v) => u16([v >> 16, v & 0xFFFF]);
  final tables = {
    'GSUB': u16([
      // Version, then where the scripts, the features and the lookups are.
      1, 0, 10, 30, 44,
      // One script with no languages of its own and one feature.
      1, 0x4446, 0x4C54, 8, 4, 0, 0, 0xFFFF, 1, 0,
      // The feature "tnum" with lookup 0.
      1, 0x746E, 0x756D, 8, 0, 1, 0,
      // One lookup that puts glyph + 10 for each of the glyphs 1 to 10.
      1, 4, 1, 0, 1, 8, 1, 6, 10, 2, 1, 1, 10, 0,
    ]),
    'cmap': u16([
      0, 1, 3, 1, 0, 12, //
      4, 32, 0, 4, 4, 1, 0, 0x39, 0xFFFF, 0, 0x30, 0xFFFF, //
      (1 - 0x30) & 0xFFFF, 1, 0, 0,
    ]),
    'glyf': u16([0, 0]),
    'head': [
      ...u32(0x10000), ...u32(0x10000), ...u32(0), ...u32(0x5F0F3CF5), //
      ...u16([0, 1000]), ...List.filled(16, 0),
      ...u16([0, 0, 750, 800, 0, 8, 2, 0, 0]),
    ],
    'hhea': u16([
      1, 0, 800, 0xFF38, 0, 750, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, glyphs, //
    ]),
    'hmtx': u16([
      500, 0, //
      for (var i = 0; i < 10; i++) ...[300 + 50 * i, 0],
      for (var i = 0; i < 10; i++) ...[600, 0],
    ]),
    'loca': u16(List.filled(glyphs + 1, 0)),
    'maxp': [
      ...u32(0x10000),
      ...u16([glyphs, ...List.filled(13, 0)]),
    ],
  };
  final head = [
    ...u32(0x10000),
    ...u16([tables.length, 128, 3, tables.length * 16 - 128]),
  ];
  final body = <int>[];
  final start = 12 + 16 * tables.length;
  for (final MapEntry(key: name, value: table) in tables.entries) {
    head
      ..addAll(name.codeUnits)
      ..addAll(u32(0))
      ..addAll(u32(start + body.length))
      ..addAll(u32(table.length));
    body.addAll(table);
    while (body.length % 4 != 0) {
      body.add(0);
    }
  }
  return Uint8List.fromList([...head, ...body]);
}

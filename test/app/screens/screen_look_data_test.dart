import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color, Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/screens/screen_look_data.dart';
import 'package:smashwell/l10n/app_localizations.dart';
import 'package:smashwell/render/open_world/endless_data.dart';

import '../oklch.dart';

typedef Json = Map<String, Object?>;

const _file = 'lib/app/screens/screen_look_data.dart';

/// Writes [_file] again after a change of the style file:
///
///     flutter test --dart-define=WRITE_LOOKS=true \
///         test/app/screens/screen_look_data_test.dart
///     bash tools/dart.sh format lib/app/screens/screen_look_data.dart
const _write = bool.fromEnvironment('WRITE_LOOKS');

Color _color(Object? hex) =>
    Color(0xFF000000 | int.parse((hex! as String).substring(1), radix: 16));

/// The colours of the screens of a world, by the rules of `open_screen` in
/// `tools/assets/lib/looks.py`.
int _screenColor(Json rules, Json world, String name) {
  final rule = rules[name]! as Json;
  double number(String key) => (rule[key]! as num).toDouble();
  final from = toOklch(_color(world[rule['from']]));
  final strength = from.strength * number('strength');
  return fromOklch(
    number('light'),
    strength < number('most') ? strength : number('most'),
    from.hue,
  ).toARGB32();
}

String _points(Object? points) => [
  for (final point in (points! as List<Object?>).cast<List<Object?>>())
    // No "-0.0".
    point.map((v) => (v! as num) == 0 ? 0 : v).join(','),
].join(' ');

void main() {
  final open =
      (jsonDecode(File('tools/assets/style.json').readAsStringSync())
              as Json)['openWorlds']!
          as Json;
  final rules = open['screens']! as Json;
  final worlds = (open['worlds']! as Json).map(
    (key, world) => MapEntry(key, world! as Json),
  );
  final expected = [
    for (final world in worlds.values)
      (
        light: _color(world['light']).toARGB32(),
        second: _color(world['second']).toARGB32(),
        ground: _color(world['groundColour']).toARGB32(),
        ground2: _color(world['groundColour2']).toARGB32(),
        haze: _color(world['haze']).toARGB32(),
        fill: _screenColor(rules, world, 'fill'),
        line: _screenColor(rules, world, 'line'),
        quietLine: _screenColor(rules, world, 'quietLine'),
        secondLine: _screenColor(rules, world, 'secondLine'),
        text: _screenColor(rules, world, 'text'),
        number: _screenColor(rules, world, 'number'),
        aspect: ((world['button']! as Json)['aspect']! as num).toDouble(),
        outline: _points((world['button']! as Json)['outline']),
        strokes: ((world['button']! as Json)['strokes']! as List<Object?>)
            .map(_points)
            .join(' / '),
      ),
  ];

  test('the looks are those of the style file', () {
    if (_write) {
      String hex(int color) =>
          '0x${color.toRadixString(16).toUpperCase().padLeft(8, '0')}';
      final text = StringBuffer('''
// Made from `openWorlds` in tools/assets/style.json. Do not edit it:
// test/app/screens/screen_look_data_test.dart checks it and can write it again.
// ignore_for_file: lines_longer_than_80_chars

/// The colours of a world, those of its screens, and its main button: the
/// outline as points from -1 to 1, its width for a height of 1, and thin extra
/// strokes, with a / between them.
typedef ScreenLookData = ({
  int light, int second, int ground, int ground2, int haze, int fill, int line,
  int quietLine, int secondLine, int text, int number, double aspect,
  String outline, String strokes,
});

/// World 1 first.
const List<ScreenLookData> screenLookData = [
''');
      for (final look in expected) {
        text.writeln(
          '(light: ${hex(look.light)}, second: ${hex(look.second)}, '
          'ground: ${hex(look.ground)}, ground2: ${hex(look.ground2)}, '
          'haze: ${hex(look.haze)}, fill: ${hex(look.fill)}, '
          'line: ${hex(look.line)}, quietLine: ${hex(look.quietLine)}, '
          'secondLine: ${hex(look.secondLine)}, text: ${hex(look.text)}, '
          'number: ${hex(look.number)}, aspect: ${look.aspect}, '
          "outline: '${look.outline}', strokes: '${look.strokes}',),",
        );
      }
      File(_file).writeAsStringSync('$text];\n');
      return;
    }
    expect(worlds.keys, [
      for (var i = 1; i <= 24; i++) 'w${'$i'.padLeft(2, '0')}',
    ]);
    expect(screenLookData, hasLength(expected.length));
    for (final (i, look) in expected.indexed) {
      expect(screenLookData[i], look, reason: 'world ${i + 1}');
    }
  });

  test('the names of the worlds are those of the style file', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    for (final (i, world) in worlds.values.indexed) {
      expect(l10n.worldName('w${i + 1}'), world['name']);
    }
    expect(l10n.worldName('w0'), 'Endless');
  });

  test('so are the words for endless worlds, and no two worlds have the same '
      'name', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final lights = ((open['endless']! as Json)['names']! as List<Object?>)
        .cast<String>();
    expect(lights, hasLength(EndlessData.lightNames.length));
    final names = <String>{
      for (final world in worlds.values) '${world['name']}',
    };
    for (final (i, light) in lights.indexed) {
      for (final (kit, world) in worlds.values.indexed) {
        final name = l10n.endlessWorldName(
          EndlessData.lightNames[i],
          'w${kit + 1}',
        );
        expect(name, '$light ${world['endlessName']}');
        expect(names.add(name), isTrue, reason: '$name is there twice');
      }
    }
    expect(names, hasLength(worlds.length * (lights.length + 1)));
  });
}

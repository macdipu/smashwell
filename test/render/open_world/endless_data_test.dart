import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

typedef _Json = Map<String, dynamic>;

const _file = 'lib/render/open_world/endless_data.dart';

/// Writes [_file] again after a change of the style file:
///
///     flutter test --dart-define=WRITE_ENDLESS=true \
///         test/render/open_world/endless_data_test.dart
///     bash tools/dart.sh format lib/render/open_world/endless_data.dart
const _write = bool.fromEnvironment('WRITE_ENDLESS');

String _number(Object? value) => '${(value! as num).toDouble()}';
String _numbers(Object? values) =>
    '[${(values! as List).map(_number).join(', ')}]';
String _range(Object? values) =>
    '(${(values! as List).map(_number).join(', ')})';

String _made(_Json style) {
  final open = style['openWorlds'] as _Json;
  final (walled, places) = (
    style['endless'] as _Json,
    open['endless'] as _Json,
  );
  final worlds = (style['worlds'] as _Json).values.cast<_Json>();
  final screens = open['screens'] as _Json;
  String named(_Json own, List<String> keys) {
    final parts = [for (final key in keys) '$key: ${_number(own[key] ?? 0)}'];
    return '(${parts.join(', ')})';
  }

  String limits(Object? own) =>
      named(own! as _Json, ['glass', 'gems', 'ball', 'powerUps']);

  final text = StringBuffer('''
// Made from `endless`, `openWorlds` and the limits beside them in
// tools/assets/style.json. Do not edit it:
// test/render/open_world/endless_data_test.dart checks it and can write it
// again.

/// How light and strong the colours of a walled well can be.
typedef EndlessBand = ({
  (double, double) light,
  (double, double) strength,
  (double, double) darkLight,
});

/// The least distance in OKLab from what is behind. 0 where there is no limit.
typedef EndlessLimits = ({
  double glass,
  double gems,
  double ball,
  double powerUps,
});

/// How a colour of the screens is made: from the light, the second light or the
/// haze of the world, in OKLCH.
typedef ScreenRule = ({
  String from,
  double light,
  double strength,
  double most,
});

/// The numbers by which a seed makes a world. `docs/style-old.md` says what
/// they mean, and `EndlessWorld` uses them.
abstract final class EndlessData {
  static const worldCount = ${worlds.length};
''');
  void line(String own) => text.writeln(own);
  void add(String name, String value) => line('static const $name = $value;');
  for (final key in ['runStream', 'worldStream', 'tries', 'guestPercent']) {
    add(key, '${walled[key]}');
  }
  line('static const List<int> kitSteps = ${walled['kitSteps']};');
  for (final key in [
    'hueFromLastWorld',
    'hueStep',
    'hueJitter',
    'darkHue',
    'accentFromMain',
  ]) {
    add(key, _number(walled[key]));
  }
  for (final key in [
    'darkStrength',
    'accentLight',
    'accentStrength',
    'fogBrightness',
  ]) {
    add(key, _range(walled[key]));
  }
  for (final key in ['darkTurns', 'accentTurns']) {
    add(key, _numbers(walled[key]));
  }
  line('static const List<EndlessBand> bands = [');
  for (final band in (walled['bands'] as _Json).values.cast<_Json>()) {
    line('(light: ${_range(band['light'])},');
    line('strength: ${_range(band['strength'])},');
    line('darkLight: ${_range(band['darkLight'])}),');
  }
  line('];\n\n/// Hues that must not be too dark or too light.');
  line('static const List<');
  line('({double hue, double within, double least, double most})');
  line('> zones = [');
  for (final zone in (walled['zones'] as List).cast<_Json>()) {
    line('${named(zone, ['hue', 'within', 'least', 'most'])},');
  }
  line('];\n\n/// Landmarks are borrowed only inside a family.');
  line('static const families = [');
  for (final world in worlds) {
    line("'${world['family']}',");
  }
  line('];\n\n// openWorlds.endless');
  for (final key in [
    'light',
    'strength',
    'secondLight',
    'secondStrength',
    'groundLight',
    'groundStrength',
    'hazeLight',
    'hazeStrength',
  ]) {
    add(key, _range(places[key]));
  }
  for (final key in ['secondTurns', 'groundTurns']) {
    add(key, _numbers(places[key]));
  }
  add('groundStep', _number(places['groundStep']));
  line(
    '\n/// Words for the light in the name of a world, as the translation file',
  );
  line(
    '/// calls them. Each has the same share of the hues, from [nameHueStart].',
  );
  line('static const lightNames = [');
  for (final name in (places['names'] as List).cast<String>()) {
    line("'${name.toLowerCase()}',");
  }
  line('];');
  add('nameHueStart', _number(walled['nameHueStart']));
  line('\n/// In an open world, from large areas and from small lights.');
  for (final key in ['standOut', 'standOutSmall']) {
    line('static const EndlessLimits $key = ${limits(open[key])};');
  }
  line('\n/// In a walled well.');
  line(
    'static const EndlessLimits standOutInWell = ${limits(style['standOut'])};',
  );
  line('\n/// Nearer than this to a wall, a gem gets a white rim.');
  add('rimBelow', _number((style['gemRim'] as _Json)['closeBelowDistance']));
  line('\n/// openWorlds.screens');
  line('static const Map<String, ScreenRule> screens = {');
  for (final key in [
    'fill',
    'line',
    'quietLine',
    'secondLine',
    'text',
    'number',
  ]) {
    final rule = screens[key] as _Json;
    line(
      "'$key': (from: '${rule['from']}', light: ${_number(rule['light'])}, "
      'strength: ${_number(rule['strength'])}, '
      'most: ${_number(rule['most'])}),',
    );
  }
  line('};\n}');
  return '$text';
}

void main() {
  test('the numbers for endless worlds are those of the style file', () {
    final made = _made(
      jsonDecode(File('tools/assets/style.json').readAsStringSync()) as _Json,
    );
    if (_write) {
      File(_file).writeAsStringSync(made);
      return;
    }
    // Whatever the formatter did.
    String bare(String text) =>
        text.replaceAll(RegExp(r'\s|,(?=\s*[)\]}])'), '');
    expect(bare(File(_file).readAsStringSync()), bare(made));
  });
}

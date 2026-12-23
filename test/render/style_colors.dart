import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

/// Reads colours from the style file the asset scripts use.
class StyleColors {
  final Map<String, dynamic> _style = jsonDecode(
    File('tools/assets/style.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  Map<String, dynamic> _entry(String group, String name) =>
      (_style[group] as Map<String, dynamic>)[name] as Map<String, dynamic>;

  Color _hex(Object? text, [double opacity = 1]) =>
      Color(0xFF000000 | int.parse((text! as String).substring(1), radix: 16))
          .withValues(alpha: opacity);

  Color get glass {
    final glass = _entry('glass', 'glass');
    return _hex(glass['colour'], (glass['opacity'] as num).toDouble());
  }

  Color world(String key, String name) => _hex(_entry('worlds', key)[name]);

  Color get glassEdge => _hex(_entry('glass', 'glass')['edgeColour']);

  Color get amber => _hex(_entry('gems', 'amber')['colour']);

  Color get ball => _hex(_entry('items', 'ball')['colour']);
}

import 'dart:convert';

/// The path of the first field that an object has twice, or null. `jsonDecode`
/// would silently keep the last one. [text] must already be known to be valid
/// JSON.
String? repeatedField(String text) {
  final open = <_Container>[];
  for (final match in _jsonToken.allMatches(text)) {
    final token = match[0]!;
    switch (token) {
      case '{' || '[':
        open.add(
          _Container(open.isEmpty ? '' : open.last.path, isList: token == '['),
        );
      case '}' || ']':
        open.removeLast();
      case ',':
        open.last.next();
      default:
        final object = open.lastOrNull;
        if (object == null || object.isList || object.key != null) continue;
        final key = jsonDecode(token) as String;
        object.key = key;
        if (!object.seen.add(key)) return object.path;
    }
  }
  return null;
}

/// Text, or a mark that changes where we are. Text comes first, so that marks
/// inside it do not count.
final _jsonToken = RegExp(r'"(?:[^"\\]|\\.)*"|[{}\[\],]');

/// An object or list being read by [repeatedField].
class _Container {
  _Container(this._parent, {required this.isList});

  final String _parent;
  final bool isList;
  final Set<String> seen = {};
  int _index = 0;

  /// The field being read, or null when the next text is a field name.
  String? key;

  /// The path of the current entry.
  String get path => isList
      ? '$_parent[$_index]'
      : _parent.isEmpty
      ? key!
      : '$_parent.$key';

  void next() {
    _index++;
    key = null;
  }
}

import 'dart:convert';

/// The path of the first field that an object has twice, or null. `jsonDecode`
/// would silently keep the last one. [text] must already be known to be valid
/// JSON.
String? repeatedField(String text) {
  final open = <_Container>[];
  for (var i = 0; i < text.length; i++) {
    final mark = text[i];
    switch (mark) {
      case '{' || '[':
        open.add(
          _Container(open.isEmpty ? '' : open.last.path, isList: mark == '['),
        );
      case '}' || ']':
        open.removeLast();
      case ',':
        open.last.next();
      case '"':
        final start = i;
        i = _endOfText(text, start);
        final object = open.lastOrNull;
        if (object == null || object.isList || object.key != null) continue;
        final key = jsonDecode(text.substring(start, i + 1)) as String;
        object.key = key;
        if (!object.seen.add(key)) return object.path;
    }
  }
  return null;
}

/// Where the closing quote is of the text that opens at [start]. Not a regular
/// expression, because that overflows the stack on very long text.
int _endOfText(String text, int start) {
  var i = start + 1;
  while (text[i] != '"') {
    i += text[i] == r'\' ? 2 : 1;
  }
  return i;
}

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

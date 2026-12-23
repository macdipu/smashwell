import 'dart:convert';
import 'dart:io';

/// The save file, `save.json`. It holds how often each player chose Play again,
/// for the fun test (gate 2).
///
/// Every change is on disk before the method that makes it returns, so the app
/// can be killed at any time. A change first goes to a second file that then
/// takes the place of the old one, so the save is never half written.
class SaveStore {
  SaveStore._(this._folder);

  /// Reads the save in [folder]. A missing file is a new start. A file that
  /// cannot be used is kept as `save_damaged.json`, and [countsLost] is set.
  factory SaveStore.open(Directory folder) {
    final store = SaveStore._(folder);
    if (!store._file.existsSync()) return store;
    try {
      store._read(store._file.readAsStringSync());
    } on Exception {
      store
        .._keepDamagedFile()
        .._countsLost = true
        .._write();
    }
    return store;
  }

  /// Raise this when the file's shape changes, and convert older files in
  /// [_read].
  static const _version = 1;

  final Directory _folder;
  List<int> _replays = [0];
  bool _countsLost = false;
  bool _notSaved = false;

  File get _file => File('${_folder.path}/save.json');

  /// Replays of each player so far. The last one is playing now.
  List<int> get replaysByPlayer => List.unmodifiable(_replays);

  /// Whether earlier counts were lost with a damaged file. Stays set.
  bool get countsLost => _countsLost;

  /// Whether the last change is only in memory, because writing failed. The
  /// next change writes everything again.
  bool get notSaved => _notSaved;

  void addReplay() {
    _replays.last++;
    _write();
  }

  void startNextPlayer() {
    _replays.add(0);
    _write();
  }

  void _read(String text) {
    if (jsonDecode(text)
        case {
          'version': _version,
          'replaysByPlayer': final List<Object?> replays,
          'countsLost': final bool countsLost,
        }
        when replays.isNotEmpty && replays.every((n) => n is int && n >= 0)) {
      _replays = replays.cast<int>().toList();
      _countsLost = countsLost;
    } else {
      throw const FormatException('Not a save this version can read');
    }
  }

  void _write() {
    try {
      _folder.createSync(recursive: true);
      File('${_file.path}.new')
        ..writeAsStringSync(
          jsonEncode({
            'version': _version,
            'replaysByPlayer': _replays,
            'countsLost': _countsLost,
          }),
          flush: true,
        )
        ..renameSync(_file.path);
      _notSaved = false;
    } on FileSystemException {
      // The game goes on without saving. The replay counts screen says so.
      _notSaved = true;
    }
  }

  void _keepDamagedFile() {
    try {
      _file.renameSync('${_folder.path}/save_damaged.json');
    } on FileSystemException {
      // It is only kept to look at later.
    }
  }
}

import 'dart:convert';
import 'dart:io';

/// What the fun test (gate 2) counts for one player.
///
/// `replays` are taps on Play again. `reopened` are runs started with Play
/// after `finishedRun`: the player came back, or the owner forgot to start the
/// next player. So the two are never added up. `broken` are runs that ended
/// because something failed. Play again after one of them is not a replay.
typedef PlayerCounts = ({
  int replays,
  int reopened,
  int broken,
  bool finishedRun,
});

/// The save file, `save.json`.
///
/// Every change is on disk before the method that makes it returns, so the app
/// can be killed at any time. A change first goes to a second file that then
/// takes the place of the old one, so the save is never half written.
class SaveStore {
  SaveStore._(this._folder);

  /// Reads the save in [folder]. A missing file is a new start. Damaged
  /// content is kept as `save_damaged.json` and [countsLost] is set. A file
  /// that cannot be read is not touched, and [unreadable] is set.
  factory SaveStore.open(Directory folder) {
    final store = SaveStore._(folder);
    try {
      // Not readAsString: it reports damaged text as a file it cannot read.
      final bytes = store._file.readAsBytesSync();
      store._read(utf8.decode(bytes));
    } on PathNotFoundException {
      // A damaged save was moved away, and then nothing could be written.
      store._countsLost = _exists(store._damagedCopy(1));
    } on FileSystemException {
      store._unreadable = true;
    } on FormatException {
      store
        .._keepDamagedFile()
        .._countsLost = true
        .._write();
    }
    return store;
  }

  /// Raise this when the file's shape changes, and convert older files in
  /// [_read].
  static const _version = 3;

  static const PlayerCounts _newPlayer = (
    replays: 0,
    reopened: 0,
    broken: 0,
    finishedRun: false,
  );

  final Directory _folder;
  List<PlayerCounts> _players = [_newPlayer];
  bool _countsLost = false;
  bool _unreadable = false;
  bool _notSaved = false;

  File get _file => File('${_folder.path}/save.json');

  /// Every player so far. The last one is playing now.
  List<PlayerCounts> get players => List.unmodifiable(_players);

  /// Whether earlier counts were lost with a damaged file. Stays set.
  bool get countsLost => _countsLost;

  /// Whether there is a save that could not be read. It may be good, so
  /// nothing is written over it until the app starts again and can read it.
  bool get unreadable => _unreadable;

  /// Whether the last change could not be saved. The next change writes
  /// everything again.
  bool get notSaved => _notSaved;

  void addReplay() {
    final now = _players.last;
    _setCurrent((
      replays: now.replays + 1,
      reopened: now.reopened,
      broken: now.broken,
      finishedRun: now.finishedRun,
    ));
  }

  void addBroken() {
    final now = _players.last;
    _setCurrent((
      replays: now.replays,
      reopened: now.reopened,
      broken: now.broken + 1,
      finishedRun: now.finishedRun,
    ));
  }

  void addReopened() {
    final now = _players.last;
    _setCurrent((
      replays: now.replays,
      reopened: now.reopened + 1,
      broken: now.broken,
      finishedRun: now.finishedRun,
    ));
  }

  void runFinished() {
    final now = _players.last;
    if (now.finishedRun) return;
    _setCurrent((
      replays: now.replays,
      reopened: now.reopened,
      broken: now.broken,
      finishedRun: true,
    ));
  }

  /// Returns false, with the same player still current, if this cannot be
  /// saved. Otherwise a restart would give the new player's replays to the old
  /// one.
  bool startNextPlayer() {
    _players.add(_newPlayer);
    _write();
    if (_notSaved) _players.removeLast();
    return !_notSaved;
  }

  void _setCurrent(PlayerCounts counts) {
    _players.last = counts;
    _write();
  }

  void _read(String text) {
    final List<PlayerCounts> players;
    final bool lost;
    switch (jsonDecode(text)) {
      case {
        'version': _version,
        'players': final List<Object?> saved,
        'countsLost': final bool countsLost,
      }:
        players = saved.map(_readPlayer).toList();
        lost = countsLost;
      case {
        'version': 2,
        'players': final List<Object?> saved,
        'countsLost': final bool countsLost,
      }:
        players = [
          for (final player in saved)
            _readPlayer(
              player is Map<String, Object?>
                  ? {...player, 'broken': 0}
                  : player,
            ),
        ];
        lost = countsLost;
      case {
        'version': 1,
        'replaysByPlayer': final List<Object?> replays,
        'countsLost': final bool countsLost,
      }:
        players = [
          for (final count in replays)
            _readPlayer({
              'replays': count,
              'reopened': 0,
              'broken': 0,
              // A replay follows a finished run. Without one it is not known.
              'finishedRun': count != 0,
            }),
        ];
        lost = countsLost;
      default:
        throw const FormatException('Not a save this version knows');
    }
    if (players.isEmpty) throw const FormatException('No players');
    _players = players;
    _countsLost = lost;
  }

  static PlayerCounts _readPlayer(Object? json) => switch (json) {
    {
      'replays': final int replays,
      'reopened': final int reopened,
      'broken': final int broken,
      'finishedRun': final bool finishedRun,
    }
        when replays >= 0 && reopened >= 0 && broken >= 0 =>
      (
        replays: replays,
        reopened: reopened,
        broken: broken,
        finishedRun: finishedRun,
      ),
    _ => throw const FormatException('Not a player'),
  };

  void _write() {
    if (_unreadable) {
      _notSaved = true;
      return;
    }
    try {
      _folder.createSync(recursive: true);
      File('${_file.path}.new')
        ..writeAsStringSync(
          jsonEncode({
            'version': _version,
            'players': [
              for (final player in _players)
                {
                  'replays': player.replays,
                  'reopened': player.reopened,
                  'broken': player.broken,
                  'finishedRun': player.finishedRun,
                },
            ],
            'countsLost': _countsLost,
          }),
          flush: true,
        )
        ..renameSync(_file.path);
      _notSaved = false;
    } on FileSystemException {
      // The game goes on without saving. The replay counts say so.
      _notSaved = true;
    }
  }

  void _keepDamagedFile() {
    var number = 1;
    while (_exists(_damagedCopy(number))) {
      number++;
    }
    try {
      _file.renameSync(_damagedCopy(number).path);
    } on FileSystemException {
      // It is only kept to look at later.
    }
  }

  File _damagedCopy(int number) =>
      File('${_folder.path}/save_damaged${number == 1 ? '' : '_$number'}.json');

  static bool _exists(File file) =>
      FileSystemEntity.typeSync(file.path) != FileSystemEntityType.notFound;
}

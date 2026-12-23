import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/save/save_store.dart';

PlayerCounts counts({
  int replays = 0,
  int reopened = 0,
  int broken = 0,
  bool ran = false,
}) => (replays: replays, reopened: reopened, broken: broken, finishedRun: ran);

void main() {
  late Directory folder;
  late File file;
  late File damagedCopy;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('smashwell_save');
    file = File('${folder.path}/save.json');
    damagedCopy = File('${folder.path}/save_damaged.json');
  });
  tearDown(() => folder.deleteSync(recursive: true));

  test('a missing file starts with one player and no replays', () {
    final save = SaveStore.open(folder);
    expect(save.players, [counts()]);
    expect(save.countsLost, isFalse);
    expect(save.unreadable, isFalse);
    expect(save.notSaved, isFalse);
  });

  test('a missing folder is made', () {
    final deep = Directory('${folder.path}/not/there');
    SaveStore.open(deep).addReplay();
    expect(SaveStore.open(deep).players, [counts(replays: 1)]);
  });

  test('a replay is in the file as soon as addReplay returns', () {
    SaveStore.open(folder)
      ..addReplay()
      ..addReplay();
    expect(jsonDecode(file.readAsStringSync()), {
      'version': 3,
      'players': [
        {'replays': 2, 'reopened': 0, 'broken': 0, 'finishedRun': false},
      ],
      'countsLost': false,
    });
    expect(SaveStore.open(folder).players, [counts(replays: 2)]);
  });

  test('the next player starts at 0 and earlier counts are kept', () {
    SaveStore.open(folder)
      ..addReplay()
      ..startNextPlayer();
    final save = SaveStore.open(folder);
    expect(save.players, [counts(replays: 1), counts()]);
    save.addReplay();
    expect(SaveStore.open(folder).players, [
      counts(replays: 1),
      counts(replays: 1),
    ]);
  });

  test('a finished run and a reopening are saved for that player only', () {
    SaveStore.open(folder)
      ..runFinished()
      ..addReopened()
      ..startNextPlayer();
    expect(SaveStore.open(folder).players, [
      counts(reopened: 1, ran: true),
      counts(),
    ]);
  });

  test('a save from version 1 still loads', () {
    file.writeAsStringSync(
      '{"version":1,"replaysByPlayer":[2,0],"countsLost":true}',
    );
    final save = SaveStore.open(folder);
    // A replay needs a finished run. For the other player it is not known.
    expect(save.players, [counts(replays: 2, ran: true), counts()]);
    expect(save.countsLost, isTrue);
    save.addReplay();
    expect(SaveStore.open(folder).players, [
      counts(replays: 2, ran: true),
      counts(replays: 1),
    ]);
  });

  test('broken runs are saved for that player only', () {
    SaveStore.open(folder)
      ..addBroken()
      ..addBroken()
      ..addReplay()
      ..runFinished()
      ..addReopened()
      ..startNextPlayer();
    expect(SaveStore.open(folder).players, [
      counts(replays: 1, reopened: 1, broken: 2, ran: true),
      counts(),
    ]);
  });

  test('a save from version 2 still loads, without broken runs', () {
    file.writeAsStringSync(
      '{"version":2,"players":['
      '{"replays":3,"reopened":1,"finishedRun":true},'
      '{"replays":0,"reopened":0,"finishedRun":false}],"countsLost":false}',
    );
    final save = SaveStore.open(folder);
    expect(save.countsLost, isFalse);
    expect(save.players, [
      counts(replays: 3, reopened: 1, ran: true),
      counts(),
    ]);
    save.addBroken();
    expect(SaveStore.open(folder).players, [
      counts(replays: 3, reopened: 1, ran: true),
      counts(broken: 1),
    ]);
  });

  test('a half-written new file does not touch the saved count', () {
    SaveStore.open(folder).addReplay();
    File('${folder.path}/save.json.new').writeAsStringSync('{"vers');
    final save = SaveStore.open(folder);
    expect(save.players, [counts(replays: 1)]);
    expect(save.countsLost, isFalse);
    save.addReplay();
    expect(SaveStore.open(folder).players, [counts(replays: 2)]);
  });

  const goodPlayer = {
    'replays': 1,
    'reopened': 0,
    'broken': 0,
    'finishedRun': true,
  };
  final damaged = <String, List<int>>{
    'empty': [],
    'cut short': utf8.encode('{"version":1,"replaysByPl'),
    'not UTF-8': [0xff, 0xfe, 0x00],
    'not an object': utf8.encode('[1]'),
    for (final (name, version, replays, lost) in [
      ('without a version', null, [1], false),
      ('from a newer app', 4, [1], false),
      ('without players', 1, <int>[], false),
      ('with a negative count', 1, [-1], false),
      ('with a fraction', 1, [1.5], false),
      ('with text for the counts', 1, 'many', false),
      ('with a bad flag', 1, [1], 'no'),
    ])
      name: utf8.encode(
        jsonEncode({
          'version': ?version,
          'replaysByPlayer': replays,
          'countsLost': lost,
        }),
      ),
    for (final (name, player) in [
      ('with a player that is a number', 1),
      ('with a negative reopening', {...goodPlayer, 'reopened': -1}),
      ('with a negative broken count', {...goodPlayer, 'broken': -1}),
      ('with half a player', {'replays': 1}),
    ])
      name: utf8.encode(
        jsonEncode({
          'version': 3,
          'players': [player],
          'countsLost': false,
        }),
      ),
  };
  for (final MapEntry(key: name, value: bytes) in damaged.entries) {
    test('a file $name is kept aside, and the loss is remembered', () {
      file.writeAsBytesSync(bytes);
      expect(SaveStore.open(folder).players, [counts()]);
      expect(damagedCopy.readAsBytesSync(), bytes);

      // Even if the app is killed before anything else is saved.
      final save = SaveStore.open(folder);
      expect(save.countsLost, isTrue);
      save.addReplay();
      final again = SaveStore.open(folder);
      expect(again.players, [counts(replays: 1)]);
      expect(again.countsLost, isTrue);
    });
  }

  test('a second damaged file does not replace the first', () {
    for (final text in ['first', 'second', 'third']) {
      file.writeAsStringSync(text);
      SaveStore.open(folder);
    }
    expect(damagedCopy.readAsStringSync(), 'first');
    expect(
      File('${folder.path}/save_damaged_2.json').readAsStringSync(),
      'second',
    );
    expect(
      File('${folder.path}/save_damaged_3.json').readAsStringSync(),
      'third',
    );
  });

  test('a loss is remembered even if nothing could be saved after it', () {
    file.writeAsStringSync('damaged');
    final inTheWay = Directory('${folder.path}/save.json.new')..createSync();
    expect(SaveStore.open(folder).notSaved, isTrue);
    inTheWay.deleteSync();
    expect(SaveStore.open(folder).countsLost, isTrue);
  });

  // chmod does not stop reading on Windows. There, everyone is denied instead,
  // and a folder passes that on to its files.
  void setReadable(FileSystemEntity entity, {required bool readable}) {
    final folder = entity is Directory;
    const everyone = '*S-1-1-0';
    final result = Platform.isWindows
        ? Process.runSync('icacls', [
            entity.path,
            if (readable) ...[
              '/remove:d',
              everyone,
            ] else ...[
              '/deny',
              '$everyone:${folder ? '(OI)(CI)' : ''}(R)',
            ],
          ])
        : Process.runSync('chmod', [
            if (!readable) '000' else if (folder) '700' else '600',
            entity.path,
          ]);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
  }

  test('a good file that cannot be read is left alone, with a warning', () {
    SaveStore.open(folder).addReplay();
    final before = file.readAsBytesSync();
    setReadable(file, readable: false);

    final save = SaveStore.open(folder);
    expect(save.unreadable, isTrue);
    expect(save.countsLost, isFalse);
    save.addReplay();
    expect(save.notSaved, isTrue);
    expect(save.startNextPlayer(), isFalse);

    setReadable(file, readable: true);
    expect(file.readAsBytesSync(), before);
    expect(damagedCopy.existsSync(), isFalse);
    expect(SaveStore.open(folder).players, [counts(replays: 1)]);
  });

  test('a folder that cannot be read is not a new start', () {
    SaveStore.open(folder).addReplay();
    setReadable(folder, readable: false);
    addTearDown(() => setReadable(folder, readable: true));
    final save = SaveStore.open(folder);
    expect(save.unreadable, isTrue);
    save.addReplay();

    setReadable(folder, readable: true);
    expect(SaveStore.open(folder).players, [counts(replays: 1)]);
  });

  test('a next player that cannot be saved is not started', () {
    final save = SaveStore.open(folder)..addReplay();
    final inTheWay = Directory('${folder.path}/save.json.new')..createSync();
    expect(save.startNextPlayer(), isFalse);
    expect(save.notSaved, isTrue);
    expect(save.players, [counts(replays: 1)]);

    inTheWay.deleteSync();
    expect(save.startNextPlayer(), isTrue);
    expect(save.notSaved, isFalse);
    expect(SaveStore.open(folder).players, [counts(replays: 1), counts()]);
  });

  test('a failed write keeps counting, says so, and is made good later', () {
    // A folder in the way makes the write fail.
    final inTheWay = Directory('${folder.path}/save.json.new')..createSync();
    final save = SaveStore.open(folder)..addReplay();
    expect(save.players, [counts(replays: 1)]);
    expect(save.notSaved, isTrue);

    inTheWay.deleteSync();
    save.addReplay();
    expect(save.notSaved, isFalse);
    expect(SaveStore.open(folder).players, [counts(replays: 2)]);
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/save/save_store.dart';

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
    expect(save.replaysByPlayer, [0]);
    expect(save.countsLost, isFalse);
    expect(save.notSaved, isFalse);
  });

  test('a missing folder is made', () {
    final deep = Directory('${folder.path}/not/there');
    SaveStore.open(deep).addReplay();
    expect(SaveStore.open(deep).replaysByPlayer, [1]);
  });

  test('a replay is in the file as soon as addReplay returns', () {
    SaveStore.open(folder)
      ..addReplay()
      ..addReplay();
    expect(jsonDecode(file.readAsStringSync()), {
      'version': 1,
      'replaysByPlayer': [2],
      'countsLost': false,
    });
    expect(SaveStore.open(folder).replaysByPlayer, [2]);
  });

  test('the next player starts at 0 and earlier counts are kept', () {
    SaveStore.open(folder)
      ..addReplay()
      ..startNextPlayer();
    final save = SaveStore.open(folder);
    expect(save.replaysByPlayer, [1, 0]);
    save.addReplay();
    expect(SaveStore.open(folder).replaysByPlayer, [1, 1]);
  });

  test('a half-written new file does not touch the saved count', () {
    SaveStore.open(folder).addReplay();
    File('${folder.path}/save.json.new').writeAsStringSync('{"vers');
    final save = SaveStore.open(folder);
    expect(save.replaysByPlayer, [1]);
    expect(save.countsLost, isFalse);
    save.addReplay();
    expect(SaveStore.open(folder).replaysByPlayer, [2]);
  });

  final damaged = <String, List<int>>{
    'empty': [],
    'cut short': utf8.encode('{"version":1,"replaysByPl'),
    'not UTF-8': [0xff, 0xfe, 0x00],
    'not an object': utf8.encode('[1]'),
    for (final (name, version, replays, lost) in [
      ('without a version', null, [1], false),
      ('from a newer app', 2, [1], false),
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
  };
  for (final MapEntry(key: name, value: bytes) in damaged.entries) {
    test('a file $name is kept aside, and the loss is remembered', () {
      file.writeAsBytesSync(bytes);
      expect(SaveStore.open(folder).replaysByPlayer, [0]);
      expect(damagedCopy.readAsBytesSync(), bytes);

      // Even if the app is killed before anything else is saved.
      final save = SaveStore.open(folder);
      expect(save.countsLost, isTrue);
      save.addReplay();
      final again = SaveStore.open(folder);
      expect(again.replaysByPlayer, [1]);
      expect(again.countsLost, isTrue);
    });
  }

  test('a failed write keeps counting, says so, and is made good later', () {
    // A folder in the way makes the write fail.
    final inTheWay = Directory('${folder.path}/save.json.new')..createSync();
    final save = SaveStore.open(folder)..addReplay();
    expect(save.replaysByPlayer, [1]);
    expect(save.notSaved, isTrue);

    inTheWay.deleteSync();
    save.addReplay();
    expect(save.notSaved, isFalse);
    expect(SaveStore.open(folder).replaysByPlayer, [2]);
  });
}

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
      'bestDepth': 0.0,
      'worldReached': 1,
      'runs': 0,
      'settings': {
        'music': true,
        'sound': true,
        'vibration': true,
        'reducedMotion': false,
      },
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
      ..runFinished(0, world: 1)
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
      ..runFinished(0, world: 1)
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

  group('best depth and settings', () {
    const quiet = (
      music: false,
      sound: false,
      vibration: false,
      reducedMotion: true,
    );
    const usual = (
      music: true,
      sound: true,
      vibration: true,
      reducedMotion: false,
    );

    test('start at 0 and with everything on', () {
      final save = SaveStore.open(folder);
      expect(save.bestDepth, 0);
      expect(save.settings, usual);
    });

    test('are in the file at once, and only a deeper run counts', () {
      SaveStore.open(folder)
        ..runFinished(120.5, world: 1)
        ..runFinished(80, world: 1)
        ..changeSettings((_) => quiet);
      final save = SaveStore.open(folder);
      expect(save.bestDepth, 120.5);
      expect(save.settings, quiet);
      expect(save.players, [counts(ran: true)]);
      save.runFinished(121, world: 1);
      expect(SaveStore.open(folder).bestDepth, 121);
    });

    test('are kept for the next player', () {
      SaveStore.open(folder)
        ..runFinished(120, world: 1)
        ..changeSettings((_) => quiet)
        ..startNextPlayer();
      expect(SaveStore.open(folder).bestDepth, 120);
      expect(SaveStore.open(folder).settings, quiet);
    });

    test('a depth that is no number is not saved', () {
      for (final depth in [double.nan, double.infinity]) {
        SaveStore.open(folder).runFinished(depth, world: 1);
        expect(SaveStore.open(folder).bestDepth, 0);
        expect(SaveStore.open(folder).countsLost, isFalse);
      }
    });

    test('join a file of the fun test build e5fccfb with its counts', () {
      // Written by that build.
      file.writeAsStringSync(
        '{"version":3,"players":[{"replays":2,"reopened":1,"broken":0,'
        '"finishedRun":true},{"replays":0,"reopened":0,"broken":1,'
        '"finishedRun":false}],"countsLost":false}',
      );
      final players = [
        counts(replays: 2, reopened: 1, ran: true),
        counts(broken: 1),
      ];
      final save = SaveStore.open(folder);
      expect(save.players, players);
      expect(save.countsLost, isFalse);
      expect(save.bestDepth, 0);
      expect(save.worldReached, 1);
      expect(save.settings, usual);
      save.changeSettings((_) => quiet);

      final again = SaveStore.open(folder);
      expect(again.players, players);
      expect(again.settings, quiet);
      expect(damagedCopy.existsSync(), isFalse);
      // That build reads only this version, so it can still go back on.
      expect((jsonDecode(file.readAsStringSync()) as Map)['version'], 3);
    });

    Map<String, Object?> written() {
      SaveStore.open(folder)
        ..addReplay()
        ..runFinished(120, world: 1)
        ..changeSettings((_) => quiet);
      return jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    }

    for (final (name, depth) in [
      ('text', 'deep'),
      ('negative', -1),
      ('missing', null),
    ]) {
      test('a best depth that is $name costs nothing else', () {
        file.writeAsStringSync(jsonEncode({...written(), 'bestDepth': depth}));
        final save = SaveStore.open(folder);
        expect(save.bestDepth, 0);
        expect(save.settings, quiet);
        expect(save.players, [counts(replays: 1, ran: true)]);
        expect(save.countsLost, isFalse);
      });
    }

    test('the world of the last finished run is in the file at once', () {
      SaveStore.open(folder).runFinished(500, world: 3);
      expect(SaveStore.open(folder).worldReached, 3);
      // Not the deepest run, but the last one.
      SaveStore.open(folder).runFinished(90, world: 1);
      expect(SaveStore.open(folder).worldReached, 1);
      expect(SaveStore.open(folder).bestDepth, 500);
      // Endless.
      SaveStore.open(folder).runFinished(100, world: 0);
      expect(SaveStore.open(folder).worldReached, 0);
      expect((jsonDecode(file.readAsStringSync()) as Map)['version'], 3);
    });

    test('the room of Endless is in the file, and only if the last run ended '
        'there', () {
      const place = (seed: 0xffffffff, room: 7);
      SaveStore.open(folder).runFinished(9000, world: 0, endless: place);
      expect(SaveStore.open(folder).endlessReached, place);
      expect((jsonDecode(file.readAsStringSync()) as Map)['version'], 3);
      // Neither deeper nor in another world.
      const other = (seed: 3, room: 2);
      SaveStore.open(folder).runFinished(8000, world: 0, endless: other);
      expect(SaveStore.open(folder).endlessReached, other);
      SaveStore.open(folder).runFinished(90, world: 2);
      expect(SaveStore.open(folder).endlessReached, isNull);
      expect(file.readAsStringSync(), isNot(contains('endless')));
    });

    test('a save of the build before seeds were kept loses nothing', () {
      SaveStore.open(folder)
        ..runFinished(9000, world: 0, endless: (seed: 1, room: 1))
        ..changeSettings((_) => quiet);
      final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>
        ..remove('endlessReached');
      file.writeAsStringSync(jsonEncode(json));
      final save = SaveStore.open(folder);
      expect(save.worldReached, 0);
      expect(save.endlessReached, isNull);
      expect(save.bestDepth, 9000);
      expect(save.settings, quiet);
      expect(save.countsLost, isFalse);
      expect(damagedCopy.existsSync(), isFalse);
    });

    for (final place in [
      'deep',
      <String, Object?>{},
      {'seed': 1},
      {'seed': -1, 'room': 1},
      {'seed': 0x100000000, 'room': 1},
      {'seed': 1, 'room': 0},
      {'seed': 1, 'room': 1000001},
      {'seed': 1.5, 'room': 1},
    ]) {
      test('a room of Endless that is $place costs nothing else', () {
        file.writeAsStringSync(
          jsonEncode({
            ...written(),
            'worldReached': 0,
            'endlessReached': place,
          }),
        );
        final save = SaveStore.open(folder);
        expect(save.endlessReached, isNull);
        expect(save.worldReached, 0);
        expect(save.bestDepth, 120);
        expect(save.settings, quiet);
        expect(save.countsLost, isFalse);
      });
    }

    test('a save of the build before worlds were kept loses nothing', () {
      final json = written()..remove('worldReached');
      file.writeAsStringSync(jsonEncode(json));
      final save = SaveStore.open(folder);
      expect(save.worldReached, 1);
      expect(save.bestDepth, 120);
      expect(save.settings, quiet);
      expect(save.players, [counts(replays: 1, ran: true)]);
      expect(save.countsLost, isFalse);
      expect(damagedCopy.existsSync(), isFalse);
    });

    for (final world in ['two', -1, 2.5, null]) {
      test('a world that is $world costs nothing else', () {
        file.writeAsStringSync(
          jsonEncode({...written(), 'worldReached': world}),
        );
        final save = SaveStore.open(folder);
        expect(save.worldReached, 1);
        expect(save.bestDepth, 120);
        expect(save.settings, quiet);
        expect(save.players, [counts(replays: 1, ran: true)]);
        expect(save.countsLost, isFalse);
      });
    }

    test('a best depth too large for a number costs nothing else', () {
      written();
      file.writeAsStringSync(
        file.readAsStringSync().replaceFirst('120.0', '1e999'),
      );
      final save = SaveStore.open(folder);
      expect(save.bestDepth, 0);
      expect(save.players, [counts(replays: 1, ran: true)]);
    });

    test('runs are counted on over restarts and players', () {
      final save = SaveStore.open(folder);
      expect([save.addRun(), save.addRun()], [1, 2]);
      save.startNextPlayer();
      expect(SaveStore.open(folder).addRun(), 3);
      expect(SaveStore.open(folder).runs, 3);
      expect(SaveStore.open(folder).players, [counts(), counts()]);
    });

    for (final runs in [null, -1, 2.5, 'x']) {
      test('a run count that is $runs starts at 0 and costs nothing else', () {
        file.writeAsStringSync(jsonEncode({...written(), 'runs': runs}));
        final save = SaveStore.open(folder);
        expect(save.runs, 0);
        expect(save.bestDepth, 120);
        expect(save.countsLost, isFalse);
      });
    }

    test('a save of the build without music has it on', () {
      final json = written();
      (json['settings']! as Map).remove('music');
      file.writeAsStringSync(jsonEncode(json));
      final save = SaveStore.open(folder);
      expect(save.settings, quiet.copyWith(music: true));
      expect(save.bestDepth, 120);
      expect(save.countsLost, isFalse);
    });

    test('a damaged setting costs only itself', () {
      final json = written();
      file.writeAsStringSync(
        jsonEncode({
          ...json,
          'settings': {'sound': 'no', 'reducedMotion': true},
        }),
      );
      final save = SaveStore.open(folder);
      expect(save.settings, (
        music: true,
        sound: true,
        vibration: true,
        reducedMotion: true,
      ));
      expect(save.bestDepth, 120);
      file.writeAsStringSync(jsonEncode({...json, 'settings': 3}));
      expect(SaveStore.open(folder).settings, usual);
      expect(SaveStore.open(folder).players, [counts(replays: 1, ran: true)]);
    });

    test('outlive damaged counts', () {
      file.writeAsStringSync(jsonEncode({...written(), 'players': 'none'}));
      expect(SaveStore.open(folder).countsLost, isTrue);
      final save = SaveStore.open(folder);
      expect(save.players, [counts()]);
      expect(save.countsLost, isTrue);
      expect(save.bestDepth, 120);
      expect(save.settings, quiet);
    });

    test('a file cut short starts new and is kept aside', () {
      written();
      final text = file.readAsStringSync();
      file.writeAsStringSync(text.substring(0, text.length - 5));
      final save = SaveStore.open(folder);
      expect(save.countsLost, isTrue);
      expect(save.bestDepth, 0);
      expect(save.settings, usual);
      expect(damagedCopy.existsSync(), isTrue);
    });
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

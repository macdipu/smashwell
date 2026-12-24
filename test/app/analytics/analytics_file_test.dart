import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/analytics/analytics_file.dart';
import 'package:smashwell/app/analytics/analytics_sink.dart';
import 'package:smashwell_core/smashwell_core.dart';

RunStartEvent start(int run) => RunStartEvent(world: 1, run: run);

String startLine(int run) =>
    '{"v":2,"event":"run_start","world":1,"run":$run}\n';

String startLines(int from, int to) =>
    [for (var run = from; run <= to; run++) startLine(run)].join();

void main() {
  late Directory folder;
  late File file;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('smashwell_analytics');
    file = File('${folder.path}/analytics.jsonl');
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Future<void> addAll(AnalyticsFile sink, Iterable<int> runs) {
    for (final run in runs) {
      sink.add(start(run));
    }
    return sink.settled;
  }

  /// The run numbers in the file. Every line must be whole.
  List<int> runs() => [
    for (final line in const LineSplitter().convert(file.readAsStringSync()))
      (jsonDecode(line) as Map<String, Object?>)['run']! as int,
  ];

  test('every event type is written with the data of docs/release.md, in '
      'order', () async {
    final sink = AnalyticsFile(folder)
      ..add(const RunStartEvent(world: 1, run: 7))
      ..add(
        const RoomEndEvent(world: 1, room: 2, ballsAtStart: 25, ballsAtEnd: 18),
      )
      ..add(
        const CrashEvent(world: 2, room: 3, obstacle: ObstacleType.thickPane),
      )
      ..add(const PowerUpUsedEvent(kind: PowerUpKind.feather, world: 3))
      ..add(
        const ContinueOfferEvent(shown: true, accepted: true, completed: false),
      )
      ..add(
        const RunEndEvent(
          world: 2,
          room: 4,
          depth: 120.5,
          duration: Duration(milliseconds: 71500),
          cause: RunEndCause.outOfBalls,
        ),
      )
      ..add(
        const PerfSampleEvent(
          averageFps: 59.1,
          lowestFps: 53,
          phoneModel: 'Test "A"\n1',
        ),
      );
    await sink.settled;
    expect(file.readAsStringSync(), r'''
{"v":2,"event":"run_start","world":1,"run":7}
{"v":2,"event":"room_end","world":1,"room":2,"ballsAtStart":25,"ballsAtEnd":18}
{"v":2,"event":"crash","world":2,"room":3,"obstacle":"thickPane"}
{"v":2,"event":"powerup_used","type":"feather","world":3}
{"v":2,"event":"continue_offer","shown":true,"accepted":true,"completed":false}
{"v":2,"event":"run_end","world":2,"room":4,"depth":120.5,"seconds":71.5,"cause":"outOfBalls"}
{"v":2,"event":"perf_sample","averageFps":59.1,"lowestFps":53,"phoneModel":"Test \"A\"\n1"}
''');
  });

  test('opening alone writes nothing', () async {
    await AnalyticsFile(folder).settled;
    expect(folder.listSync(), isEmpty);
  });

  test('a missing folder is made', () async {
    final deep = Directory('${folder.path}/not/there');
    await addAll(AnalyticsFile(deep), [1]);
    expect(
      File('${deep.path}/analytics.jsonl').readAsStringSync(),
      startLine(1),
    );
  });

  test('events of earlier starts are kept, before the new ones', () async {
    await addAll(AnalyticsFile(folder), [1, 2]);
    await addAll(AnalyticsFile(folder), [3]);
    expect(file.readAsStringSync(), startLines(1, 3));
  });

  test('events added while others are written keep their order', () async {
    final sink = AnalyticsFile(folder);
    for (var run = 1; run <= 50; run++) {
      sink.add(start(run));
      if (run % 7 == 0) await Future<void>.delayed(Duration.zero);
    }
    await sink.settled;
    expect(runs(), [for (var run = 1; run <= 50; run++) run]);
  });

  test('a last line cut off by a kill is dropped, also when only its line '
      'end is missing', () async {
    for (final cut in [20, startLine(3).length - 1]) {
      file.writeAsStringSync(startLines(1, 2) + startLine(3).substring(0, cut));
      await addAll(AnalyticsFile(folder), [4]);
      expect(runs(), [1, 2, 4]);
    }
  });

  test('damaged lines are dropped and the good ones around them stay, also '
      'those of another version', () async {
    file.writeAsBytesSync([
      ...utf8.encode(startLine(1)),
      0, 255, 10, //
      ...utf8.encode('\n[1]\n{"run":9}\n{"v":1,"event":\n'),
      ...utf8.encode('{"v":1,"event":"x'), 255, ...utf8.encode('"}\n'),
      ...utf8.encode('{"v":1,"event":"new_kind","run":2}\n'),
    ]);
    await addAll(AnalyticsFile(folder), [3]);
    expect(
      file.readAsStringSync(),
      '${startLine(1)}{"v":1,"event":"new_kind","run":2}\n${startLine(3)}',
    );
    expect(folder.listSync(), hasLength(1));
  });

  test('1,000 events are kept, and one more drops the oldest 101', () async {
    final sink = AnalyticsFile(folder);
    await addAll(sink, [for (var run = 1; run <= 999; run++) run]);
    await addAll(sink, [1000]);
    expect(file.readAsStringSync(), startLines(1, 1000));
    await addAll(sink, [1001]);
    expect(file.readAsStringSync(), startLines(102, 1001));
    // Then there is room again, so the next ones are only appended.
    await addAll(sink, [for (var run = 1002; run <= 1101; run++) run]);
    expect(file.readAsStringSync(), startLines(102, 1101));
    expect(folder.listSync(), hasLength(1));
  });

  test('the file never holds more than 1,000, however events arrive', () async {
    final sink = AnalyticsFile(folder);
    var run = 0;
    for (final count in [700, 299, 5, 1, 400, 2500, 1]) {
      await addAll(sink, [for (var i = 0; i < count; i++) ++run]);
      final kept = runs();
      expect(kept.length, lessThanOrEqualTo(1000));
      expect(kept.length, greaterThanOrEqualTo(run < 900 ? run : 900));
      expect(kept, [for (var i = run - kept.length + 1; i <= run; i++) i]);
    }
  });

  test('a file that is already too long is cut at the start', () async {
    file.writeAsStringSync(startLines(1, 1500));
    await AnalyticsFile(folder).settled;
    expect(file.readAsStringSync(), startLines(601, 1500));
  });

  test('a file that cannot be used costs no events and throws nothing: they '
      'are written with the next one', () async {
    final inTheWay = Directory(file.path)..createSync();
    final sink = AnalyticsFile(folder);
    await addAll(sink, [1, 2]);
    await addAll(sink, [3]);
    inTheWay.deleteSync();
    await addAll(sink, [4]);
    expect(file.readAsStringSync(), startLines(1, 4));
  });

  test('a failed cut leaves the old file, and works later', () async {
    file.writeAsStringSync(startLines(1, 1000));
    final inTheWay = Directory('${file.path}.new')..createSync();
    final sink = AnalyticsFile(folder);
    await addAll(sink, [1001]);
    expect(file.readAsStringSync(), startLines(1, 1000));
    inTheWay.deleteSync();
    await addAll(sink, [1002]);
    expect(file.readAsStringSync(), startLines(103, 1002));
  });

  test('events added while a write is failing stay in order', () async {
    file.writeAsStringSync(startLines(1, 1000));
    final sink = AnalyticsFile(folder);
    await sink.settled;
    final inTheWay = Directory('${file.path}.new')..createSync();
    sink
      ..add(start(1001))
      ..add(start(1002));
    await sink.settled;
    inTheWay.deleteSync();
    await addAll(sink, [1003]);
    expect(file.readAsStringSync(), startLines(104, 1003));
  });

  test('a new file that cannot take the place of the old one leaves the old '
      'one whole', () async {
    file.writeAsStringSync(startLines(1, 1000));
    final files = _RenameFails();
    await IOOverrides.runWithIOOverrides(() async {
      final sink = AnalyticsFile(folder);
      await addAll(sink, [1001]);
      expect(files.failed, 1);
      expect(file.readAsStringSync(), startLines(1, 1000));
      files.fail = false;
      await addAll(sink, [1002]);
    }, files);
    expect(file.readAsStringSync(), startLines(103, 1002));
  });

  test('each answer to an offer has its own value', () async {
    final sink = AnalyticsFile(folder)
      ..add(
        const ContinueOfferEvent(
          shown: true,
          accepted: false,
          completed: false,
        ),
      )
      ..add(
        const ContinueOfferEvent(shown: true, accepted: true, completed: true),
      );
    await sink.settled;
    expect(file.readAsStringSync(), '''
{"v":2,"event":"continue_offer","shown":true,"accepted":false,"completed":false}
{"v":2,"event":"continue_offer","shown":true,"accepted":true,"completed":true}
''');
  });

  test('while nothing can be written, the newest 1,000 wait', () async {
    final inTheWay = Directory(file.path)..createSync();
    final sink = AnalyticsFile(folder);
    await addAll(sink, [for (var run = 1; run <= 1500; run++) run]);
    inTheWay.deleteSync();
    await addAll(sink, [1501]);
    expect(file.readAsStringSync(), startLines(502, 1501));
  });

  test('what a failed write left behind is removed, not doubled', () async {
    final sink = AnalyticsFile(folder);
    await addAll(sink, [1]);
    // As after a full disk: one whole event and half of the next.
    file.writeAsStringSync(
      startLine(2) + startLine(3).substring(0, 9),
      mode: FileMode.append,
    );
    await addAll(sink, [2, 3]);
    expect(file.readAsStringSync(), startLines(1, 3));
  });

  test('a file deleted while the app runs starts again', () async {
    final sink = AnalyticsFile(folder);
    await addAll(sink, [1, 2]);
    file.deleteSync();
    await addAll(sink, [3]);
    await addAll(sink, [4]);
    expect(file.readAsStringSync(), startLines(3, 4));
  });

  test('a number that JSON cannot hold drops only its own event', () async {
    final sink = AnalyticsFile(folder)
      ..add(start(1))
      ..add(
        const PerfSampleEvent(
          averageFps: double.nan,
          lowestFps: 0,
          phoneModel: 'Test',
        ),
      )
      ..add(start(2));
    await sink.settled;
    expect(file.readAsStringSync(), startLines(1, 2));
  });

  test('with analytics off, events go nowhere', () {
    const AnalyticsOff().add(start(1));
    expect(folder.listSync(), isEmpty);
  });
}

/// Real files, but the new file cannot be renamed while [fail] is true.
final class _RenameFails extends IOOverrides {
  bool fail = true;
  int failed = 0;

  @override
  File createFile(String path) {
    final file = super.createFile(path);
    return path.endsWith('.new') ? _NewFile(file, this) : file;
  }
}

final class _NewFile implements File {
  _NewFile(this._file, this._files);

  final File _file;
  final _RenameFails _files;

  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) => _file.writeAsBytes(bytes, mode: mode, flush: flush);

  @override
  Future<File> rename(String newPath) async {
    if (!_files.fail) return await _file.rename(newPath);
    _files.failed++;
    throw FileSystemException('cannot rename', _file.path);
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:smashwell/app/analytics/analytics_sink.dart';

/// Keeps the newest events in `analytics.jsonl`, one JSON object on each line,
/// oldest first.
///
/// Files are read and written in the background, one step at a time, so events
/// stay in order and no frame waits for the disk. A kill can lose only events
/// of the last moment. Events that cannot be written wait for the next one.
///
/// Make only one for each folder.
final class AnalyticsFile implements AnalyticsSink {
  /// Starts to read the file at once, so that this is done before a run.
  AnalyticsFile(this._folder) {
    _start();
  }

  /// The most events in the file, and the most that wait to be written.
  static const maxEvents = 1000;

  /// How many of the newest stay when there would be more than [maxEvents].
  /// The gap means that the file is written anew only once in 100 events.
  static const _keptEvents = 900;

  /// In every line, because lines of different versions can share the file.
  /// Raise this when the shape of an event changes.
  static const _version = 1;

  static const _lineEnd = 10;

  final Directory _folder;

  /// Whole lines, without their ends.
  List<List<int>> _waiting = [];

  /// How much of the file is good, or null if it must be read first.
  ({int events, int bytes})? _good;

  bool _busy = false;
  Future<void> _work = Future.value();

  /// Completes when every event so far is written, or has to wait because
  /// writing failed. Never fails.
  Future<void> get settled => _work;

  @override
  void add(AnalyticsEvent event) {
    final data = event.data;
    // JSON cannot hold them. An average of nothing is one.
    if (data.values.any((value) => value is double && !value.isFinite)) return;
    _waiting.add(
      utf8.encode(jsonEncode({'v': _version, 'event': event.name, ...data})),
    );
    _limitWaiting();
    _start();
  }

  void _start() {
    if (_busy) return;
    _busy = true;
    _work = _run();
  }

  Future<void> _run() async {
    var batch = <List<int>>[];
    try {
      _good ??= await _readFile();
      while (_waiting.isNotEmpty) {
        batch = _waiting;
        _waiting = [];
        await _store(batch);
        batch = [];
      }
    } on Object {
      // Whatever it is, the game goes on. The next event tries again.
      _waiting = [...batch, ..._waiting];
      _limitWaiting();
    } finally {
      _busy = false;
    }
  }

  void _limitWaiting() {
    final tooMany = _waiting.length - maxEvents;
    if (tooMany > 0) _waiting.removeRange(0, tooMany);
  }

  File get _file => File('${_folder.path}/analytics.jsonl');

  Future<void> _store(List<List<int>> batch) async {
    var good = _good!;
    // Someone may have deleted the file or part of it.
    if (good.bytes > 0 && await _lengthOnDisk() < good.bytes) {
      good = _good = await _readFile();
    }
    if (good.events + batch.length > maxEvents) {
      final bytes = good.bytes > 0 ? await _file.readAsBytes() : Uint8List(0);
      final old = _split(Uint8List.sublistView(bytes, 0, good.bytes));
      _good = await _replaceFile([...old, ...batch]);
    } else {
      _good = await _append(good, batch);
    }
  }

  Future<int> _lengthOnDisk() async {
    try {
      return await _file.length();
    } on PathNotFoundException {
      return 0;
    }
  }

  Future<({int events, int bytes})> _append(
    ({int events, int bytes}) good,
    List<List<int>> batch,
  ) async {
    await _folder.create(recursive: true);
    final bytes = _join(batch);
    final file = await _file.open(mode: FileMode.append);
    try {
      // An earlier write that failed may have left a part behind.
      if (await file.length() > good.bytes) await file.truncate(good.bytes);
      await file.setPosition(good.bytes);
      await file.writeFrom(bytes);
    } finally {
      await file.close();
    }
    return (
      events: good.events + batch.length,
      bytes: good.bytes + bytes.length,
    );
  }

  /// Leaves out damaged lines, such as one that a kill cut off.
  Future<({int events, int bytes})> _readFile() async {
    final Uint8List bytes;
    try {
      bytes = await _file.readAsBytes();
    } on PathNotFoundException {
      return (events: 0, bytes: 0);
    }
    final lines = _split(bytes).where(_isEvent).toList();
    final length = lines.fold(0, (sum, line) => sum + line.length + 1);
    if (length == bytes.length && lines.length <= maxEvents) {
      return (events: lines.length, bytes: length);
    }
    return await _replaceFile(lines);
  }

  /// Writes a second file that then takes the place of the old one, so a kill
  /// leaves one of the two whole.
  Future<({int events, int bytes})> _replaceFile(List<List<int>> lines) async {
    final kept = lines.length > maxEvents
        ? lines.sublist(lines.length - _keptEvents)
        : lines;
    final bytes = _join(kept);
    final next = File('${_file.path}.new');
    await next.writeAsBytes(bytes, flush: true);
    await next.rename(_file.path);
    return (events: kept.length, bytes: bytes.length);
  }

  static Uint8List _join(List<List<int>> lines) {
    final bytes = BytesBuilder();
    for (final line in lines) {
      bytes
        ..add(line)
        ..addByte(_lineEnd);
    }
    return bytes.takeBytes();
  }

  /// The lines that have an end. What follows the last end was cut off.
  static List<List<int>> _split(Uint8List bytes) {
    final lines = <List<int>>[];
    var from = 0;
    for (var i = 0; i < bytes.length; i++) {
      if (bytes[i] != _lineEnd) continue;
      lines.add(Uint8List.sublistView(bytes, from, i));
      from = i + 1;
    }
    return lines;
  }

  /// Also true for events of other versions, so that a change of version loses
  /// nothing.
  static bool _isEvent(List<int> line) {
    try {
      return switch (jsonDecode(utf8.decode(line))) {
        {'v': int(), 'event': String()} => true,
        _ => false,
      };
    } on FormatException {
      return false;
    }
  }
}

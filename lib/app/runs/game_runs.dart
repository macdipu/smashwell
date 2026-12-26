import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show AssetBundle;
import 'package:smashwell/app/runs/level_files.dart';
import 'package:smashwell/app/runs/plain_room.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Makes the runs of the game, each with its own seed and the rooms that
/// follow from it. One for the whole app.
///
/// Building a room can take longer than a frame. So one try is made in each
/// frame, first for the run that goes on and then for the next one, and never
/// more. A run that starts finds its first rooms ready.
class GameRuns {
  /// Runs begin in room 1 of `firstWorld`, which is 0 for Endless.
  GameRuns(
    this._balance, {
    required this._glass,
    required this._newSeed,
    this._firstWorld = 1,
    void Function(String line)? log,
  }) : _log = log ?? debugPrint;

  final Balance _balance;
  final List<ShardLayout> _glass;
  final int Function() _newSeed;
  final int _firstWorld;
  final void Function(String line) _log;

  final Completer<void> _ready = Completer();
  late final RoomBuilder _builder;
  late RunRooms _next;

  /// Those of the last run that started.
  RunRooms? _current;
  bool _hasFrame = false;

  final Expando<int> _seeds = Expando();

  /// Reads the level files. Never fails: what is broken is left out.
  Future<void> load(AssetBundle bundle) async {
    final watch = Stopwatch()..start();
    final levels = await loadLevels(bundle, _balance);
    for (final problem in levels.problems) {
      _log('SMASHWELL LEVELS left out $problem');
    }
    use(
      RoomBuilder(
        _balance,
        segments: levels.segments,
        safeRooms: levels.safeRooms,
      ),
    );
    _log(
      'SMASHWELL LEVELS ready after ${watch.elapsedMilliseconds} ms: '
      '${levels.segments.length} segments, '
      '${levels.safeRooms.length} safe rooms',
    );
  }

  /// Runs can start from now on. Only [load] and tests call this, once.
  @visibleForTesting
  void use(RoomBuilder builder) {
    _builder = _SureBuilder(builder, _balance, _log);
    _prepareNext();
    _ready.complete();
  }

  /// Starts a run: at once, unless the level files are still being read.
  FutureOr<GameSim> start() =>
      _ready.isCompleted ? _start() : _ready.future.then((_) => _start());

  GameSim _start() {
    final rooms = _current = _next;
    final seed = rooms.seed;
    _log('SMASHWELL RUN seed $seed: starts in world $_firstWorld');
    final sim = WellGameSim(
      _balance,
      seed: seed,
      glass: _glass,
      rooms: (index) {
        final plan = rooms.planOf(index);
        // It has more to do now.
        _askForFrame();
        return plan;
      },
    );
    _seeds[sim.state] = seed;
    _prepareNext();
    return sim;
  }

  /// The seed of a run made by [start]. Also works for a [GameSim] around it
  /// that passes on its state.
  int? seedOf(GameSim sim) => _seeds[sim.state];

  void _prepareNext() {
    _next = RunRooms(
      _builder,
      seed: _newSeed(),
      firstWorld: _firstWorld,
      onSafeRoom: (room) => _log('SMASHWELL ROOMS $room'),
    );
    _askForFrame();
  }

  void _askForFrame() {
    if (_hasFrame) return;
    _hasFrame = true;
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      _hasFrame = false;
      final done = (_current?.prepare() ?? true) && _next.prepare();
      if (!done) _askForFrame();
    });
  }
}

/// The builder of the game. Where it can build no room, it gives a [plainRoom],
/// so that a run always has a next room.
class _SureBuilder implements RoomBuilder {
  _SureBuilder(this._builder, this._balance, this._log);

  final RoomBuilder _builder;
  final Balance _balance;
  final void Function(String line) _log;

  @override
  RoomWork begin({required int seed, required int world, required int room}) =>
      _SureWork(_builder.begin(seed: seed, world: world, room: room), (error) {
        _log('SMASHWELL ROOMS uses a plain room: $error');
        return BuiltRoom(
          room: plainRoom(world, room, _balance),
          seed: seed,
          number: room,
          tries: _balance.levels.roomTries,
          isSafe: false,
        );
      });

  @override
  BuiltRoom build({required int seed, required int world, required int room}) {
    final work = begin(seed: seed, world: world, room: room);
    while (true) {
      if (work.tryOnce() case final built?) return built;
    }
  }

  @override
  int firstRoomOf(int world) => _builder.firstRoomOf(world);

  @override
  (int, int) roomOfRun(int index) => _builder.roomOfRun(index);
}

class _SureWork implements RoomWork {
  _SureWork(this._work, this._instead);

  final RoomWork _work;
  final BuiltRoom Function(Object error) _instead;

  @override
  BuiltRoom? tryOnce() {
    try {
      return _work.tryOnce();
    } on Object catch (error) {
      return _instead(error);
    }
  }
}

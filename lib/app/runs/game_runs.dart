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
  late _Rooms _next;

  /// Those of the last run that started.
  _Rooms? _current;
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
    _builder = builder;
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
    _next = _Rooms(_builder, _balance, _newSeed(), _firstWorld, _log);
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

/// The rooms of one run. A room that cannot be built is a [plainRoom].
class _Rooms {
  _Rooms(this._builder, this._balance, this.seed, this._firstWorld, this._log)
    : _rooms = RunRooms(
        _builder,
        seed: seed,
        firstWorld: _firstWorld,
        onSafeRoom: (room) => _log('SMASHWELL ROOMS $room'),
      );

  final RoomBuilder _builder;
  final Balance _balance;
  final int seed;
  final int _firstWorld;
  final void Function(String line) _log;
  final RunRooms _rooms;

  /// Whether the room that comes next cannot be built.
  bool _stuck = false;

  RoomPlan planOf(int index) {
    _stuck = false;
    try {
      return _rooms.planOf(index);
    } on Object catch (error) {
      _log('SMASHWELL ROOMS uses a plain room: $error');
      final (world, number) = _builder.roomOfRun(
        _builder.firstRoomOf(_firstWorld) + index,
      );
      return plainRoom(world, number, _balance);
    }
  }

  /// Makes at most one try, and gives true once there is nothing left to do.
  bool prepare() {
    if (_stuck) return true;
    try {
      return _rooms.prepare();
    } on Object {
      // [planOf] meets the same error, and deals with it.
      return _stuck = true;
    }
  }
}

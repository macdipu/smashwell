import 'package:smashwell_core/smashwell_core.dart';

/// Takes the events of the table in `docs/release.md`. The game never waits for
/// it and never hears of a problem. A service can later take the place of
/// the file.
abstract interface class AnalyticsSink {
  void add(AnalyticsEvent event);
}

/// For when analytics is turned off.
final class AnalyticsOff implements AnalyticsSink {
  const AnalyticsOff();

  @override
  void add(AnalyticsEvent event) {}
}

/// Holds nothing about the player: no name, contact, place or device number.
sealed class AnalyticsEvent {
  const AnalyticsEvent();

  /// The name in `docs/release.md`.
  String get name;

  /// Only what JSON can hold.
  Map<String, Object> get data;
}

final class RunStartEvent extends AnalyticsEvent {
  const RunStartEvent({required this.world, required this.run});

  /// The world in which the run starts. 0 is Endless, here and below.
  final int world;

  /// Counts from 1.
  final int run;

  @override
  String get name => 'run_start';

  @override
  Map<String, Object> get data => {'world': world, 'run': run};
}

final class RoomEndEvent extends AnalyticsEvent {
  const RoomEndEvent({
    required this.world,
    required this.room,
    required this.ballsAtStart,
    required this.ballsAtEnd,
  });

  final int world;

  /// Counts from 1 in each world.
  final int room;
  final int ballsAtStart;
  final int ballsAtEnd;

  @override
  String get name => 'room_end';

  @override
  Map<String, Object> get data => {
    'world': world,
    'room': room,
    'ballsAtStart': ballsAtStart,
    'ballsAtEnd': ballsAtEnd,
  };
}

final class CrashEvent extends AnalyticsEvent {
  const CrashEvent({
    required this.world,
    required this.room,
    required this.obstacle,
  });

  final int world;
  final int room;

  /// Its name in the level files, so later types need no change here.
  final ObstacleType obstacle;

  @override
  String get name => 'crash';

  @override
  Map<String, Object> get data => {
    'world': world,
    'room': room,
    'obstacle': obstacle.name,
  };
}

enum RunEndCause {
  /// The last balls were lost in a crash.
  crash,

  /// The last ball was thrown and brought nothing back.
  outOfBalls,

  /// The player left the run.
  left,

  /// Something in the app broke.
  failed,
}

final class RunEndEvent extends AnalyticsEvent {
  const RunEndEvent({
    required this.world,
    required this.room,
    required this.depth,
    required this.duration,
    required this.cause,
  });

  /// Where it ended.
  final int world;
  final int room;

  /// In metres.
  final double depth;
  final Duration duration;
  final RunEndCause cause;

  @override
  String get name => 'run_end';

  @override
  Map<String, Object> get data => {
    'world': world,
    'room': room,
    'depth': depth,
    'seconds': duration.inMilliseconds / Duration.millisecondsPerSecond,
    'cause': cause.name,
  };
}

final class PowerUpUsedEvent extends AnalyticsEvent {
  const PowerUpUsedEvent({required this.kind, required this.world});

  final PowerUpKind kind;
  final int world;

  @override
  String get name => 'powerup_used';

  @override
  Map<String, Object> get data => {'type': kind.name, 'world': world};
}

/// One event for each offer, sent when it is over.
final class ContinueOfferEvent extends AnalyticsEvent {
  const ContinueOfferEvent({
    required this.shown,
    required this.accepted,
    required this.completed,
  });

  /// False if no ad was ready.
  final bool shown;
  final bool accepted;
  final bool completed;

  @override
  String get name => 'continue_offer';

  @override
  Map<String, Object> get data => {
    'shown': shown,
    'accepted': accepted,
    'completed': completed,
  };
}

final class PerfSampleEvent extends AnalyticsEvent {
  const PerfSampleEvent({
    required this.averageFps,
    required this.lowestFps,
    required this.phoneModel,
  });

  final double averageFps;

  /// The fewest frames in any 1-second window.
  final int lowestFps;

  /// Such as `2201117TG`: the same for every phone of that kind. Never a serial
  /// number or the name that the owner gave the phone.
  final String phoneModel;

  @override
  String get name => 'perf_sample';

  @override
  Map<String, Object> get data => {
    'averageFps': averageFps,
    'lowestFps': lowestFps,
    'phoneModel': phoneModel,
  };
}

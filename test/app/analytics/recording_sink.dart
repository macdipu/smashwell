import 'package:smashwell/app/analytics/analytics_sink.dart';

/// Keeps every event as the file would show it, without the version.
class RecordingSink implements AnalyticsSink {
  final events = <Map<String, Object>>[];

  /// The names of the events so far, and a new start.
  List<Object?> takeNames() {
    final names = [for (final event in events) event['event']];
    events.clear();
    return names;
  }

  @override
  void add(AnalyticsEvent event) =>
      events.add({'event': event.name, ...event.data});
}

class BrokenSink implements AnalyticsSink {
  int asked = 0;

  @override
  void add(AnalyticsEvent event) {
    asked++;
    throw StateError('no analytics');
  }
}

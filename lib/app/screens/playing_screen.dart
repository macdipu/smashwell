import 'package:material_ui/material_ui.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Builds the view that steps [GameSim], draws it and passes on its events.
///
/// The view must use a ticker that follows [TickerMode], or it will not stop
/// when another app is in front. Send events while a frame is starting or from
/// a tap, not while building. Call `onFailed`, also not while building, if the
/// run can never go on.
typedef PlayingViewBuilder = Widget Function(
  GameSim sim,
  void Function(List<GameEvent>) onEvents,
  VoidCallback onFailed,
);

/// One run. It stands still while the app is not in front.
class PlayingScreen extends StatefulWidget {
  const PlayingScreen({
    required this.sim,
    required this.buildView,
    required this.onEvents,
    required this.onFailed,
    super.key,
  });

  final GameSim sim;
  final PlayingViewBuilder buildView;
  final void Function(List<GameEvent>) onEvents;
  final VoidCallback onFailed;

  @override
  State<PlayingScreen> createState() => _PlayingScreenState();
}

class _PlayingScreenState extends State<PlayingScreen> {
  late final AppLifecycleListener _lifecycle;
  bool _inFront = true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) =>
          setState(() => _inFront = state == AppLifecycleState.resumed),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Back must not throw a run away. It will pause once Paused is built
    // (T027b).
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: TickerMode(
          enabled: _inFront,
          child: widget.buildView(widget.sim, widget.onEvents, widget.onFailed),
        ),
      ),
    );
  }
}

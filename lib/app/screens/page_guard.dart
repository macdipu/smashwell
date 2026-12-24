import 'dart:async';

import 'package:flutter/widgets.dart';

/// Keeps the later taps of a double tap away from a page that has just
/// appeared.
///
/// When the page appears, or is on top again, touches do not reach [child]
/// until there was no finger for [time]. From then on it takes every touch.
/// Taps from a screen reader are not touches and always work.
class PageGuard extends StatefulWidget {
  const PageGuard({required this.child, super.key});

  /// Longer than the 300 ms that Android allows between two taps of a double
  /// tap.
  static const time = Duration(milliseconds: 400);

  final Widget child;

  @override
  State<PageGuard> createState() => _PageGuardState();
}

class _PageGuardState extends State<PageGuard> {
  Timer? _timer;
  bool _open = false;
  bool _onTop = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (onTop && !_onTop) {
      _open = false;
      _wait();
    }
    _onTop = onTop;
  }

  void _wait() {
    // A finger that was down when the page went still reports that it lifts.
    if (!mounted) return;
    _timer?.cancel();
    _timer = Timer(PageGuard.time, () => setState(() => _open = true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      // Above the page, because a screen reader ignores it there.
      if (!_open)
        Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) => _wait(),
          onPointerUp: (_) => _wait(),
        ),
    ],
  );
}

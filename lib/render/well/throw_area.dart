import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/widgets.dart';

/// Turns every tap on [child] into a throw, for every finger.
///
/// A tap throws as soon as the finger comes down. Along the edges of the screen
/// a touch may instead be the start of a system gesture, such as going back,
/// so there it throws only once the finger has lifted again without a swipe.
class ThrowArea extends StatefulWidget {
  const ThrowArea({required this.onThrow, required this.child, super.key});

  /// Given the place touched, from the top left corner of [child].
  final void Function(Offset point) onThrow;
  final Widget child;

  /// A finger that rests on an edge for longer only holds the phone.
  static const longestEdgeTap = Duration(milliseconds: 500);

  @override
  State<ThrowArea> createState() => _ThrowAreaState();
}

class _ThrowAreaState extends State<ThrowArea> {
  /// Touches on an edge that may still become a tap, by finger.
  final Map<int, PointerDownEvent> _edgeTouches = {};

  bool _isOnEdge(Offset place) {
    final edges = MediaQuery.systemGestureInsetsOf(context);
    final screen = MediaQuery.sizeOf(context);
    return !edges.deflateRect(Offset.zero & screen).contains(place);
  }

  void _onDown(PointerDownEvent event) {
    if (_isOnEdge(event.position)) {
      _edgeTouches[event.pointer] = event;
    } else {
      widget.onThrow(event.localPosition);
    }
  }

  static bool _isSwipe(PointerDownEvent down, PointerEvent now) =>
      (now.position - down.position).distance > kTouchSlop;

  void _onMove(PointerMoveEvent event) {
    final down = _edgeTouches[event.pointer];
    if (down != null && _isSwipe(down, event)) {
      _edgeTouches.remove(event.pointer);
    }
  }

  void _onUp(PointerUpEvent event) {
    final down = _edgeTouches.remove(event.pointer);
    if (down == null || _isSwipe(down, event)) return;
    if (event.timeStamp - down.timeStamp > ThrowArea.longestEdgeTap) return;
    widget.onThrow(down.localPosition);
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _onDown,
    onPointerMove: _onMove,
    onPointerUp: _onUp,
    // The system took the touch for itself.
    onPointerCancel: (event) => _edgeTouches.remove(event.pointer),
    child: widget.child,
  );
}

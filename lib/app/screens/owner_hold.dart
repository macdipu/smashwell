import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the replay counts when [child] is held for [time]. That is too long
/// to happen by accident, and nothing on screen tells a player about it.
class OwnerHold extends StatelessWidget {
  const OwnerHold({required this.onHeld, required this.child, super.key});

  static const time = Duration(seconds: 3);

  /// If this is null when the finger comes down, the hold does nothing.
  final VoidCallback? onHeld;
  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    excludeFromSemantics: true,
    gestures: {
      LongPressGestureRecognizer:
          GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
            () => LongPressGestureRecognizer(duration: time),
            (recognizer) => recognizer.onLongPress = onHeld,
          ),
    },
    child: child,
  );
}

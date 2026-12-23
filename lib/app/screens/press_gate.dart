import 'package:material_ui/material_ui.dart';

/// Lets a press work only if it began while [ready]. Such a press then works to
/// its end, even though its own touch ends the quiet time.
class PressGate extends StatefulWidget {
  const PressGate({required this.ready, required this.builder, super.key});

  final bool ready;

  /// Builds the control, given whether it should react and look ready.
  final Widget Function({required bool enabled}) builder;

  @override
  State<PressGate> createState() => _PressGateState();
}

class _PressGateState extends State<PressGate> {
  /// The finger whose press was let in.
  int? _finger;

  void _release(PointerEvent event) {
    if (event.pointer == _finger) setState(() => _finger = null);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) {
      if (widget.ready) setState(() => _finger = event.pointer);
    },
    onPointerUp: _release,
    onPointerCancel: _release,
    child: widget.builder(enabled: widget.ready || _finger != null),
  );
}

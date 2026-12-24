import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/cut_glass.dart';
import 'package:smashwell/app/screens/pane.dart';
import 'package:smashwell/app/screens/shaft.dart';

/// The layout of a screen without the game: [title] at the top, [button] at
/// the bottom and [middle] in the centre of a well seen from above.
class WellScreen extends StatelessWidget {
  const WellScreen({
    required this.broken,
    required this.title,
    required this.button,
    this.middle,
    this.moving = false,
    this.warm = false,
    super.key,
  });

  /// Whether the well slides past.
  final bool moving;

  /// Whether the pane in the well is broken through. If not, a ball is just
  /// hitting it.
  final bool broken;

  /// Whether warm light comes up through the hole in the pane.
  final bool warm;

  /// Gets the space above the pane.
  final Widget title;
  final Widget button;

  /// Is made smaller if it does not fit in the hole of the broken pane.
  final Widget? middle;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      // On a low screen, the title needs more room. The buttons of Home may
      // then cover the lower part of the pane.
      final low = ((780 - size.height) / 300).clamp(0.0, 1.0);
      final down = (broken ? 12 : 36) * low;
      final pane = math.min(
        size.width * 0.4,
        size.height * (0.23 - (broken ? 0.03 : 0.06) * low),
      );
      final top = math.max<double>(MediaQuery.paddingOf(context).top, 8) + 4;
      final paneTop = size.height / 2 + down - pane * 1.2;
      return Stack(
        fit: StackFit.expand,
        children: [
          if (moving) MovingShaft(down: down) else const StillShaft(),
          IgnorePointer(
            child: Transform.translate(
              offset: Offset(0, down),
              child: OverflowBox(
                minWidth: 0,
                minHeight: 0,
                maxWidth: double.infinity,
                maxHeight: double.infinity,
                child: SizedBox.square(
                  dimension: pane * PanePainter.extent,
                  child: PreparedPicture(
                    painter: PanePainter(broken: broken, warm: warm),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: top,
            left: 0,
            right: 0,
            height: math.max(0, paneTop - top - 4),
            child: SafeArea(
              top: false,
              bottom: false,
              minimum: const EdgeInsets.symmetric(horizontal: 8),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: title,
                ),
              ),
            ),
          ),
          if (middle != null)
            Transform.translate(
              offset: Offset(0, down),
              child: Center(
                child: SizedBox(
                  width: pane * 1.3,
                  height: pane * 0.75,
                  child: FittedBox(child: middle),
                ),
              ),
            ),
          SafeArea(
            minimum: const EdgeInsets.all(24),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: SizedBox(width: double.infinity, child: button),
              ),
            ),
          ),
        ],
      );
    },
  );
}

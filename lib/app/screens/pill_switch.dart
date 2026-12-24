import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/l10n/app_localizations.dart';

/// On or off in a word, beside or below a [PillSwitch].
class SwitchState extends StatelessWidget {
  const SwitchState({required this.on, super.key});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // A screen reader says the state by itself.
    return ExcludeSemantics(
      child: Text(
        on ? l10n.switchOn : l10n.switchOff,
        style: quietText(context),
      ),
    );
  }
}

/// A short pill. On, it is filled with the line colour and has a dark mark at
/// its right end. Off, it is only a line with a hollow mark at its left end.
class PillSwitch extends StatelessWidget {
  const PillSwitch({required this.on, this.fixed = false, super.key});

  final bool on;

  /// Whether it cannot be moved.
  final bool fixed;

  @override
  Widget build(BuildContext context) {
    final look = LookScope.of(context);
    final line = fixed ? look.quietLine : look.line;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: on ? line : look.fill,
        shape: StadiumBorder(
          side: BorderSide(color: on ? line : look.quietLine, width: 1.5),
        ),
      ),
      child: SizedBox(
        width: 54,
        height: 30,
        child: AnimatedAlign(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          alignment: Alignment(on ? 1 : -1, 0),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? look.fill : null,
                border: on
                    ? null
                    : Border.all(color: look.quietLine, width: 1.5),
              ),
              child: const SizedBox.square(dimension: 18),
            ),
          ),
        ),
      ),
    );
  }
}

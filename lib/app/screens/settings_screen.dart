import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/credits_screen.dart';
import 'package:smashwell/app/screens/pill_switch.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/world_page.dart';
import 'package:smashwell/l10n/app_localizations.dart';

/// Every change works at once. The switch for music comes with the music
/// (T025).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    required this.settings,
    required this.motionReducedByPhone,
    required this.notSaved,
    required this.onChanged,
    required this.onClose,
    super.key,
  });

  final Settings settings;

  /// Whether the phone asks for less motion. The game always follows it, so
  /// the switch is on and cannot be moved.
  final bool motionReducedByPhone;

  /// Shows a warning.
  final bool notSaved;
  final ValueChanged<Settings> onChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (:sound, :vibration, :reducedMotion) = settings;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onClose();
      },
      child: WorldPage(
        title: l10n.settings,
        onBack: onClose,
        child: SingleChildScrollView(
          child: Column(
            children: [
              if (notSaved) ...[
                DarkPanel.warning(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      l10n.settingsNotSaved,
                      style: quietText(context),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              PanelRows(
                children: [
                  _SwitchRow(
                    label: l10n.sound,
                    value: sound,
                    onChanged: (value) => onChanged((
                      sound: value,
                      vibration: vibration,
                      reducedMotion: reducedMotion,
                    )),
                  ),
                  _SwitchRow(
                    label: l10n.vibration,
                    value: vibration,
                    onChanged: (value) => onChanged((
                      sound: sound,
                      vibration: value,
                      reducedMotion: reducedMotion,
                    )),
                  ),
                  _SwitchRow(
                    label: l10n.reducedMotion,
                    details: motionReducedByPhone
                        ? l10n.reducedMotionByPhone
                        : l10n.reducedMotionDetails,
                    value: reducedMotion || motionReducedByPhone,
                    onChanged: motionReducedByPhone
                        ? null
                        : (value) => onChanged((
                            sound: sound,
                            vibration: vibration,
                            reducedMotion: value,
                          )),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              PanelRows(
                children: [
                  PanelRow(
                    label: l10n.privacy,
                    onTap: () => openPage(context, const PrivacyScreen()),
                  ),
                  PanelRow(
                    label: l10n.credits,
                    onTap: () => openPage(context, const CreditsScreen()),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.details,
  });

  final String label;
  final String? details;
  final bool value;

  /// The switch looks and is fixed if this is null.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return MergeSemantics(
      child: Semantics(
        toggled: value,
        enabled: change != null,
        child: PanelRow(
          label: label,
          details: details,
          onTap: change == null ? null : () => change(!value),
          end: _SwitchEnd(on: value, fixed: change == null),
        ),
      ),
    );
  }
}

/// The switch with its state in a word. The word is below it if a very large
/// text leaves little room for the name of the setting.
class _SwitchEnd extends StatelessWidget {
  const _SwitchEnd({required this.on, required this.fixed});

  final bool on;
  final bool fixed;

  @override
  Widget build(BuildContext context) {
    final state = SwitchState(on: on);
    final pill = PillSwitch(on: on, fixed: fixed);
    return MediaQuery.textScalerOf(context).scale(10) > 13.5
        ? Column(mainAxisSize: MainAxisSize.min, children: [pill, state])
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [state, const SizedBox(width: 10), pill],
          );
  }
}

/// What the game keeps, in plain words.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return WorldPage(
      title: l10n.privacy,
      onBack: () => Navigator.of(context).maybePop(),
      child: SingleChildScrollView(
        child: DarkPanel(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Text(l10n.privacyText, style: quietText(context)),
          ),
        ),
      ),
    );
  }
}

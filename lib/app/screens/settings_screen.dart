import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/credits_screen.dart';
import 'package:smashwell/app/screens/glass_page.dart';
import 'package:smashwell/app/screens/screen_style.dart';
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
      child: GlassPage(
        title: l10n.settings,
        onBack: onClose,
        child: SingleChildScrollView(
          child: Column(
            children: [
              if (notSaved) ...[
                GlassPanel(
                  edgeColor: ScreenColors.low,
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
              GlassRows(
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
              GlassRows(
                children: [
                  GlassRow(
                    label: l10n.privacy,
                    onTap: () => openPage(context, const PrivacyScreen()),
                  ),
                  GlassRow(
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
        child: GlassRow(
          label: label,
          details: details,
          onTap: change == null ? null : () => change(!value),
          end: Opacity(
            opacity: change == null ? 0.5 : 1,
            child: _GlassSwitch(on: value),
          ),
        ),
      ),
    );
  }
}

/// A slot of cut glass with a metal ball at its left end when off and at its
/// right end, in the light, when on.
class _GlassSwitch extends StatelessWidget {
  const _GlassSwitch({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: on
            ? const [ScreenColors.accent, Color(0xFFE0A860)]
            : const [ScreenColors.deep, ScreenColors.dark],
      ),
      shape: const GlassEdge(cut: 8),
    ),
    child: SizedBox(
      width: 64,
      height: 34,
      child: AnimatedAlign(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        alignment: Alignment(on ? 1 : -1, 0),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: DrawnBall(size: 22),
        ),
      ),
    ),
  );
}

/// What the game keeps, in plain words.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return GlassPage(
      title: l10n.privacy,
      onBack: () => Navigator.of(context).maybePop(),
      child: SingleChildScrollView(
        child: GlassPanel(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Text(l10n.privacyText, style: quietText(context)),
          ),
        ),
      ),
    );
  }
}

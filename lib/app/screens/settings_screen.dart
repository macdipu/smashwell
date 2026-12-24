import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/credits_screen.dart';
import 'package:smashwell/app/screens/cut_glass.dart';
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
                  warning: true,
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
  Widget build(BuildContext context) => CustomPaint(
    painter: _SlotPainter(on: on),
    child: SizedBox(
      width: 70,
      height: 38,
      child: AnimatedAlign(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        alignment: Alignment(on ? 1 : -1, 0),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: DrawnBall(size: 30),
        ),
      ),
    ),
  );
}

/// The slot is cut into the panel, so its upper side is in shade and its lower
/// side catches the light.
class _SlotPainter extends CustomPainter {
  const _SlotPainter({required this.on});

  final bool on;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final outline = cutCorners(rect, 13);
    canvas.drawPath(
      outlinePath([outline]),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: on
              ? const [Color(0xFFD88A35), Color(0xFFFFCE86)]
              : const [Color(0xFF050D14), Color(0xFF17384C)],
        ).createShader(rect),
    );
    paintCut(
      canvas,
      outline,
      4,
      on
          ? const GlassTone(
              light: Color(0xFF8A4E17),
              middle: Color(0xFFE9A855),
              shade: Color(0xFFFFF3DA),
            )
          : const GlassTone(
              light: Color(0xFF02070B),
              middle: Color(0xFF1B3F54),
              shade: Color(0xFF8CCBEE),
            ),
    );
  }

  @override
  bool shouldRepaint(_SlotPainter oldDelegate) => oldDelegate.on != on;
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

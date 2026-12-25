import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/audio/menu_sounds.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/page_guard.dart';
import 'package:smashwell/app/screens/pill_switch.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/l10n/app_localizations.dart';

/// Lies above a run that stands still. The switches work at once, like those
/// of Settings.
///
/// The run may have been paused while the player was tapping, so touches do
/// nothing until there was no finger for a moment.
class PausedPanel extends StatelessWidget {
  const PausedPanel({
    required this.settings,
    required this.onSettingsChanged,
    required this.onResume,
    required this.onRestart,
    required this.onHome,
    super.key,
  });

  final Settings settings;
  final ChangeSettings onSettingsChanged;
  final VoidCallback onResume;
  final VoidCallback onRestart;
  final VoidCallback onHome;

  /// How much of the haze lies above the game.
  static const veil = 0.6;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final look = LookScope.of(context);
    final (:music, :sound, :vibration, reducedMotion: _) = settings;
    // A screen reader must not find the game behind the panel.
    return BlockSemantics(
      child: ColoredBox(
        color: look.haze.withValues(alpha: veil),
        child: PageGuard(
          child: SafeArea(
            minimum: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Center(
              child: SingleChildScrollView(
                child: SizedBox(
                  width: math.min(MediaQuery.sizeOf(context).width - 32, 400),
                  child: DarkPanel(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                      child: Column(
                        children: [
                          Semantics(
                            header: true,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: TitleText(l10n.paused, size: 24),
                            ),
                          ),
                          const SizedBox(height: 18),
                          MainButton(
                            label: l10n.resume,
                            onPressed: onResume,
                            fontSize: 28,
                          ),
                          const SizedBox(height: 18),
                          _SideBySide([
                            QuietButton(
                              label: l10n.restart,
                              onPressed: onRestart,
                              height: 52,
                            ),
                            QuietButton(
                              label: l10n.home,
                              onPressed: onHome,
                              height: 52,
                            ),
                          ]),
                          const SizedBox(height: 14),
                          _SideBySide([
                            _SwitchTile(
                              label: l10n.music,
                              on: music,
                              onChanged: (value) => onSettingsChanged(
                                (now) => now.copyWith(music: value),
                              ),
                            ),
                            _SwitchTile(
                              label: l10n.sound,
                              on: sound,
                              onChanged: (value) => onSettingsChanged(
                                (now) => now.copyWith(sound: value),
                              ),
                            ),
                            _SwitchTile(
                              label: l10n.vibration,
                              on: vibration,
                              onChanged: (value) => onSettingsChanged(
                                (now) => now.copyWith(vibration: value),
                              ),
                            ),
                          ]),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Some things side by side, equally wide.
class _SideBySide extends StatelessWidget {
  const _SideBySide(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [for (final child in children) Expanded(child: child)],
  );
}

/// A name with its switch below. All of it can be touched.
class _SwitchTile extends StatelessWidget {
  const _SwitchTile({
    required this.label,
    required this.on,
    required this.onChanged,
  });

  final String label;
  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final touched = LookScope.of(context).quietLine.withValues(alpha: 0.2);
    return MergeSemantics(
      child: Semantics(
        toggled: on,
        enabled: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: MenuSounds.change(context, () => onChanged(!on)),
            enableFeedback: false,
            splashFactory: NoSplash.splashFactory,
            highlightColor: touched,
            focusColor: touched,
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                children: [
                  // As high as the others also if the name must shrink.
                  SizedBox(
                    height: MediaQuery.textScalerOf(context).scale(23),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label, style: boldText(context, 18)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  PillSwitch(on: on),
                  const SizedBox(height: 4),
                  SwitchState(on: on),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The seconds until a paused run goes on. It stands above the middle, so that
/// the player sees what is ahead.
class ResumeCountdown extends StatelessWidget {
  const ResumeCountdown({required this.seconds, super.key});

  final int seconds;

  /// How long the player has, by `docs/ui.md`.
  static const start = 3;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final look = LookScope.of(context);
    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: const Alignment(0, -0.42),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: look.screenFill,
                shape: CircleBorder(
                  side: BorderSide(color: look.line, width: 2.5),
                ),
              ),
              child: SizedBox.square(
                dimension: 124,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        l10n.countdown(seconds),
                        semanticsLabel: l10n.goesOnIn(seconds),
                        style: boldText(context, 72),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

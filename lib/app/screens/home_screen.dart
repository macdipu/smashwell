import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/game_name.dart';
import 'package:smashwell/app/screens/owner_hold.dart';
import 'package:smashwell/app/screens/page_guard.dart';
import 'package:smashwell/app/screens/screen_layout.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/whole_metres.dart';
import 'package:smashwell/app/screens/world_backdrop.dart';
import 'package:smashwell/l10n/app_localizations.dart';

/// Where the app starts. A first-time player only sees the name and what can
/// be tapped. World select comes later.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    required this.bestDepth,
    required this.onPlay,
    required this.onOpenSettings,
    required this.onShowReplayCounts,
    super.key,
  });

  /// In metres. Not shown before the first whole metre.
  final double bestDepth;
  final VoidCallback onPlay;
  final VoidCallback onOpenSettings;

  /// A long hold on the title. Only the owner knows about it.
  final VoidCallback onShowReplayCounts;

  /// How much of the width the name takes.
  static const nameWidth = 0.8;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final best = wholeMetres(bestDepth);
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      body: PageGuard(
        child: Stack(
          fit: StackFit.expand,
          children: [
            const WorldBackdrop(moving: true, ball: true),
            ScreenLayout(
              top: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: width * nameWidth,
                    child: OwnerHold(
                      onHeld: onShowReplayCounts,
                      child: GameName(name: l10n.appTitle, shining: true),
                    ),
                  ),
                  if (best > 0) ...[
                    const SizedBox(height: 14),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _BestDepth(
                          label: l10n.bestDepth,
                          depth: l10n.depthMetres(best),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              main: MainButton(label: l10n.play, onPressed: onPlay),
              below: QuietButton(
                label: l10n.settings,
                onPressed: onOpenSettings,
                height: 52,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// On a small fill of its own.
class _BestDepth extends StatelessWidget {
  const _BestDepth({required this.label, required this.depth});

  final String label;
  final String depth;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      shape: const StadiumBorder(),
      color: LookScope.of(context).screenFill,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: MergeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label.toUpperCase(),
              semanticsLabel: label,
              style: boldText(context, 18, color: LookScope.of(context).number),
            ),
            const SizedBox(width: 8),
            Text(depth, style: boldText(context, 20)),
          ],
        ),
      ),
    ),
  );
}

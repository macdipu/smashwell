import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/cut_text.dart';
import 'package:smashwell/app/screens/glass_name.dart';
import 'package:smashwell/app/screens/owner_hold.dart';
import 'package:smashwell/app/screens/page_guard.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/well_screen.dart';
import 'package:smashwell/app/screens/whole_metres.dart';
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final best = wholeMetres(bestDepth);
    return Scaffold(
      body: PageGuard(
        child: WellScreen(
          broken: false,
          moving: true,
          title: LayoutBuilder(
            builder: (context, space) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: OwnerHold(
                    onHeld: onShowReplayCounts,
                    child: GlassName(name: l10n.appTitle, shining: true),
                  ),
                ),
                if (best > 0) ...[
                  // Before the name takes its share, so that it stays readable.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: math.min(42, space.maxHeight * 0.3),
                    ),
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
          ),
          button: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MainButton(
                label: l10n.play,
                onPressed: onPlay,
                height: 80,
                fontSize: 32,
              ),
              const SizedBox(height: 12),
              QuietButton(
                label: l10n.settings,
                onPressed: onOpenSettings,
                height: 56,
                fontSize: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BestDepth extends StatelessWidget {
  const _BestDepth({required this.label, required this.depth});

  final String label;
  final String depth;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: boldText(context, 18, color: ScreenColors.glass)),
        const SizedBox(width: 10),
        CutText.number(depth, size: 30, ink: CutInk.amber),
      ],
    ),
  );
}

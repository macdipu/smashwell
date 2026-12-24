import 'package:material_ui/material_ui.dart';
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
          title: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                flex: 3,
                child: OwnerHold(
                  onHeld: onShowReplayCounts,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _Logo(l10n.appTitle),
                  ),
                ),
              ),
              if (best > 0) ...[
                const SizedBox(height: 12),
                Flexible(
                  flex: 2,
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
          button: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MainButton(
                label: l10n.play,
                onPressed: onPlay,
                height: 72,
                fontSize: 28,
              ),
              const SizedBox(height: 12),
              QuietButton(
                label: l10n.settings,
                onPressed: onOpenSettings,
                height: 52,
                fontSize: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The name of the game in cut glass: light falls on it in slanted bands.
class _Logo extends StatelessWidget {
  const _Logo(this.name);

  final String name;

  static const Color _shaded = Color(0xFFC4E3F6);

  @override
  Widget build(BuildContext context) => ShaderMask(
    // The default blend, modulate, keeps the shadow dark.
    shaderCallback: (bounds) => const LinearGradient(
      begin: Alignment(-1, -0.4),
      end: Alignment(1, 0.4),
      colors: [
        ScreenColors.text,
        ScreenColors.text,
        _shaded,
        ScreenColors.glass,
        ScreenColors.text,
        ScreenColors.text,
        _shaded,
        ScreenColors.glass,
      ],
      // Two bands with a sharp edge, as on a cut stone.
      stops: [0, 0.3, 0.3, 0.46, 0.46, 0.72, 0.72, 1],
    ).createShader(bounds),
    child: Padding(
      // Room for the shadow.
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        name,
        maxLines: 1,
        style: boldText(context, 64).copyWith(
          shadows: const [
            Shadow(color: ScreenColors.deep, offset: Offset(0, 3)),
            Shadow(color: ScreenColors.deep, blurRadius: 16),
          ],
        ),
      ),
    ),
  );
}

class _BestDepth extends StatelessWidget {
  const _BestDepth({required this.label, required this.depth});

  final String label;
  final String depth;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: GlassPanel(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: boldText(context, 16, color: ScreenColors.main)),
            const SizedBox(width: 12),
            Text(depth, style: boldText(context, 26)),
          ],
        ),
      ),
    ),
  );
}

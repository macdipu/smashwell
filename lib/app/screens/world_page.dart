import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/audio/menu_sounds.dart';
import 'package:smashwell/app/screens/page_guard.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/world_backdrop.dart';
import 'package:smashwell/l10n/app_localizations.dart';

/// The layout of a screen to read or choose on: an arrow back and a title at
/// the top, and [child] below them, above the world behind its haze.
///
/// The arrow does the same as Android back, with the same sound.
class WorldPage extends StatelessWidget {
  const WorldPage({
    required this.title,
    required this.child,
    this.onBack,
    super.key,
  });

  final String title;

  /// Closes the page if it is not a route of its own.
  final VoidCallback? onBack;

  /// Has to scroll by itself if it can be too high.
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: onBack == null,
    onPopInvokedWithResult: (_, _) {
      MenuSounds.of(context)(MenuSound.back);
      onBack?.call();
    },
    child: Scaffold(
      body: PageGuard(
        child: Stack(
          fit: StackFit.expand,
          children: [
            const WorldBackdrop(veil: WorldBackdrop.pageVeil),
            SafeArea(
              minimum: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          BackArrowButton(
                            label: AppLocalizations.of(context).back,
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Semantics(
                                header: true,
                                child: _Title(title),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Expanded(child: child),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// On a dark fill of its own.
class _Title extends StatelessWidget {
  const _Title(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      shape: const StadiumBorder(),
      color: LookScope.of(context).screenFill,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: TitleText(title, size: 26),
    ),
  );
}

/// Opens [page] above [context]'s screen, in the look of the same world.
void openPage(BuildContext context, Widget page) {
  final time = MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 160);
  final look = LookScope.of(context);
  Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: time,
      reverseTransitionDuration: time,
      pageBuilder: (context, _, _) => LookScope(look: look, child: page),
      transitionsBuilder: (context, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

/// Rows in one dark panel, with a thin line between them.
class PanelRows extends StatelessWidget {
  const PanelRows({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DarkPanel(
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, row) in children.indexed) ...[
            if (index > 0) const _RowLine(),
            row,
          ],
        ],
      ),
    ),
  );
}

class _RowLine extends StatelessWidget {
  const _RowLine();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 18),
    child: SizedBox(
      height: 1,
      width: double.infinity,
      child: ColoredBox(
        color: LookScope.of(context).quietLine.withValues(alpha: 0.35),
      ),
    ),
  );
}

/// One row that can be tapped anywhere.
class PanelRow extends StatelessWidget {
  const PanelRow({
    required this.label,
    required this.onTap,
    this.details,
    this.end = const Arrow(),
    super.key,
  });

  final String label;

  /// A quieter line below the label.
  final String? details;
  final VoidCallback? onTap;
  final Widget end;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: MenuSounds.change(context, onTap),
    enableFeedback: false,
    splashFactory: NoSplash.splashFactory,
    highlightColor: LookScope.of(context).quietLine.withValues(alpha: 0.2),
    focusColor: LookScope.of(context).quietLine.withValues(alpha: 0.2),
    customBorder: const BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(label, style: boldText(context, 20))),
                const SizedBox(width: 16),
                end,
              ],
            ),
            if (details case final details?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(details, style: quietText(context)),
              ),
          ],
        ),
      ),
    ),
  );
}

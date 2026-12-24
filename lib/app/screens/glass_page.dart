import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/cut_text.dart';
import 'package:smashwell/app/screens/page_guard.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/shaft.dart';
import 'package:smashwell/l10n/app_localizations.dart';

/// The layout of a screen to read or choose on: an arrow back and a title at
/// the top, and [child] below them, above the empty well.
class GlassPage extends StatelessWidget {
  const GlassPage({
    required this.title,
    required this.onBack,
    required this.child,
    super.key,
  });

  final String title;
  final VoidCallback onBack;

  /// Has to scroll by itself if it can be too high.
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageGuard(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const StillShaft(),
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
                          onPressed: onBack,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Semantics(
                              header: true,
                              child: CutText.title(title, size: 32),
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
  );
}

/// Opens [page] above [context]'s screen.
void openPage(BuildContext context, Widget page) {
  final time = MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 160);
  Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: time,
      reverseTransitionDuration: time,
      pageBuilder: (context, _, _) => page,
      transitionsBuilder: (context, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

/// Rows in one glass panel, with a groove between them.
class GlassRows extends StatelessWidget {
  const GlassRows({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => GlassPanel(
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, row) in children.indexed) ...[
            if (index > 0) const _Groove(),
            row,
          ],
        ],
      ),
    ),
  );
}

/// A line cut into a panel: shade, and light on its lower side.
class _Groove extends StatelessWidget {
  const _Groove();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 5),
    child: SizedBox(
      height: 3,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF040A10), Color(0xFF040A10), Color(0x8C6FA5C6)],
            stops: [0, 0.6, 0.67],
          ),
        ),
      ),
    ),
  );
}

/// One row that can be tapped anywhere.
class GlassRow extends StatelessWidget {
  const GlassRow({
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
    onTap: onTap,
    splashFactory: NoSplash.splashFactory,
    highlightColor: const Color(0x33A9D3EE),
    focusColor: const Color(0x33A9D3EE),
    customBorder: const GlassEdge(),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: boldText(context, 20)),
                  if (details case final details?)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(details, style: quietText(context)),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            end,
          ],
        ),
      ),
    ),
  );
}

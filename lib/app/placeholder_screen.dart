import 'package:material_ui/material_ui.dart';
import 'package:smashwell/l10n/app_localizations.dart';

/// Stands in until the Home screen is built.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.appTitle,
                style: text.displayMedium,
                textAlign: TextAlign.center,
              ),
              Text(
                l10n.placeholderMessage,
                style: text.titleMedium,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

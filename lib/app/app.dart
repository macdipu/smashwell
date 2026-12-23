import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/placeholder_screen.dart';
import 'package:smashwell/l10n/app_localizations.dart';

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      // The generated delegate list uses Flutter's old Material classes, so
      // take the Material ones from material_ui instead.
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(brightness: Brightness.dark),
      home: const PlaceholderScreen(),
    );
  }
}

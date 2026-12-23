import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/audio/run_feedback.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/game_flow.dart';
import 'package:smashwell/app/screens/playing_screen.dart';
import 'package:smashwell/l10n/app_localizations.dart';
import 'package:smashwell_core/smashwell_core.dart';

class App extends StatelessWidget {
  const App({
    required this.save,
    required this.feedback,
    required this.newSim,
    required this.buildPlayingView,
    super.key,
  });

  final SaveStore save;
  final RunFeedback feedback;

  /// Makes the simulation for one run.
  final GameSim Function() newSim;
  final PlayingViewBuilder buildPlayingView;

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
      home: GameFlow(
        save: save,
        feedback: feedback,
        newSim: newSim,
        buildPlayingView: buildPlayingView,
      ),
    );
  }
}

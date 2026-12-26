import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/audio/menu_sounds.dart';
import 'package:smashwell/app/audio/music_service.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/game_flow.dart';
import 'package:smashwell/app/screens/playing_screen.dart';
import 'package:smashwell/l10n/app_localizations.dart';
import 'package:smashwell_core/smashwell_core.dart';

class App extends StatefulWidget {
  const App({
    required this.save,
    required this.feedback,
    required this.music,
    required this.newSim,
    required this.seedOf,
    required this.buildPlayingView,
    required this.prepareWell,
    super.key,
  });

  final SaveStore save;

  /// Both follow the settings and outlive this widget.
  final FeedbackService feedback;
  final MusicService music;

  /// Makes the simulation for one run, see [GameFlow.newSim].
  final FutureOr<GameSim> Function() newSim;

  /// The seed of a run that [newSim] made, see [GameFlow.seedOf].
  final int? Function(GameSim sim) seedOf;
  final PlayingViewBuilder buildPlayingView;

  /// Gets ready what the first run draws, behind the start screen. Music loads
  /// after it, because that takes longest and a run can start without it.
  final Future<void> Function() prepareWell;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  @override
  void initState() {
    super.initState();
    _applySettings();
    unawaited(widget.prepareWell().whenComplete(widget.music.prepare));
  }

  void _applySettings() {
    final settings = widget.save.settings;
    final feedback = widget.feedback..vibrationOn = settings.vibration;
    // Setting it wakes or stops the sound output, even if nothing changes.
    if (feedback.soundOn != settings.sound) feedback.soundOn = settings.sound;
    widget.music.on = settings.music;
  }

  void _changeSettings(Settings Function(Settings now) change) {
    setState(() => widget.save.changeSettings(change));
    _applySettings();
  }

  void _playMenu(MenuSound sound) =>
      guardFeedback(() => widget.feedback.playMenu(sound));

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final app = MaterialApp(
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
        save: widget.save,
        newSim: widget.newSim,
        seedOf: widget.seedOf,
        buildPlayingView: widget.buildPlayingView,
        motionReducedByPhone: media.disableAnimations,
        onSettingsChanged: _changeSettings,
      ),
    );
    // Everything that moves already asks for this, as the phone can set it too.
    return MediaQuery(
      data: media.copyWith(
        disableAnimations:
            media.disableAnimations || widget.save.settings.reducedMotion,
      ),
      // Above the pages and dialogs that open over the game.
      child: MenuSounds(play: _playMenu, child: app),
    );
  }
}

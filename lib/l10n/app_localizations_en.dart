// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Smashwell';

  @override
  String get play => 'Play';

  @override
  String get gameOver => 'Game over';

  @override
  String get playAgain => 'Play again';

  @override
  String depthMetres(int depth) {
    return '$depth m';
  }

  @override
  String ballsLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count balls',
      one: '1 ball',
    );
    return '$_temp0';
  }

  @override
  String ballCount(int count) {
    return '$count';
  }

  @override
  String get replayCountsTitle => 'Replays';

  @override
  String playerCounts(int player, int replays, int reopened, int broken) {
    String _temp0 = intl.Intl.pluralLogic(
      replays,
      locale: localeName,
      other: '$replays replays',
      one: '1 replay',
    );
    return 'Player $player: $_temp0, $reopened reopened, $broken broken';
  }

  @override
  String get nextPlayer => 'Next player';

  @override
  String startPlayerTitle(int player) {
    return 'Start player $player?';
  }

  @override
  String startPlayerDetails(int player) {
    return 'The counts of player $player are kept.';
  }

  @override
  String startPlayer(int player) {
    return 'Start player $player';
  }

  @override
  String get cancel => 'Cancel';

  @override
  String get close => 'Close';

  @override
  String get countsLost =>
      'The save file was damaged. Earlier counts are lost.';

  @override
  String get saveUnreadable =>
      'The save file could not be read. Nothing is being saved. Close the app and open it again.';

  @override
  String get countNotSaved =>
      'The last change could not be saved. Write these counts down.';
}

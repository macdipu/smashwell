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
  String get replayCountsTitle => 'Replays';

  @override
  String playerReplays(int player, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count replays',
      one: '1 replay',
    );
    return 'Player $player: $_temp0';
  }

  @override
  String get nextPlayer => 'Next player';

  @override
  String get close => 'Close';

  @override
  String get countsLost =>
      'The save file was damaged. Earlier counts are lost.';

  @override
  String get countNotSaved =>
      'The last change could not be saved. Write these counts down.';
}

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
  String get pause => 'Pause';

  @override
  String get paused => 'Paused';

  @override
  String get resume => 'Resume';

  @override
  String get restart => 'Restart';

  @override
  String get home => 'Home';

  @override
  String countdown(int seconds) {
    return '$seconds';
  }

  @override
  String goesOnIn(int seconds) {
    return 'Goes on in $seconds';
  }

  @override
  String usePowerUp(String powerUp) {
    String _temp0 = intl.Intl.selectLogic(powerUp, {
      'feather': 'Use Feather',
      'burst': 'Use Burst',
      'rain': 'Use Rain',
      'other': 'Use power-up',
    });
    return '$_temp0';
  }

  @override
  String powerUpActive(String powerUp, int seconds) {
    String _temp0 = intl.Intl.selectLogic(powerUp, {
      'feather': 'Feather',
      'burst': 'Burst',
      'rain': 'Rain',
      'other': 'Power-up',
    });
    String _temp1 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: '$seconds seconds left',
      one: '1 second left',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String secondsLeft(int seconds) {
    return '$seconds';
  }

  @override
  String streak(int gems, int balls) {
    String _temp0 = intl.Intl.pluralLogic(
      balls,
      locale: localeName,
      other: '$balls balls per throw',
      one: '1 ball per throw',
    );
    return 'Streak $gems, $_temp0';
  }

  @override
  String ballsPerThrow(int balls) {
    return '×$balls';
  }

  @override
  String get bestDepth => 'Best depth';

  @override
  String bestDepthIs(int depth) {
    return 'Best depth $depth m';
  }

  @override
  String get newBestDepth => 'New best depth';

  @override
  String get settings => 'Settings';

  @override
  String get back => 'Back';

  @override
  String get music => 'Music';

  @override
  String get sound => 'Sound';

  @override
  String get switchOn => 'On';

  @override
  String get switchOff => 'Off';

  @override
  String get vibration => 'Vibration';

  @override
  String get reducedMotion => 'Reduced motion';

  @override
  String get reducedMotionDetails => 'No shake, pulsing, sparks or flashes';

  @override
  String get reducedMotionByPhone => 'Turned on in your phone\'s settings';

  @override
  String get settingsNotSaved =>
      'The game could not save. Changes may be lost when you close it.';

  @override
  String get privacy => 'Privacy';

  @override
  String get privacyText =>
      'Smashwell saves your best depth, the world you reached, your settings and how many runs were played.\n\nIt also keeps notes on your latest runs: how deep and how long they were, the balls you had in each room, what you crashed into, the power-ups you used, how each run ended, how smoothly the game ran, and the model of your phone.\n\nAll of it stays on this phone. Nothing is sent to anyone, and the game does not use the internet. It has no accounts and no ads, and it does not ask who or where you are.\n\nRemoving the game from your phone deletes everything it saved.';

  @override
  String get credits => 'Credits';

  @override
  String get creditsText =>
      'Smashwell is made with Flutter, Flame, flame_3d and other open-source software. Tap a name to read its licence.';

  @override
  String get gameOver => 'Game over';

  @override
  String get playAgain => 'Play again';

  @override
  String worldName(String world) {
    String _temp0 = intl.Intl.selectLogic(world, {
      'w1': 'Dawn Well',
      'w2': 'Moss Valley',
      'w3': 'Lantern Deep',
      'w4': 'Tide Lights',
      'w5': 'Ember Core',
      'w6': 'Star Floor',
      'w7': 'Frost Vault',
      'w8': 'Clockwork Drop',
      'w9': 'Mirror Hall',
      'w10': 'Storm Throat',
      'w11': 'Coral Night',
      'w12': 'Glass Heart',
      'w13': 'Tile Bath',
      'w14': 'Paper Fold',
      'w15': 'Willow Weave',
      'w16': 'Velvet Drop',
      'w17': 'Honey Hollow',
      'w18': 'Fossil Bed',
      'w19': 'Dune Drift',
      'w20': 'Northern Veil',
      'w21': 'Signal Tower',
      'w22': 'Lilac Arbour',
      'w23': 'Quiet Library',
      'w24': 'Sun Crown',
      'other': 'Endless',
    });
    return '$_temp0';
  }

  @override
  String endlessWorldName(String light, String kit) {
    String _temp0 = intl.Intl.selectLogic(light, {
      'coral': 'Coral',
      'gold': 'Gold',
      'moss': 'Moss',
      'fern': 'Fern',
      'lagoon': 'Lagoon',
      'azure': 'Azure',
      'violet': 'Violet',
      'orchid': 'Orchid',
      'other': 'Endless',
    });
    String _temp1 = intl.Intl.selectLogic(kit, {
      'w1': 'Clouds',
      'w2': 'Caps',
      'w3': 'Village',
      'w4': 'Shore',
      'w5': 'Embers',
      'w6': 'Stars',
      'w7': 'Ice',
      'w8': 'Wheels',
      'w9': 'Mirrors',
      'w10': 'Storm',
      'w11': 'Reef',
      'w12': 'Heart',
      'w13': 'Baths',
      'w14': 'Lanterns',
      'w15': 'Willows',
      'w16': 'Cloth',
      'w17': 'Honey',
      'w18': 'Bones',
      'w19': 'Dunes',
      'w20': 'Veils',
      'w21': 'Masts',
      'w22': 'Garden',
      'w23': 'Books',
      'w24': 'Rays',
      'other': 'World',
    });
    return '$_temp0 $_temp1';
  }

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

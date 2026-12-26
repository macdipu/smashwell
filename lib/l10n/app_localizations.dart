import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// Name of the game, shown on screen and in the app switcher.
  ///
  /// In en, this message translates to:
  /// **'Smashwell'**
  String get appTitle;

  /// Button that starts the first run.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// Read aloud by a screen reader for the round button that pauses a run.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// Title of the panel above a run that stands still.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get paused;

  /// Main button while paused. The run goes on after a countdown of 3 seconds.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get resume;

  /// Button while paused. Gives up this run and starts a new one.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get restart;

  /// Button while paused, where it gives up the run, and at game over. Goes to the first screen.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// Shown large before a paused run goes on: 3, 2, 1.
  ///
  /// In en, this message translates to:
  /// **'{seconds}'**
  String countdown(int seconds);

  /// Read aloud by a screen reader in place of countdown.
  ///
  /// In en, this message translates to:
  /// **'Goes on in {seconds}'**
  String goesOnIn(int seconds);

  /// Read aloud by a screen reader for the round button that uses the power-up the player holds. Feather lets the player fall at half speed.
  ///
  /// In en, this message translates to:
  /// **'{powerUp, select, feather{Use Feather} burst{Use Burst} rain{Use Rain} other{Use power-up}}'**
  String usePowerUp(String powerUp);

  /// Read aloud by a screen reader while a power-up works.
  ///
  /// In en, this message translates to:
  /// **'{powerUp, select, feather{Feather} burst{Burst} rain{Rain} other{Power-up}}, {seconds, plural, =1{1 second left} other{{seconds} seconds left}}'**
  String powerUpActive(String powerUp, int seconds);

  /// Shown on the button of a power-up while it works.
  ///
  /// In en, this message translates to:
  /// **'{seconds}'**
  String secondsLeft(int seconds);

  /// Read aloud by a screen reader for the dots below the depth. A streak is the number of gems broken in a row.
  ///
  /// In en, this message translates to:
  /// **'Streak {gems}, {balls, plural, =1{1 ball per throw} other{{balls} balls per throw}}'**
  String streak(int gems, int balls);

  /// Balls thrown by one tap, beside the dots of the streak. Shown from 2 on.
  ///
  /// In en, this message translates to:
  /// **'×{balls}'**
  String ballsPerThrow(int balls);

  /// Label beside the depth of the deepest run, on the Home screen.
  ///
  /// In en, this message translates to:
  /// **'Best depth'**
  String get bestDepth;

  /// Under the title of the game over screen, when an earlier run was as deep or deeper.
  ///
  /// In en, this message translates to:
  /// **'Best depth {depth} m'**
  String bestDepthIs(int depth);

  /// Under the title of the game over screen, when this run was the deepest so far.
  ///
  /// In en, this message translates to:
  /// **'New best depth'**
  String get newBestDepth;

  /// Button on the Home screen and at game over, and the title of the screen it opens.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// Read aloud by a screen reader for the arrow that goes back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// Switch in Settings and while paused, for the music that plays in a run.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get music;

  /// Switch in Settings and while paused, for all game sounds but the music.
  ///
  /// In en, this message translates to:
  /// **'Sound'**
  String get sound;

  /// Beside a switch that is on.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get switchOn;

  /// Beside a switch that is off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get switchOff;

  /// Switch in Settings and while paused.
  ///
  /// In en, this message translates to:
  /// **'Vibration'**
  String get vibration;

  /// Switch in Settings that makes the picture calmer.
  ///
  /// In en, this message translates to:
  /// **'Reduced motion'**
  String get reducedMotion;

  /// Under the switch for reduced motion.
  ///
  /// In en, this message translates to:
  /// **'No shake, pulsing, sparks or flashes'**
  String get reducedMotionDetails;

  /// Under the switch for reduced motion when the phone asks for less motion, so the switch cannot be turned off here.
  ///
  /// In en, this message translates to:
  /// **'Turned on in your phone\'s settings'**
  String get reducedMotionByPhone;

  /// Warning in Settings, for example when the phone is full.
  ///
  /// In en, this message translates to:
  /// **'The game could not save. Changes may be lost when you close it.'**
  String get settingsNotSaved;

  /// Row in Settings, and the title of the screen it opens.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get privacy;

  /// Text of the Privacy screen. It must stay true, so change it when ads are added, or when analytics keeps something new or sends anything. The notes are the events in docs/release.md.
  ///
  /// In en, this message translates to:
  /// **'Smashwell saves your best depth, the world you reached, your settings and how many runs were played.\n\nIt also keeps notes on your latest runs: how deep and how long they were, the balls you had in each room, what you crashed into, the power-ups you used, how each run ended, how smoothly the game ran, and the model of your phone.\n\nAll of it stays on this phone. Nothing is sent to anyone, and the game does not use the internet. It has no accounts and no ads, and it does not ask who or where you are.\n\nRemoving the game from your phone deletes everything it saved.'**
  String get privacyText;

  /// Row in Settings, and the title of the screen it opens.
  ///
  /// In en, this message translates to:
  /// **'Credits'**
  String get credits;

  /// Text at the top of the Credits screen, above a list of software packages.
  ///
  /// In en, this message translates to:
  /// **'Smashwell is made with Flutter, Flame, flame_3d and other open-source software. Tap a name to read its licence.'**
  String get creditsText;

  /// Title shown when a run has ended.
  ///
  /// In en, this message translates to:
  /// **'Game over'**
  String get gameOver;

  /// Button on the game over screen that starts a new run.
  ///
  /// In en, this message translates to:
  /// **'Play again'**
  String get playAgain;

  /// Name of the world where a run ended, on the game over screen. After the last world comes Endless, whose worlds have the names in endlessWorldName. Endless itself is shown only if nobody knows which of them it was.
  ///
  /// In en, this message translates to:
  /// **'{world, select, w1{Dawn Well} w2{Moss Valley} w3{Lantern Deep} w4{Tide Lights} w5{Ember Core} w6{Star Floor} w7{Frost Vault} w8{Clockwork Drop} w9{Mirror Hall} w10{Storm Throat} w11{Coral Night} w12{Glass Heart} w13{Tile Bath} w14{Paper Fold} w15{Willow Weave} w16{Velvet Drop} w17{Honey Hollow} w18{Fossil Bed} w19{Dune Drift} w20{Northern Veil} w21{Signal Tower} w22{Lilac Arbour} w23{Quiet Library} w24{Sun Crown} other{Endless}}'**
  String worldName(String world);

  /// Name of one of the many worlds after the last designed one, on the game over screen, such as Azure Dunes. A short name in title case, not a sentence. The first list is the colour of the light. The second is what stands in the world, always seen in the dark: w2 caps of mushrooms, w4 a shore, w5 embers in lava, w6 stars in space, w8 cogwheels, w12 a heart of glass, w16 hanging cloth, w17 honeycombs, w18 fossil bones, w20 northern lights like veils, w21 signal masts, w24 rays of the sun. Every colour can come with every thing. Change the order or put words between them as your language needs. If the form of the colour depends on the thing, use a form that fits all, such as 'Dunes in azure', or put a list of colours inside each thing. Keep the names in front of the brackets. The words for other are never seen. No name may be a brand or a game, or the same as one in worldName.
  ///
  /// In en, this message translates to:
  /// **'{light, select, coral{Coral} gold{Gold} moss{Moss} fern{Fern} lagoon{Lagoon} azure{Azure} violet{Violet} orchid{Orchid} other{Endless}} {kit, select, w1{Clouds} w2{Caps} w3{Village} w4{Shore} w5{Embers} w6{Stars} w7{Ice} w8{Wheels} w9{Mirrors} w10{Storm} w11{Reef} w12{Heart} w13{Baths} w14{Lanterns} w15{Willows} w16{Cloth} w17{Honey} w18{Bones} w19{Dunes} w20{Veils} w21{Masts} w22{Garden} w23{Books} w24{Rays} other{World}}'**
  String endlessWorldName(String light, String kit);

  /// Depth reached in the well, in whole metres. It is the score. Shown while playing and at game over.
  ///
  /// In en, this message translates to:
  /// **'{depth} m'**
  String depthMetres(int depth);

  /// Balls the player has left. Read aloud by a screen reader in place of ballCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 ball} other{{count} balls}}'**
  String ballsLeft(int count);

  /// Balls the player has left. Shown large beside a drawn ball while playing.
  ///
  /// In en, this message translates to:
  /// **'{count}'**
  String ballCount(int count);

  /// Title of the hidden list for the person running the fun test.
  ///
  /// In en, this message translates to:
  /// **'Replays'**
  String get replayCountsTitle;

  /// How often one test player chose Play again, and how often they came back and tapped Play after finishing a run. Broken is the number of runs that ended because something failed.
  ///
  /// In en, this message translates to:
  /// **'Player {player}: {replays, plural, =1{1 replay} other{{replays} replays}}, {reopened} reopened, {broken} broken'**
  String playerCounts(int player, int replays, int reopened, int broken);

  /// Button in the hidden list. Asks before it starts a new count for the next test player.
  ///
  /// In en, this message translates to:
  /// **'Next player'**
  String get nextPlayer;

  /// Title of the question before a new count starts.
  ///
  /// In en, this message translates to:
  /// **'Start player {player}?'**
  String startPlayerTitle(int player);

  /// Text of the question before a new count starts. Names the player so far.
  ///
  /// In en, this message translates to:
  /// **'The counts of player {player} are kept.'**
  String startPlayerDetails(int player);

  /// Button that starts a new count for this test player.
  ///
  /// In en, this message translates to:
  /// **'Start player {player}'**
  String startPlayer(int player);

  /// Button that closes the question and changes nothing.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Button that closes the hidden list.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// Warning in the hidden list.
  ///
  /// In en, this message translates to:
  /// **'The save file was damaged. Earlier counts are lost.'**
  String get countsLost;

  /// Warning in the hidden list. The counts shown do not include the ones in the file.
  ///
  /// In en, this message translates to:
  /// **'The save file could not be read. Nothing is being saved. Close the app and open it again.'**
  String get saveUnreadable;

  /// Warning in the hidden list, for example when the phone is full.
  ///
  /// In en, this message translates to:
  /// **'The last change could not be saved. Write these counts down.'**
  String get countNotSaved;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

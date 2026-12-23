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

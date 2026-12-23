import 'dart:convert';
import 'dart:io';

/// The game's own balance file. `dart test` runs in the package folder.
String balanceText() =>
    File('../../assets/config/balance.json').readAsStringSync();

/// A fresh copy that a test may damage.
Map<String, dynamic> balanceJson() =>
    jsonDecode(balanceText()) as Map<String, dynamic>;

import 'package:flutter/services.dart';

/// Keeps the app upright. The Android manifest sets the same lock, so the
/// launch screen is portrait too.
Future<void> lockPortrait() =>
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

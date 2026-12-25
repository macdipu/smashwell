import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The model of this phone, such as `2201117TG`, from EngineTestChannel.kt. It
/// is the same for every phone of that kind and needs no permission.
Future<String> readPhoneModel() async {
  try {
    const channel = MethodChannel('smashwell/engine_test');
    return await channel.invokeMethod<String>('model') ?? 'unknown';
  } on Object catch (error) {
    debugPrint('No phone model: $error');
    return 'unknown';
  }
}

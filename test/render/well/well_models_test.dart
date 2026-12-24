import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/well/well_models.dart';

import 'watched_renderer.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('a file that could not be read once is read the next time', () async {
    const wall = 'assets/models/w01_wall_03.json';
    var fail = true;
    binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', (
      message,
    ) async {
      final name = Uri.decodeFull(utf8.decode(Uint8List.sublistView(message!)));
      if (fail && name == wall) return null;
      final file = File(name);
      return file.existsSync()
          ? ByteData.sublistView(file.readAsBytesSync())
          : null;
    });

    await expectLater(
      WellModels.load(WatchedRenderer()),
      throwsA(predicate((error) => '$error'.contains(wall))),
    );
    fail = false;
    final models = await WellModels.load(WatchedRenderer());
    expect(models.walls, hasLength(WellModels.wallCount));
  });
}

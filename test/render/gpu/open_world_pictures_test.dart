// Pictures of the prototype of the open worlds, 1080x2340, to judge it by.
// Runs only with --dart-define=PICTURES=<folder>.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/place.dart';

import 'harness.dart';
import 'open_world_stage.dart';

const _pictures = String.fromEnvironment('PICTURES');

/// Numbers of [Place.all] to draw, from 1.
const _worlds = String.fromEnvironment('WORLDS', defaultValue: '1,2,3,4');

/// Metres into the world.
const _depths = String.fromEnvironment('DEPTHS', defaultValue: '45,380,660');

const _names = ['forest', 'paper', 'ember', 'night'];

void main() {
  if (_pictures == '' || !setUpGpuTests('open world pictures')) {
    test('open world pictures', () {}, skip: 'Draws pictures for people.');
    return;
  }

  testWidgets('pictures', (tester) async {
    final stage = await Stage.open(tester);
    for (final world in _worlds.split(',').map(int.parse)) {
      for (final depth in _depths.split(',').map(double.parse)) {
        await stage.show(fullState(world, depth));
        final name = '${_names[world - 1]}_${depth.round()}';
        File('$_pictures/$name.png').writeAsBytesSync(
          await stage.bytes(png: true),
        );
        final stats = stage.renderer.stats;
        debugPrint(
          '$name: ${stats.drawCalls} draw calls, ${stats.triangles} triangles',
        );
      }
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}

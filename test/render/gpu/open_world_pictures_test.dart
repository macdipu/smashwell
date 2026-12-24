// Pictures of the prototype of the open worlds, 1080x2340, to judge it by.
// Runs only with --dart-define=PICTURES=<folder>.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/place.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/world_look.dart';

import 'harness.dart';
import 'open_world_stage.dart';

const _pictures = String.fromEnvironment('PICTURES');

/// Numbers of [Place.all] to draw, from 1.
const _worlds = String.fromEnvironment('WORLDS', defaultValue: '1,2,3,4');

/// Metres into the world.
const _depths = String.fromEnvironment('DEPTHS', defaultValue: '45,380,660');

/// Drawn too if it is there. It belongs to task T024c.
const _gapPane = 'assets/models/glass_gap_whole.glb';

/// Whether to draw every place with cheaper grounds too.
const _grounds = bool.fromEnvironment('GROUNDS');

void main() {
  if (_pictures == '' || !setUpGpuTests('open world pictures')) {
    test('open world pictures', () {}, skip: 'Draws pictures for people.');
    return;
  }

  testWidgets('pictures', (tester) async {
    final stage = await Stage.open(tester);
    Future<void> save(String name) async =>
        File('$_pictures/$name.png')
            .writeAsBytesSync(await stage.bytes(png: true));
    for (final world in _worlds.split(',').map(int.parse)) {
      for (final depth in _depths.split(',').map(double.parse)) {
        await stage.show(fullState(world, depth));
        final name = '${Place.names[world - 1]}_${depth.round()}';
        await save(name);
        final stats = stage.renderer.stats;
        debugPrint(
          '$name: ${stats.drawCalls} draw calls, ${stats.triangles} triangles',
        );
      }
    }
    if (File(_gapPane).existsSync()) {
      late final List<Piece> pieces;
      await tester.runAsync(() async {
        final place = Place.all.last(stage.renderer);
        pieces = [
          (
            model: await stage.renderer.loadModel(_gapPane),
            look: ItemLooks.flatGlass,
          ),
          place.ring,
          place.ringHalo!,
          ...gapRing(stage.renderer),
        ];
      });
      final state = fullState(Place.all.length, 380);
      state.panes.removeWhere((pane) => pane.depth < state.cameraDepth + 15);
      await stage.show(state);
      for (final (down, turn) in [(6.5, 0.9), (14.0, 3.4)]) {
        for (final piece in pieces) {
          stage.renderer.addSlots(1, piece.model, piece.look).single
            ..visible = true
            ..moveTo(x: 0, depth: state.cameraDepth + down, z: 0)
            ..turnTo(x: 0, y: -turn, z: 0);
        }
      }
      await stage.redraw();
      await save('glow_gap');
    }
    if (!_grounds) return;
    // Cheaper ways to draw what is far away: nothing, or one smooth change.
    for (var world = 1; world <= Place.all.length; world++) {
      final name = Place.names[world - 1];
      await stage.show(fullState(world, 45));
      final ground = stage.renderer.slots.firstWhere(
        (slot) =>
            slot.visible &&
            slot.look.edgeStrength > 0 &&
            slot.fade == 1 &&
            slot.look.finish == SceneFinish.land,
      );
      final look = ground.look;
      ground.look = SceneLook(
        color: look.color,
        finish: look.finish,
        shadeColor: look.color,
        edgeColor: look.color,
        edgeStrength: look.edgeStrength,
      );
      await stage.redraw();
      await save('ground_${name}_plain');
      ground
        ..look = look
        ..visible = false;
      await stage.redraw();
      await save('ground_${name}_none');
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}

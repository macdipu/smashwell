import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/mesh_maker.dart';
import 'package:smashwell/render/open_world/open_world.dart';
import 'package:smashwell/render/open_world/place.dart';
import 'package:smashwell/render/scene_renderer.dart';

import '../well/fake_renderer.dart';

class _MadeModel extends FakeModel {
  _MadeModel(this.shape);

  final MeshMaker shape;

  @override
  int get triangleCount => shape.triangles;

  /// How far it reaches sideways from its origin.
  double get reach {
    var most = 0.0;
    for (var i = 0; i < shape.positions.length; i += 3) {
      final (x, z) = (shape.positions[i], shape.positions[i + 2]);
      most = math.max(most, math.sqrt(x * x + z * z));
    }
    return most;
  }
}

class _MeshRenderer extends FakeRenderer implements MeshRenderer {
  @override
  SceneModel mesh(MeshMaker shape) => _MadeModel(shape);

  @override
  void setGlassContour(Color color, double strength) {}
}

void main() {
  final places = [for (final place in Place.all) place(_MeshRenderer())];

  test('a piece stands in the same place whenever it is asked for', () {
    final scatter = places.last.scatters.first;
    final first = [
      for (var i = 0; i < 50; i++)
        (OpenWorld.depthOf(0, i), OpenWorld.standing(scatter, 0, i)),
    ];
    final again = [
      for (var i = 49; i >= 0; i--)
        (OpenWorld.depthOf(0, i), OpenWorld.standing(scatter, 0, i)),
    ];
    expect(again.reversed, first);
  });

  test('nothing solid reaches into the free zone', () {
    for (final (i, place) in places.indexed) {
      for (final (layer, scatter) in place.scatters.indexed) {
        for (var number = 0; number < 1000; number++) {
          final at = OpenWorld.standing(scatter, layer, number);
          final model = scatter.pieces[at.piece].model as _MadeModel;
          expect(
            math.sqrt(at.x * at.x + at.z * at.z) - model.reach,
            greaterThan(3),
            reason: '${Place.names[i]}, layer $layer, piece $number',
          );
        }
      }
      for (final motes in place.motes) {
        final shape = (motes.model as _MadeModel).shape;
        for (var c = 0; c < shape.positions.length; c += 3) {
          final (x, z) = (shape.positions[c], shape.positions[c + 2]);
          expect(math.sqrt(x * x + z * z), greaterThan(OpenWorld.free));
        }
      }
    }
  });

  test('every model is small', () {
    for (final (i, place) in places.indexed) {
      int count(Piece piece) => piece.model.triangleCount;
      debugPrint(
        '${Place.names[i]}: ground ${count(place.ground)}, '
        'ring ${count(place.ring)}, columns ${place.sections.map(count)}, '
        'pieces ${place.scatters.map((s) => s.pieces.map(count).toList())}, '
        'halos ${place.scatters.map((s) => s.halos.map(count).toList())}, '
        'motes ${place.motes.map(count)}',
      );
      expect(count(place.ground), lessThanOrEqualTo(7000));
      expect(count(place.ring), lessThanOrEqualTo(900));
      for (final scatter in place.scatters) {
        for (final piece in scatter.pieces) {
          expect(count(piece), lessThanOrEqualTo(700));
        }
      }
    }
  });
}

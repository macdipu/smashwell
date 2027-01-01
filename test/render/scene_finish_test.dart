import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/scene_renderer.dart';

void main() {
  test('the shader numbers the finishes in the same order', () {
    final shader = File('shaders/smashwell/surface_color.glsl')
        .readAsStringSync();
    final numbers = {
      for (final match in RegExp(
        r'^#define ([A-Z_]+) (\d+)\.0',
        multiLine: true,
      ).allMatches(shader))
        match[1]!.toLowerCase().replaceAllMapped(
          RegExp('_(.)'),
          (letter) => letter[1]!.toUpperCase(),
        ): int.parse(
          match[2]!,
        ),
    };
    expect(numbers, {
      for (final finish in SceneFinish.values) finish.name: finish.index,
      'rim': SceneFinish.values.length,
    });
  });
}

import 'dart:io';
import 'dart:typed_data';

import 'package:smashwell/render/open_world/kit.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/turned_world/turned_kit.dart';
import 'package:smashwell/render/turned_world/turned_style.dart';

/// Where the approved kits are. Others can be tested with
/// `--dart-define=KIT=<folder>`.
const kitFolder = String.fromEnvironment('KIT', defaultValue: 'assets/models');

/// Gives every world of [worlds] the models of world 2, and every one of
/// [turned] the land of world 1. So borders and other worlds can be tested
/// before their kits are made.
class BorrowedKits implements KitSource {
  BorrowedKits(this.worlds, {this.turned = const {}, this.folder = kitFolder});

  /// All worlds are turned land.
  BorrowedKits.allTurned({double slope = 5})
    : this(
        const {},
        turned: {
          for (var world = 1; world <= 24; world++)
            world: TurnedStyle.snowVillage.atSlope(slope),
        },
      );

  /// As in the app with TURNED=true.
  BorrowedKits.ofGame() : this(const {2}, turned: TurnedStyle.made);

  final String folder;

  @override
  final Set<int> worlds;
  @override
  final Map<int, TurnedStyle> turned;

  /// What was read, in order.
  final List<String> files = [];

  /// Fails for these worlds.
  final Set<int> broken = {};

  /// Reading waits for this, if it is set.
  Future<void>? gate;

  @override
  Future<Uint8List> read(String file) async {
    files.add(file);
    await gate;
    final world = int.parse(file.substring(1, 3));
    if (broken.contains(world)) throw FileSystemException('gone', file);
    // At once, or each step of reading would have to wait for a widget test.
    final made = turned.containsKey(world) ? 1 : 2;
    return File('$folder/${KitPlan.fileName(made, file.substring(4))}')
        .readAsBytesSync();
  }
}

/// The turned land of world 1.
Future<TurnedKit> readTurnedKit(
  SceneRenderer renderer, {
  double slope = 5,
}) async {
  final plan = TurnedPlan.parse(
    File('$kitFolder/w01_place.json').readAsStringSync(),
  );
  final models = await renderer.readLand([
    for (final name in plan.models)
      File('$kitFolder/${KitPlan.fileName(1, '$name.glb')}').readAsBytesSync(),
  ]);
  return TurnedKit(1, TurnedStyle.snowVillage.atSlope(slope), plan, models);
}

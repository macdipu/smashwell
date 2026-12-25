import 'dart:io';
import 'dart:typed_data';

import 'package:smashwell/render/open_world/kit.dart';
import 'package:smashwell/render/open_world/kit_library.dart';

/// Where the approved kits are. Others can be tested with
/// `--dart-define=KIT=<folder>`.
const kitFolder = String.fromEnvironment('KIT', defaultValue: 'assets/models');

/// Gives every world of [worlds] the models of world 2, so that borders and
/// other worlds can be tested before their kits are made.
class BorrowedKits implements KitSource {
  BorrowedKits(this.worlds, {this.folder = kitFolder});

  final String folder;

  @override
  final Set<int> worlds;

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
    return File('$folder/${KitPlan.fileName(2, file.substring(4))}')
        .readAsBytesSync();
  }
}

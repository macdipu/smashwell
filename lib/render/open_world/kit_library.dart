import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:smashwell/render/open_world/kit_file.dart';
import 'package:smashwell/render/scene_mesh.dart';
import 'package:smashwell/render/scene_renderer.dart';

/// The place of a soft light in a model, in metres with y up as in the GLB
/// file, and its radius.
typedef KitHalo = ({double x, double y, double z, double radius});

/// One model of a kit.
class KitPiece {
  KitPiece(this.model, this.mesh, {this.halos = const [], this.goesOn = false});

  final SceneModel model;
  final SceneMesh mesh;
  final List<KitHalo> halos;

  /// Whether it joins itself above and below, such as a stem.
  final bool goesOn;
}

/// The models of one open world.
class OpenKit {
  const OpenKit({
    required this.ground,
    required this.frame,
    required this.landmarks,
    required this.props,
  });

  final KitPiece ground;
  final KitPiece frame;
  final List<KitPiece> landmarks;
  final List<KitPiece> props;
}

/// What `w<world>_kit.json` says about the models beside it.
class KitList {
  KitList._(this.landmarks, this.props, this._goesOn, this._halos);

  factory KitList.parse(String json) {
    final file = jsonDecode(json) as Map<String, Object?>;
    double number(Map<String, Object?> from, String key) =>
        (from[key]! as num).toDouble();
    return KitList._(
      file['landmarks']! as int,
      file['props']! as int,
      (file['goesOn']! as List<Object?>).cast<int>().toSet(),
      {
        for (final MapEntry(:key, :value)
            in (file['halos']! as Map<String, Object?>).entries)
          key: [
            for (final halo
                in (value! as List<Object?>).cast<Map<String, Object?>>())
              (
                x: number(halo, 'x'),
                y: number(halo, 'y'),
                z: number(halo, 'z'),
                radius: number(halo, 'radius'),
              ),
          ],
      },
    );
  }

  final int landmarks;
  final int props;
  final Set<int> _goesOn;
  final Map<String, List<KitHalo>> _halos;

  /// The names of the models without their world, in the order of [kit].
  late final List<String> names = [
    'ground_01',
    'frame_01',
    for (var i = 1; i <= landmarks; i++) 'mark_${'$i'.padLeft(2, '0')}',
    for (var i = 1; i <= props; i++) 'thing_${'$i'.padLeft(2, '0')}',
  ];

  /// [meshes] are those of [names].
  OpenKit kit(List<SceneMesh> meshes, SceneModel Function(SceneMesh) model) {
    final pieces = [
      for (final (i, name) in names.indexed)
        KitPiece(
          model(meshes[i]),
          meshes[i],
          halos: _halos[name] ?? const [],
          goesOn: name.startsWith('mark') && _goesOn.contains(i - 1),
        ),
    ];
    return OpenKit(
      ground: pieces[0],
      frame: pieces[1],
      landmarks: pieces.sublist(2, 2 + landmarks),
      props: pieces.sublist(2 + landmarks),
    );
  }
}

/// Holds the kits near the camera, and nothing of the others.
class KitLibrary {
  KitLibrary(this._renderer, {AssetBundle? bundle, this.worlds = made})
    : _bundle = bundle ?? rootBundle;

  /// The worlds whose kit is in `assets/models/`. To add one, put its files
  /// there and its number here. The others show the old well.
  static const made = <int>{};

  final Set<int> worlds;

  static String nameOf(int world) => 'w${'$world'.padLeft(2, '0')}';

  final SceneRenderer _renderer;
  final AssetBundle _bundle;
  final Map<int, OpenKit> _ready = {};
  final Map<int, Future<void>> _loading = {};

  /// A kit that could not be read is not tried again in every frame.
  final Set<int> _failed = {};
  Set<int> _wanted = {};
  int? _keptWorld;
  int? _keptNext;

  /// Null if there is none, or not yet.
  OpenKit? operator [](int world) => _ready[world];

  Iterable<int> get inMemory => _ready.keys;

  /// Whether [load] has nothing to do.
  bool isSettled(int world) =>
      !worlds.contains(world) ||
      _ready.containsKey(world) ||
      _failed.contains(world);

  /// Loads the kits of these two worlds in the background and forgets all
  /// others. Costs nothing if they are the same as before.
  void keep(int world, int? next) {
    if (world == _keptWorld && next == _keptNext) return;
    _keptWorld = world;
    _keptNext = next;
    _wanted = {world, ?next};
    _ready.removeWhere((world, _) => !_wanted.contains(world));
    for (final world in [..._wanted]) {
      unawaited(load(world));
    }
  }

  /// Gets ready what a run that begins in [world] needs. Never fails: without
  /// its kit a world shows the old well, and the error is reported.
  Future<void> load(int world) {
    _wanted = {..._wanted, world};
    if (isSettled(world)) return Future.value();
    return _loading[world] ??= _load(world).whenComplete(() {
      unawaited(_loading.remove(world));
    });
  }

  Future<void> _load(int world) async {
    try {
      final path = 'assets/models/${nameOf(world)}';
      final list = KitList.parse(
        await _bundle.loadString('${path}_kit.json', cache: false),
      );
      final files = [
        for (final name in list.names)
          Uint8List.sublistView(await _bundle.load('${path}_$name.glb')),
      ];
      final kit = list.kit(await _read(files), _renderer.mesh);
      if (_wanted.contains(world)) _ready[world] = kit;
    } on Object catch (error, stack) {
      _failed.add(world);
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'smashwell render',
          context: ErrorDescription('while loading the kit of world $world'),
        ),
      );
    }
  }

  /// Away from the frames, because it takes a phone tens of milliseconds. Not a
  /// method of an object, which would be copied too.
  static Future<List<SceneMesh>> _read(List<Uint8List> files) =>
      Isolate.run(() => [for (final file in files) readKitModel(file)]);
}

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:smashwell/render/open_world/endless_world.dart';
import 'package:smashwell/render/open_world/kit.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/turned_world/turned_kit.dart';
import 'package:smashwell/render/turned_world/turned_style.dart';

/// Where the files of kits come from.
abstract interface class KitSource {
  /// The worlds that have a kit there, from 1, and are seen from above.
  Set<int> get worlds;

  /// The worlds that have turned land there, and how they look. Such a world is
  /// drawn with that, also if it is one of [worlds].
  Map<int, TurnedStyle> get turned;

  /// The bytes of a file such as `w02_mark_01.glb`.
  Future<Uint8List> read(String file);
}

/// The kits in the app.
class AssetKits implements KitSource {
  AssetKits(this.worlds, {this.turned = const {}, this._given});

  @override
  final Set<int> worlds;
  @override
  final Map<int, TurnedStyle> turned;
  final AssetBundle? _given;

  @override
  Future<Uint8List> read(String file) async => Uint8List.sublistView(
    await (_given ?? rootBundle).load('assets/models/$file'),
  );
}

/// Kits in a folder of this device, to look at them before they are approved.
class FolderKits implements KitSource {
  FolderKits(this.folder);

  final String folder;

  @override
  late final Set<int> worlds = _having('kit');

  /// Only those that this build turns.
  @override
  late final Map<int, TurnedStyle> turned = {
    for (final world in _having('place')) world: ?TurnedStyle.ofBuild[world],
  };

  Set<int> _having(String list) => {
    for (final file in Directory(folder).listSync())
      if (RegExp('[/\\\\]w(\\d\\d)_$list\\.json\$').firstMatch(file.path)
          case final match?)
        int.parse(match[1]!),
  };

  @override
  Future<Uint8List> read(String file) => File('$folder/$file').readAsBytes();
}

/// Holds the kits of the worlds near the camera, and no others.
///
/// A designed world is known by its number, from 1, and an endless one by its
/// [EndlessWorld.id]. An endless world counts as one kit of its own, with only
/// the models that it shows.
class KitLibrary {
  KitLibrary(this._source);

  /// The worlds whose kit is in the game and in `assets/models/`. All others
  /// are drawn as the walled well. Add a world together with its files.
  static const Set<int> made = {2};

  /// Takes the kits from this folder instead, as in
  /// `--dart-define=KIT=C:/smashwell/docs/handoff/kit02`.
  static const _folder = String.fromEnvironment('KIT');

  /// The one of the app. Every view of the well uses it, so that the next run
  /// does not read the same files again.
  static final KitLibrary shared = KitLibrary(
    _folder == ''
        ? AssetKits(made, turned: TurnedStyle.ofBuild)
        : FolderKits(_folder),
  );

  /// A load that takes longer than this counts as failed.
  static const loadLimit = Duration(seconds: 10);

  /// A new run waits no longer than this for the kit of its world, because Play
  /// again must work within 1 s. If the kit comes later, the next run has it.
  static const againLimit = Duration(milliseconds: 700);

  final KitSource _source;
  final Map<int, WorldKit> _kits = {};
  final Map<int, Future<void>> _loading = {};

  /// The models of a kit that is read but not on the GPU yet.
  final Map<int, (WorldKit, int)> _uploading = {};

  /// The worlds that are drawn as walled wells until the next run, because
  /// their kit failed or came too late.
  final Set<int> _failed = {};

  /// The world in which the last run began. Its kit stays in memory from then
  /// on, so that Play again finds it.
  int? _start;

  /// Counts the runs, so that one that was replaced while it waited does not
  /// wall the world of the next.
  int _runs = 0;

  /// Whether a run has been shown since the app began.
  bool _entered = false;

  /// The views that draw with these kits.
  final Set<Object> _users = {};

  /// The worlds that are wanted now. A kit that arrives for another is dropped.
  final Set<int> _wanted = {};

  /// Whether no world is open, now or later.
  bool get isEmpty => _source.worlds.isEmpty && _source.turned.isEmpty;

  /// Whether any world is turned land, now or later.
  bool get hasTurned => _source.turned.isNotEmpty;

  /// Whether [world] is an open place, turned or seen from above. If not, it is
  /// drawn as a walled well. An endless one is open only if every kit is made
  /// that it takes things from.
  bool has(int world) =>
      (world < 0
          ? _source.worlds.containsAll(EndlessWorld.byId(world).kits.all)
          : _source.worlds.contains(world) ||
                _source.turned.containsKey(world)) &&
      !_failed.contains(world);

  /// How [world] looks if it is turned land, whether its kit is here or not.
  /// Null for all others.
  TurnedStyle? turnedStyle(int world) =>
      has(world) ? _source.turned[world] : null;

  /// The kit of [world], or null while it is not ready, if it is walled or if
  /// it is turned land.
  OpenKit? operator [](int world) => switch (_kits[world]) {
    final OpenKit kit when has(world) => kit,
    _ => null,
  };

  /// The same for turned land.
  TurnedKit? turned(int world) => switch (_kits[world]) {
    final TurnedKit kit when has(world) => kit,
    _ => null,
  };

  /// Whether [world] can be drawn now: it is walled, or its kit is here.
  bool isReady(int world) => !has(world) || _kits.containsKey(world);

  /// Draws [world] as a walled well until [forgetFailures]. Call it when its
  /// kit is needed and not there: a world never appears empty, and never
  /// changes in the middle of a run.
  void giveUp(int world) => _failed.add(world);

  /// Keeps the kits for [user] until [leave]. Returns how long its first run
  /// may wait for a kit: after the first run of the app, it is Play again.
  Duration enter(Object user) {
    final limit = _entered ? againLimit : loadLimit;
    _entered = true;
    _users.add(user);
    return limit;
  }

  /// When nobody uses them any more, frees all kits but that of the world in
  /// which runs begin. The view is gone as soon as a run is over, so without it
  /// Play again would have to read that kit anew.
  void leave(Object user) {
    _users.remove(user);
    if (_users.isNotEmpty) return;
    _keepOnly(const {});
  }

  void _keepOnly(Set<int> worlds) {
    _wanted
      ..clear()
      ..addAll(worlds);
    if (_start case final start?) _wanted.add(start);
    _kits.removeWhere((world, _) => !_wanted.contains(world));
    _uploading.removeWhere((world, _) => !_wanted.contains(world));
  }

  /// The worlds whose kit is in memory.
  Set<int> get loaded => {..._kits.keys, ..._uploading.keys};

  /// Tries again what failed. Only between runs, because a world would change
  /// its look.
  void forgetFailures() => _failed.clear();

  /// Loads what is missing of these worlds and frees all others, except that of
  /// the world in which the run began. Costs nothing if nothing has changed, so
  /// call it in every frame.
  void want(SceneRenderer renderer, Set<int> worlds) {
    _keepOnly(worlds);
    // Not that of the start, which is kept but not needed: to ask whether it is
    // open could work out its world anew.
    for (final world in worlds) {
      if (has(world) &&
          !_kits.containsKey(world) &&
          !_uploading.containsKey(world)) {
        _loading[world] ??= _load(renderer, world);
      }
    }
  }

  /// Sends one model to the GPU, if one is waiting. Call it once in a frame, so
  /// that no frame does more, and nothing is slow when it is first drawn.
  void uploadOne(SceneRenderer renderer) {
    final world = _uploading.keys.firstOrNull;
    if (world == null) return;
    final (kit, next) = _uploading[world]!;
    try {
      final model = kit.all[next];
      renderer.upload(model, copies: kit.copiesOf(model));
    } on Object catch (error, stack) {
      _uploading.remove(world);
      _fail(world, error, stack);
      return;
    }
    if (next + 1 < kit.all.length) {
      _uploading[world] = (kit, next + 1);
    } else {
      _uploading.remove(world);
      _kits[world] = kit;
    }
  }

  /// A run begins in [world]. Ends when its kit is ready or has failed, or
  /// after [limit]. Then the world is walled for this run. Frees all others.
  Future<void> prepare(
    SceneRenderer renderer,
    int world, {
    Duration limit = loadLimit,
  }) async {
    final run = ++_runs;
    _start = world;
    want(renderer, {world});
    if (isReady(world)) return;
    await _loading[world]?.timeout(limit, onTimeout: () {});
    if (run != _runs) return;
    while (_uploading.containsKey(world)) {
      uploadOne(renderer);
    }
    if (!isReady(world)) giveUp(world);
  }

  /// Ends when nothing is read for [world] any more.
  @visibleForTesting
  Future<void> settled(int world) async => await _loading[world];

  /// Until none is being read any more, whichever it is.
  @visibleForTesting
  Future<void> allSettled() async => await _loading.values.toList().wait;

  /// Never fails: a world without a kit is drawn as a walled well.
  Future<void> _load(SceneRenderer renderer, int world) async {
    try {
      final kit = await _read(renderer, world).timeout(loadLimit);
      if (_wanted.contains(world)) _uploading[world] = (kit, 0);
    } on Object catch (error, stack) {
      _fail(world, error, stack);
    } finally {
      // Not awaited: it is this same future.
      // ignore: unawaited_futures
      _loading.remove(world);
    }
  }

  void _fail(int world, Object error, StackTrace stack) {
    giveUp(world);
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'smashwell render',
        context: ErrorDescription('while loading the kit of world $world'),
      ),
    );
  }

  Future<WorldKit> _read(SceneRenderer renderer, int world) async {
    if (_source.turned[world] case final style?) {
      String file(String rest) => KitPlan.fileName(world, rest);
      final plan = TurnedPlan.parse(
        String.fromCharCodes(await _source.read(file('place.json'))),
      );
      final models = await renderer.readLand(
        await Future.wait([
          for (final name in plan.models) _source.read(file('$name.glb')),
        ]),
      );
      return TurnedKit(world, style, plan, models);
    }
    Future<KitPlan> planOf(int kit) async => KitPlan.parse(
      String.fromCharCodes(
        await _source.read(KitPlan.fileName(kit, 'kit.json')),
      ),
    );
    final mix = world < 0 ? EndlessWorld.byId(world).kits : null;
    final kit = mix?.kit ?? world;
    final plan = mix == null
        ? await planOf(kit)
        : KitPlan.mixed(mix, {
            for (final from in mix.all) from: await planOf(from),
          });
    final models = await renderer.readLand(
      await Future.wait([
        for (final name in plan.models) _source.read(plan.fileOf(kit, name)),
      ]),
    );
    return OpenKit(world, plan, models, kit: kit);
  }
}

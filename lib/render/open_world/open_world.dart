import 'dart:math' as math;

import 'package:smashwell/render/open_world/halo_pool.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/open_world/light_shapes.dart';
import 'package:smashwell/render/open_world/open_colors.dart';
import 'package:smashwell/render/open_world/room_light.dart';
import 'package:smashwell/render/open_world/world_span.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Everything around the shaft in one world that has a kit.
///
/// From far to near: one ground that comes closer slowly, two rows of
/// landmarks, props all around, points of light, and a frame around each pane.
/// All of it is solid, except for halos. Things appear [reach] metres below the
/// camera in the plain colour of the haze. What stands where follows from its
/// number alone, and only what is new in the view costs any work.
class OpenWorld {
  OpenWorld(this._renderer, this._kit, this.span) {
    final colors = OpenColors.of(span.world);
    _looks = [colors.firstLook, colors.secondLook];
    SceneSlot slot(KitPiece piece, SceneLook look) =>
        _keep(_renderer.addSlots(1, piece.model, look)).single;
    _ground = slot(_kit.ground, colors.groundLook);

    final tallest = _highest(_kit.landmarks);
    _landmarks = [
      for (final _ in _rows)
        _Row(
          sectionMetres,
          // Its base is at the lower end of its place.
          tallest - sectionMetres,
          () => _Standing(slot(_kit.landmarks.first, _looks.first)),
        ),
    ];
    // Exactly as many as fit, wherever the camera is.
    final height = _highest(_kit.props);
    _props = _Row(
      (reach + height) / (mostProps - 1),
      height,
      () => _Standing(slot(_kit.props.first, _looks.first)),
    );
    for (final piece in [..._kit.landmarks, ..._kit.props]) {
      for (final halo in piece.halos) {
        _discs[halo.radius] ??= _renderer.mesh(LightShapes.disc(halo.radius));
      }
    }

    final point = _renderer.mesh(LightShapes.point(pointWidth / 2));
    _points = [
      for (final look in _looks)
        _keep(_renderer.addBatched(point, look, copies: mostPoints ~/ 2)),
    ];
    _pointNumbers = [
      for (final batch in _points) List.filled(batch.length, -1),
    ];
    _frames = [
      for (var i = 0; i < mostFrames; i += _framesInBatch)
        ..._keep(
          _renderer.addBatched(
            _kit.frame.model,
            _looks.first,
            copies: _framesInBatch,
          ),
        ),
    ];
    _hide(_frames, 0);
  }

  /// How far down things are drawn. LAND in surface_color.glsl ends its haze
  /// here: at 1.5 times the end of the fog.
  static const reach = 96.0;

  /// How far below the camera the ground is at the start and the end of a
  /// world. It comes closer by the same share for every metre.
  static const farGround = 330.0;
  static const nearGround = 150.0;

  /// No part of the surroundings comes closer to the middle than this.
  static const free = 3.3;

  /// The height of a landmark that goes on.
  static const sectionMetres = 24.0;

  /// The most of each in view. See the table in docs/assets.md.
  static const mostProps = 26;
  static const mostPoints = 64;
  static const mostFrames = 18;
  static const _framesInBatch = 6;

  static const pointWidth = 0.1;
  static const _pointsReach = 60.0;

  /// Frames and points come into view over this many metres.
  static const _fadeMetres = 12.0;

  /// The two rows of landmarks: above and below the shaft in the picture, which
  /// is where a narrow one has space. The second is half a piece lower.
  static const List<({double angle, double far, double shift})> _rows = [
    (angle: -112 * math.pi / 180, far: 7.4, shift: 0.0),
    (angle: 68 * math.pi / 180, far: 7.9, shift: sectionMetres / 2),
  ];

  /// How far from the middle a landmark stands that does not go on.
  static const _loneFar = 7.4;

  // Metres to a prop, chosen by eye with the modeller's preview.
  static const _nearProp = 5.2;
  static const _farProp = 13.0;

  /// The screen is less than half as wide as it is high.
  static const _narrow = 0.62;
  static const _propJitter = 0.6;
  static const _secondProps = 0.3;

  final SceneRenderer _renderer;
  final OpenKit _kit;
  final WorldSpan span;

  final List<ScenePart> _parts = [];
  final Map<double, SceneModel> _discs = {};
  late final List<SceneLook> _looks;
  late final SceneSlot _ground;
  late final List<_Row> _landmarks;
  late final _Row _props;
  late final List<List<ScenePart>> _points;
  late final List<List<int>> _pointNumbers;
  late final List<ScenePart> _frames;
  int _usedFrames = 0;

  List<T> _keep<T extends ScenePart>(List<T> parts) {
    _parts.addAll(parts);
    return parts;
  }

  static double _highest(List<KitPiece> pieces) =>
      pieces.map((piece) => piece.mesh.high).reduce(math.max);

  /// Takes all of it out of the scene.
  void remove() => _renderer.remove(_parts);

  double get _roomMetres => (span.end - span.start) / WorldSpans.roomsInWorld;

  RoomLight roomAt(double depth) =>
      RoomLight.rooms[((depth - span.start) / _roomMetres).floor().clamp(
        0,
        WorldSpans.roomsInWorld - 1,
      )];

  SeededRandom _random(int layer, int number) =>
      SeededRandom(number, stream: 0x0e0000 + span.world * 0x100 + layer);

  /// Places everything for a camera at depth [camera]. [clear] is 0 at a border
  /// to another world and 1 away from it.
  void draw(double camera, {required double clear, required double seconds}) {
    final done = ((camera - span.start) / (span.end - span.start)).clamp(
      0.0,
      1.0,
    );
    _ground
      // Before its world begins, the ground of the one above is there.
      ..visible = clear > 0 && camera >= span.start && camera < span.end
      ..fade = clear
      ..moveTo(
        x: 0,
        depth: camera + farGround * math.pow(nearGround / farGround, done),
        z: 0,
      );
    // Counted from the start of the world, so that every run looks alike.
    final here = camera - span.start;
    for (final (i, row) in _landmarks.indexed) {
      row.draw(
        here - _rows[i].shift,
        (piece, n) => _placeLandmark(piece, i, n),
      );
    }
    _props.draw(here, _placeProp);
    _drawPoints(here, seconds);
    _usedFrames = 0;
  }

  /// Draws a frame around a pane. Call it for the nearest first, after [draw].
  void drawFrame(PaneState pane, double camera, double viewMetres) {
    if (_usedFrames == _frames.length) return;
    _frames[_usedFrames++]
      ..visible = true
      ..fade = math.min(1, (viewMetres - (pane.depth - camera)) / _fadeMetres)
      ..moveTo(x: 0, depth: pane.depth, z: 0)
      // Neighbours never look the same.
      ..turnTo(x: 0, y: pane.id * _goldenAngle, z: 0);
  }

  /// Call it after the last [drawFrame].
  void endFrames() => _hide(_frames, _usedFrames);

  static const _goldenAngle = 2.399963;

  static void _hide(List<ScenePart> parts, int first) {
    for (var i = first; i < parts.length; i++) {
      parts[i].visible = false;
    }
  }

  void offerHalos(HaloPool pool, List<double> strengths) {
    void offer(_Standing standing, int layer, int number) {
      final piece = standing.piece;
      if (piece == null) return;
      for (var i = 0; i < piece.halos.length; i++) {
        final halo = piece.halos[i];
        pool.offer(
          key: ((span.world * 8 + layer) * 100000 + number) * 8 + i,
          model: _discs[halo.radius]!,
          light: standing.light,
          x: standing.x + halo.x * standing.cos + halo.z * standing.sin,
          depth: standing.depth - halo.y,
          z: standing.z + halo.z * standing.cos - halo.x * standing.sin,
          radius: halo.radius,
          strength: strengths[standing.light.index],
        );
      }
    }

    for (final (i, row) in _landmarks.indexed) {
      row.forEach((piece, number) => offer(piece, i, number));
    }
    _props.forEach((piece, number) => offer(piece, _rows.length, number));
  }

  void _placeLandmark(_Standing standing, int row, int number) {
    final base = _rows[row].shift + (number + 1) * sectionMetres;
    if (number < 0 || span.start + base > span.end) return standing.hide();
    final room = roomAt(span.start + base - sectionMetres / 2);
    // One that goes on keeps its row through the whole world, or its ends would
    // show. The second row is for the others of the room.
    KitPiece? through;
    for (final piece in _kit.landmarks) {
      if (piece.goesOn) through ??= piece;
    }
    var count = 0;
    KitPiece? lone;
    for (final mark in room.landmarks) {
      if (mark <= _kit.landmarks.length && !_kit.landmarks[mark - 1].goesOn) {
        count++;
      }
    }
    if (count > 0 && (row > 0 || through == null)) {
      var skip = number % count;
      for (final mark in room.landmarks) {
        final piece = _kit.landmarks[mark - 1];
        if (!piece.goesOn && skip-- == 0) lone = piece;
      }
    }
    final piece = lone ?? through;
    if (piece == null) return standing.hide();
    final angle = lone == null
        ? _rows[row].angle
        // They change sides.
        : _rows[row].angle + (number.isOdd ? -0.5 : 0.35);
    final far = math.max(
      lone == null ? _rows[row].far : _loneFar,
      free + piece.mesh.inwards + 0.1,
    );
    standing.stand(
      piece,
      look: _looks,
      light: lone == null && row > 0 && room.hasSecond
          ? SceneLight.second
          : SceneLight.first,
      x: far * math.cos(angle),
      depth: span.start + base,
      z: far * math.sin(angle),
      // Its side towards -x looks at the shaft.
      turn: -angle,
    );
  }

  void _placeProp(_Standing standing, int number) {
    final random = _random(0, number);
    final depth =
        span.start +
        (number + _propJitter * random.nextDouble()) * _props.spacing;
    final room = roomAt(depth);
    if (number < 0 || depth > span.end || random.nextDouble() >= room.props) {
      return standing.hide();
    }
    final piece = _kit.props[random.nextInt(_kit.props.length)];
    // By the golden angle, so that neighbours are never on the same side.
    final angle = number * _goldenAngle + 0.6 * random.nextDouble();
    final far = _nearProp + (_farProp - _nearProp) * random.nextDouble();
    final x = _narrow * far * math.cos(angle);
    final z = far * math.sin(angle);
    final push = math.max(
      1,
      (free + piece.mesh.around + 0.1) / math.sqrt(x * x + z * z),
    );
    standing.stand(
      piece,
      look: _looks,
      x: x * push,
      depth: depth,
      z: z * push,
      turn: 2 * math.pi * random.nextDouble(),
      light: room.hasSecond && random.nextDouble() < _secondProps
          ? SceneLight.second
          : SceneLight.first,
    );
  }

  void _drawPoints(double here, double seconds) {
    for (final (layer, batch) in _points.indexed) {
      final spacing = _pointsReach / batch.length;
      final first = (here / spacing).ceil();
      for (var number = first; number < first + batch.length; number++) {
        final i = number % batch.length;
        final depth = (number + (layer == 0 ? 0 : 0.5)) * spacing;
        final part = batch[i];
        if (_pointNumbers[layer][i] != number) {
          _pointNumbers[layer][i] = number;
          part.visible =
              number >= 0 &&
              span.start + depth < span.end &&
              _random(1 + layer, number).nextDouble() <
                  roomAt(span.start + depth).points / mostPoints;
        }
        if (!part.visible) continue;
        part.fade = ((_pointsReach - (depth - here)) / _fadeMetres).clamp(
          0.0,
          1.0,
        );
        _driftPoint(part, layer, number, span.start + depth, seconds);
      }
    }
  }

  /// They drift around the shaft, never into it.
  void _driftPoint(
    ScenePart part,
    int layer,
    int number,
    double depth,
    double seconds,
  ) {
    final angle =
        number * _goldenAngle +
        1.3 * layer +
        (number.isEven ? 0.04 : -0.03) * seconds;
    final far = 3.6 + 5.4 * (number * 0.618034 % 1);
    final x = 0.7 * far * math.cos(angle);
    final z = far * math.sin(angle);
    final push = math.max(1, (free + pointWidth) / math.sqrt(x * x + z * z));
    part.moveTo(x: x * push, depth: depth, z: z * push);
  }
}

/// A place in a pool, and what stands there now.
class _Standing {
  _Standing(this._slot);

  final SceneSlot _slot;
  KitPiece? piece;
  SceneLight light = SceneLight.first;
  double x = 0;
  double depth = 0;
  double z = 0;
  double sin = 0;
  double cos = 1;

  void hide() {
    piece = null;
    _slot.visible = false;
  }

  void stand(
    KitPiece piece, {
    required List<SceneLook> look,
    required SceneLight light,
    required double x,
    required double depth,
    required double z,
    required double turn,
  }) {
    this
      ..piece = piece
      ..light = light
      ..x = x
      ..depth = depth
      ..z = z
      ..sin = math.sin(turn)
      ..cos = math.cos(turn);
    _slot
      ..show(piece.model, look[light.index])
      ..visible = true
      ..moveTo(x: x, depth: depth, z: z)
      ..turnTo(x: 0, y: turn, z: 0);
  }
}

/// A pool for things with a number, [spacing] metres apart. The base of thing
/// n is at least n and at most n + 1 spacings down. From n spacings, it reaches
/// [height] metres up.
class _Row {
  _Row(this.spacing, this.height, _Standing Function() make)
    : _pool = List.generate(
        ((OpenWorld.reach + height) / spacing).ceil() + 1,
        (_) => make(),
      ) {
    _numbers = List.filled(_pool.length, _none);
  }

  static const int _none = -1 << 40;

  final double spacing;
  final double height;
  final List<_Standing> _pool;
  late final List<int> _numbers;

  /// Things are placed when their top comes into reach, and stay until their
  /// base has passed.
  void draw(double camera, void Function(_Standing piece, int number) place) {
    final first = (camera / spacing).floor();
    for (var number = first; number < first + _pool.length; number++) {
      final i = number % _pool.length;
      if (_numbers[i] == number) continue;
      _numbers[i] = number;
      place(_pool[i], number);
    }
  }

  void forEach(void Function(_Standing piece, int number) visit) {
    for (var i = 0; i < _pool.length; i++) {
      if (_numbers[i] >= 0) visit(_pool[i], _numbers[i]);
    }
  }
}

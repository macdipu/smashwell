import 'dart:math' as math;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The walls of the shaft and the props that stand in their niches.
///
/// Section 0 begins at depth 0, and the count goes on through all rooms. What a
/// section looks like depends on its number alone, so it is the same at any
/// frame rate and in every run. Only a section that is new on the screen costs
/// any work.
class Shaft {
  Shaft(SceneRenderer renderer, this._models, SceneLook look)
    : _walls = renderer.addSlots(sections, _models.walls.first.model, look),
      _props = renderer.addSlots(propSections, _models.props.first, look);

  static const sectionMetres = 6.0;

  /// How many sections are drawn, counted from the one the camera is in. They
  /// reach at least 54 m down, where a wall shows under 3% of its own colour.
  /// The rest of the way to the end of the fog looks the same without them.
  static const sections = 10;

  /// Props stand in this many of them, so for at least 30 m. A niche further
  /// down is seen at too flat an angle to look into it.
  static const propSections = 6;

  /// Of four sections, this many have a prop.
  static const _propsInFour = 3;

  /// Keeps this choice apart from others with the same seed.
  static const _stream = 0x5af7;

  final WellModels _models;
  final List<SceneSlot> _walls;
  final List<SceneSlot> _props;

  /// The section in each slot now.
  final List<int> _wallNumbers = List.filled(sections, -1);
  final List<int> _propNumbers = List.filled(propSections, -1);
  SceneLook? _look;
  double _from = double.negativeInfinity;
  double _to = double.infinity;

  static SeededRandom _random(int number) =>
      SeededRandom(number, stream: _stream);

  /// Which of [count] walls section [number] shows, never the same as the
  /// section above or below. Repeats in a row would be easy to notice.
  static int variantOf(int number, int count) {
    assert(count > 2, 'an odd section needs one that neither neighbour has');
    final own = _random(number).nextInt(count);
    if (number.isEven) return own;
    // Even sections choose freely, and odd ones take what is left.
    final above = _random(number - 1).nextInt(count);
    final below = _random(number + 1).nextInt(count);
    var variant = own;
    while (variant == above || variant == below) {
      variant = (variant + 1) % count;
    }
    return variant;
  }

  /// How far section [number] is turned around +y, in radians. Its ends fit
  /// the next ones only at `number * 60 + k * 120` degrees.
  static double turnOf(int number) {
    final k = (_random(number)..nextUint32()).nextInt(3);
    return (number + 2 * k) % 6 * math.pi / 3;
  }

  /// The prop in section [number] and the place it stands in, or null.
  static ({int prop, int spot})? propOf(
    int number, {
    required int props,
    required int spots,
  }) {
    final random = _random(number)
      ..nextUint32()
      ..nextUint32();
    if (spots == 0 || random.nextInt(4) >= _propsInFour) return null;
    return (prop: random.nextInt(props), spot: random.nextInt(spots));
  }

  /// Shows what is ahead of a camera at depth [camera], but only whole sections
  /// between [from] and [to], because an open world has no walls.
  void draw(
    double camera,
    SceneLook look, {
    double from = double.negativeInfinity,
    double to = double.infinity,
  }) {
    if (!identical(look, _look) || from != _from || to != _to) {
      _look = look;
      _from = from;
      _to = to;
      _wallNumbers.fillRange(0, sections, -1);
      _propNumbers.fillRange(0, propSections, -1);
    }
    final first = camera ~/ sectionMetres;
    for (var number = first; number < first + sections; number++) {
      final slot = number % sections;
      if (_wallNumbers[slot] == number) continue;
      _wallNumbers[slot] = number;
      _placeWall(_walls[slot], number, look);
    }
    for (var number = first; number < first + propSections; number++) {
      final slot = number % propSections;
      if (_propNumbers[slot] == number) continue;
      _propNumbers[slot] = number;
      _placeProp(_props[slot], number, look);
    }
  }

  /// Hides all of it.
  void hide() {
    if (_look == null) return;
    _look = null;
    for (final slot in _walls) {
      slot.visible = false;
    }
    for (final slot in _props) {
      slot.visible = false;
    }
  }

  bool _hasSection(int number) =>
      number * sectionMetres >= _from && (number + 1) * sectionMetres <= _to;

  static double _middleOf(int number) => (number + 0.5) * sectionMetres;

  void _placeWall(SceneSlot slot, int number, SceneLook look) {
    slot
      ..show(_models.walls[variantOf(number, _models.walls.length)].model, look)
      ..visible = _hasSection(number)
      ..moveTo(x: 0, depth: _middleOf(number), z: 0)
      ..turnTo(x: 0, y: turnOf(number), z: 0);
  }

  void _placeProp(SceneSlot slot, int number, SceneLook look) {
    final wall = _models.walls[variantOf(number, _models.walls.length)];
    final choice = propOf(
      number,
      props: _models.props.length,
      spots: wall.propSpots.length,
    );
    slot.visible = choice != null && _hasSection(number);
    if (choice == null) return;
    final spot = wall.propSpots[choice.spot];
    // The place turns with its section.
    final turn = turnOf(number);
    final (sin, cos) = (math.sin(turn), math.cos(turn));
    slot
      ..show(_models.props[choice.prop], look)
      ..moveTo(
        x: spot.x * cos + spot.z * sin,
        depth: _middleOf(number) - spot.up,
        z: spot.z * cos - spot.x * sin,
      )
      ..turnTo(x: 0, y: spot.turn + turn, z: 0);
  }
}

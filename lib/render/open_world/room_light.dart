/// How one of the six rooms of an open world looks different from the others.
/// Copied from `openWorlds.rooms` in `tools/assets/style.json`. A test compares
/// them.
class RoomLight {
  const RoomLight({
    required this.glow,
    required this.second,
    required this.landmarks,
    required this.halos,
    required this.points,
    required this.props,
  });

  /// How strong the main light is on large areas and in halos, and the second
  /// one. Small things always glow in full.
  final double glow;
  final double second;

  /// The numbers of the landmarks that stand here.
  final List<int> landmarks;

  /// The most halos in view, and how many points are.
  final int halos;
  final int points;

  /// The share of the places for props that have one.
  final double props;

  /// Landmarks and props only take the second light where it is this strong.
  bool get hasSecond => second >= 0.7;

  static const rooms = [
    // Meet, Practise, Calm, Mix, Push and Test.
    RoomLight(
      glow: 0.85,
      second: 0.4,
      landmarks: [1],
      halos: 6,
      points: 32,
      props: 0.75,
    ),
    RoomLight(
      glow: 0.85,
      second: 0.7,
      landmarks: [1, 2],
      halos: 6,
      points: 32,
      props: 0.75,
    ),
    RoomLight(
      glow: 1,
      second: 1,
      landmarks: [2],
      halos: 8,
      points: 64,
      props: 1,
    ),
    RoomLight(
      glow: 0.9,
      second: 0.9,
      landmarks: [1, 3],
      halos: 6,
      points: 32,
      props: 0.75,
    ),
    RoomLight(
      glow: 0.7,
      second: 0.5,
      landmarks: [1, 2],
      halos: 4,
      points: 24,
      props: 0.5,
    ),
    RoomLight(
      glow: 0.5,
      second: 1,
      landmarks: [1, 2, 3],
      halos: 4,
      points: 16,
      props: 0.25,
    ),
  ];
}

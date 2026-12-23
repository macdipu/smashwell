import 'package:equatable/equatable.dart';

/// Placeholder rule so the engine, its tests and the app wiring exist from
/// day one. Replace with the real game rules.
class Score extends Equatable {
  const Score(this.value) : assert(value >= 0, 'score is never negative');

  static const zero = Score(0);

  final int value;

  Score add(int points) {
    if (points < 0) throw ArgumentError.value(points, 'points', 'negative');
    return Score(value + points);
  }

  @override
  List<Object?> get props => [value];
}

import 'package:bloc/bloc.dart';
import 'package:game_engine/game_engine.dart';

/// Holds the run's score. Rules live in game_engine; the cubit only
/// orchestrates, and Flame components send it intents (ADR-0001).
class ScoreCubit extends Cubit<Score> {
  ScoreCubit() : super(Score.zero);

  void scored(int points) => emit(state.add(points));

  void reset() => emit(Score.zero);
}

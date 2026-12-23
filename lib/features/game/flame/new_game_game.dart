import 'package:flame/game.dart';
import 'package:flame_bloc/flame_bloc.dart';
import 'package:new_game/features/game/cubit/score_cubit.dart';
import 'package:new_game/features/game/flame/tap_target_component.dart';

class NewGameGame extends FlameGame {
  NewGameGame({required this.scoreCubit});

  final ScoreCubit scoreCubit;

  @override
  Future<void> onLoad() async {
    await world.add(
      FlameBlocProvider<ScoreCubit, dynamic>.value(
        value: scoreCubit,
        children: [TapTargetComponent(position: Vector2.zero())],
      ),
    );
  }
}

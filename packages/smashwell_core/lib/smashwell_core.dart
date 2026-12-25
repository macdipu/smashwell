/// Smashwell game rules: economy, collisions and the room builder.
///
/// This package is plain Dart. It must never depend on Flutter, Flame or
/// flame_3d, so the engine can be replaced.
library;

export 'src/balance/balance.dart';
export 'src/balance/level_balance.dart' show BallBudget, LevelBalance;
export 'src/levels/level_room.dart';
export 'src/levels/room_builder.dart';
export 'src/levels/room_check.dart' hide FairBeginning;
export 'src/levels/room_recipe.dart' show checkPurpose;
export 'src/levels/run_rooms.dart';
export 'src/levels/safe_room.dart' show SafeRoom, loadSafeRooms;
export 'src/levels/segment.dart';
export 'src/random/seeded_random.dart';
export 'src/sim/aim.dart';
export 'src/sim/fixed_step.dart';
export 'src/sim/game_event.dart';
export 'src/sim/game_sim.dart';
export 'src/sim/game_state.dart'
    show
        BallState,
        DoorState,
        GameState,
        GemState,
        PaneState,
        PowerUpState,
        RodsState,
        RunEndReason,
        RunPhase,
        WindState,
        maxLiveBalls;
export 'src/sim/iris_blades.dart';
export 'src/sim/kinds.dart';
export 'src/sim/room_plan.dart'
    show
        DoorPlacement,
        GemPlacement,
        PanePlacement,
        PowerUpPlacement,
        RodsPlacement,
        RoomPlan,
        RoomSource,
        WindPlacement;
export 'src/sim/shard_layout.dart' show ShardDataException, ShardLayout;
export 'src/sim/well_game_sim.dart' show WellGameSim;

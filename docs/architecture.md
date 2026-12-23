# Architecture

## Layers

```
lib/app      screens, saving, audio, ads, analytics
   |
lib/render   flame_3d scene, camera, shard pool, effects
   |
packages/smashwell_core   rules, economy, collisions, room builder
```

A layer may use the ones below it, never the ones above. `core` is plain Dart and is tested with `dart test`.

## How the layers talk

- `render` turns touches into a throw direction and passes it to `core`.
- `core` advances in fixed steps of 1/60 s and returns a list of events.
- `render` and `app` react to events. They never change game state directly.

```dart
abstract interface class GameSim {
  GameState get state;
  void throwBall(Aim aim);
  void usePowerUp();
  void continueRun();
  List<GameEvent> step(); // exactly one 1/60 s step
}
```

Events: `BallThrown`, `PaneCracked`, `PaneBroken` (with released shard IDs and hit point), `GemBroken`, `GemMissed`, `StreakLevelChanged`, `Crashed`, `PowerUpCollected`, `PowerUpUsed`, `PowerUpEnded`, `RoomEntered`, `WorldEntered`, `RunEnded`.

## Game loop

- Add frame time to an accumulator and run as many fixed steps as fit, at most 5 per frame.
- Draw moving things between their last two positions, so motion is smooth at any frame rate.
- `core` has no clock. Time is the step count.

## Coordinates

- Data uses depth as positive metres going down.
- The render layer uses `y = -depth`. Convert in one place only.
- Every 1,000 m, move the scene back towards the origin to avoid precision errors. Depth in `core` is not changed.

## Physics

- Written in `core`: moving sphere against flat pane, shard outline, box and sphere. No physics package, because Forge2D is 2D only.
- Use swept tests. At 30 m/s a ball moves 0.5 m per step and would pass through thin glass otherwise.
- Shards are visual only: gravity, spin and fade, with no collisions.

## Random numbers

Write a small seeded generator in `core` (PCG32) with a test of its published outputs. Seeds are 0 to 2^32 - 1, and a stream number separates uses of the same seed. `dart:math` `Random` does not promise the same sequence in future versions.

## Performance limits

| Item | Limit |
| --- | --- |
| Frame rate on the low phone | 60 fps, never below 45 |
| Live shards | 60, from a pool, faded out within 1.5 s |
| Live balls | 24, from a pool |
| Triangles on screen | 60,000 |
| Memory | 300 MB |
| Download size | 60 MB |
| New objects per frame during play | None in `core` steps, as far as practical |

When the shard pool is full, reuse the oldest shard.

## Loading

Load the next world's assets during room 3 of the current world. Free the previous world's assets in room 2 of the new one. The change must never show a loading screen or drop a frame below 45 fps.

## flame_3d

Known from its [package page](https://pub.dev/packages/flame_3d): it is experimental, needs Flutter 3.47 or newer, uses Flutter GPU and Impeller, was tested on Android, and advises against production use. During development, run with `flutter run --enable-flutter-gpu`.

**Proved in T004 with flame_3d 0.3.2:**

- **GLB files load.** Export them uncompressed, under 65,535 vertices per mesh, with one object per shard. Draco files fail. GLB colours and alpha mode are not used: colours come from the style data.
- **See-through glass works** with our own shader and `SceneBatch`. The built-in lit material ignores alpha. Solids draw first, near to far, then see-through parts far to near, back faces before front faces.
- **Glass edges come from the shape.** A face whose own normal, before the object turns, is not straight up or down is an edge. Edge strength is 1 for glass and 0 for gems and balls. `preview.py` copies this formula, so change both together, and run `tools/assets/test_preview.py` after any shader change. The preview does not draw the white gem rim, which is a separate shader term that is 0 for glass.
- **Release builds** need `io.flutter.embedding.android.EnableFlutterGPU` set to `true` in the Android manifest, and Android 10 (API 29) or newer. Devices with a Vivante GPU cannot run it.
- **Draw calls:** flame_3d has no instancing. A see-through part costs two calls and a solid part one. `SceneBatch` can join up to 32 parts that share a look.
- **There is no anti-aliasing setting,** so edges are jagged.

**Still not known:** how many meshes a cheap phone draws at 60 fps. Only gate 1 can answer this.

Fallbacks:

| Problem | Fallback |
| --- | --- |
| GLB does not load (not needed, see T004) | Export our own mesh file (points, normals, UVs, triangles) and build meshes from it |
| No see-through materials (not needed, see T004) | Solid pale glass with bright edges and wide gaps between shards |
| Too slow | Join shards with `SceneBatch`, fewer shards and lower render size, then ask the owner about Unity or Godot |

All flame_3d code stays in `lib/render/`, behind an interface called `SceneRenderer`.

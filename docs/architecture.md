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
- **See-through glass works** with our own shader and `SceneBatch`. The built-in lit material ignores alpha. Solids draw first, near to far, then see-through parts far to near. Glass is drawn only from its near side. Other see-through things, such as a fading ball, are drawn back faces before front faces.
- **Glass edges come from the shape.** A face whose own normal, before the object turns, is not straight up or down is an edge. Edge strength is 1 for glass and 0 for gems and balls. `preview.py` copies the glass part of the shader, so change both together, and run `tools/assets/test_preview.py` after any shader change. `preview_well.py` copies the wall part, and the same test checks it. No preview draws the game's metal, gem glow or white gem rim.
- **Release builds** need `io.flutter.embedding.android.EnableFlutterGPU` set to `true` in the Android manifest, and Android 10 (API 29) or newer. Devices with a Vivante GPU cannot run it.
- **Draw calls:** flame_3d has no instancing. A solid part and glass cost one call, other see-through parts two. `SceneBatch` can join up to 32 parts that share a look.
- **There is no anti-aliasing setting,** so edges are jagged.

**Finishes (T018a).** One shader draws every surface. `SceneLook.finish` picks a branch by a number that is the same for a whole draw call, so there are no extra draw calls, passes or textures:

| Finish | What it does |
| --- | --- |
| `matte` | Own colour times the light, then linear fog. The default |
| `wall` | From the main colour to the dark colour by `light × (1 - distance / fog end)²`. The light is `0.2 + 0.65 × wrap²`, where wrap is half of 1 plus the cosine to the light, so it falls smoothly all the way round and no side of the shaft is one flat colour. Shadows take the dark colour, not black. It ignores the start of the fog |
| `glass` | Matte, plus white and opacity by `slant × (0.25 + 0.6 × slant)`, where slant is 1 minus the cosine of the viewing angle, plus one soft stripe like a window's reflection. The stripe adds up to 0.2 of light and no opacity, so one pane lets about 75% through everywhere. Edges stay solid white. The default when edge strength is over 0 |
| `metal` | Mirrors a made-up bright sky, a dark band and `mirrorColor`, with a small highlight |
| `gem` | Brightest where the line of sight passes nearest to its middle. Fog takes the square of its usual share, so a gem half way into the fog keeps 75% of its colour. Not for batched parts |

**Walls and props (T019b).** `Shaft` in `lib/render/well/shaft.dart` draws 12 wall sections and the props of the nearest 6, so a prop is there for at least 30 m. Three of four sections have one prop. Each part is one draw call. Sections are counted from depth 0 through all rooms, and the wall, its turn, the prop and its place follow from that number alone through `SeededRandom`. A slot is set again only when its section changes. Worlds 2 to 12 use the shapes of world 1 in their own colours until they have their own. The wall texture is not used.

**Glints (T018c).** `Glints` in `lib/render/well/glints.dart` shows sparks at every `PaneBroken`: 12 for a ball and 24 for a crash, from a pool of 24. When the pool is full, the oldest make room. Where a glint is follows from the event and its age alone, so it is the same at any frame rate. All glints are one batch and cost one draw call and 192 triangles while any is live. Their shape, 8 triangles each, is made in code by `SceneRenderer.sparks`, because it is too simple for a file. They are hidden within 1.5 m of the camera and left out with reduced motion.

The numbers are in `shaders/smashwell/surface_color.glsl`, and a test checks that the finishes have the same order there and in `SceneFinish`.

**Still not known:** how many meshes a cheap phone draws at 60 fps. Only gate 1 can answer this.

Fallbacks:

| Problem | Fallback |
| --- | --- |
| GLB does not load (not needed, see T004) | Export our own mesh file (points, normals, UVs, triangles) and build meshes from it |
| No see-through materials (not needed, see T004) | Solid pale glass with bright edges and wide gaps between shards |
| Too slow | Join shards with `SceneBatch`, fewer shards and lower render size, then ask the owner about Unity or Godot |

All flame_3d code stays in `lib/render/`, behind an interface called `SceneRenderer`.

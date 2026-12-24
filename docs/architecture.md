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

Load the next world's assets during room 5 of the current world. Free the previous world's assets in room 2 of the new one. The change must never show a loading screen or drop a frame below 45 fps.

## flame_3d

Known from its [package page](https://pub.dev/packages/flame_3d): it is experimental, needs Flutter 3.47 or newer, uses Flutter GPU and Impeller, was tested on Android, and advises against production use. During development, run with `flutter run --enable-flutter-gpu`.

**Proved in T004 with flame_3d 0.3.2:**

- **GLB files load.** Export them uncompressed, under 65,535 vertices per mesh, with one object per shard. Draco files fail. GLB colours and alpha mode are not used: colours come from the style data.
- **See-through glass works** with our own shader and `SceneBatch`. The built-in lit material ignores alpha. Solids draw first, near to far, then see-through parts far to near. Glass, metal and sparks are drawn only from their near side. Other see-through things, such as a fading ball, are drawn back faces before front faces.
- **Glass edges come from the shape.** A face whose own normal, before the object turns, is not straight up or down is an edge. Where a pixel is on the band comes from its height in the file: 0 at the outer side, 0.025 m at the flat glass. So a glass model needs corners at height 0. Edge strength is 1 for glass and 0 for gems and balls. `preview.py` copies the glass part of the shader, so change both together, and run `tools/assets/test_preview.py` after any shader change. `preview_well.py` copies the wall and gem parts, and the same test checks them. No preview draws the game's metal, the white gem rim or the fog on gems.
- **Release builds** need `io.flutter.embedding.android.EnableFlutterGPU` set to `true` in the Android manifest, and Android 10 (API 29) or newer. Devices with a Vivante GPU cannot run it.
- **Draw calls:** flame_3d has no instancing. A solid part and glass cost one call, other see-through parts two. `SceneBatch` can join up to 32 parts that share a look.
- **Smooth edges (T018d).** flame_3d has no setting for them and makes textures with 1 sample. `SmoothBackend` in `lib/render/flame3d/` replaces its backend and draws into textures with 4 samples, which the GPU joins at the end of the pass. `--dart-define=SMOOTH_EDGES=false` turns it off. If `GpuContext.doesSupportOffscreenMSAA` is false or the textures cannot be made, the picture is drawn as before, with jagged edges. Flutter GPU says false for OpenGL ES drivers that only have `EXT_multisampled_render_to_texture`, so a cheap phone may get no smooth edges. This is not measured on a phone yet.
- **Vertex colours are dropped** by flame_3d's GLB loader. `ShadedModel` reads the red channel of `COLOR_0` itself, as the baked shadow: 1 in the open, 0 in full shade. A file without vertex colours counts as open. Bytes, shorts and floats work.

**Finishes (T018a).** One shader draws every surface. `SceneLook.finish` picks a branch by a number that is the same for a whole draw call, so there are no extra draw calls, passes or textures:

| Finish | What it does |
| --- | --- |
| `matte` | Own colour times the light, then linear fog. The default |
| `wall` | From the dark colour (`shadeColor`) to the main colour by `0.85 × wrap² × baked shadow`, at 0.8 of its brightness in the open and 0.2 in full baked shadow, so the well is dark stone like the one painted on the screens, where wrap is half of 1 plus the cosine to the light, so it falls smoothly all the way round. On top comes a soft shine in `edgeColor` on edges between the light and the camera, and a weak second light from the other side. Near walls get stronger colours. All of it fades to the fog colour by `(1 - distance / fog end)²`. It ignores the start of the fog |
| `glass` | Matte, plus white and opacity by `slant × (0.25 + 0.6 × slant)`, where slant is 1 minus the cosine of the viewing angle, plus a wide and a thin soft stripe like a window's reflection. The stripes add up to 0.2 of light and no opacity, so a near pane lets about 75% through everywhere. Beyond 5 m it gets clearer towards the middle of the shaft. An edge is a tinted band with a bright line on its inner side and a fainter one on its outer side, and becomes all bright between 4 and 12 m. The default when edge strength is over 0 |
| `metal` | Mirrors a made-up sky that is brightest at the horizon, a dark line, `mirrorColor` below it and one lamp, with a light rim |
| `gem` | Two lamps give each facet its own brightness, three more make facets flash as it turns, and a line cuts each facet in two. The line of sight bends at each facet, so the small glow at its middle shows in another place in each. All facets get brighter with depth, by 0.005 of the way to the full colour for each metre and at most 0.2, so that a far gem stands out while its facets still differ. Fog takes the square of its usual share, so a gem half way into the fog keeps 75% of its colour. Not for batched parts |

| `land` | Something in an open world, always solid. `COLOR_0` chooses its colour: blue is the slot (0, 1/3 and 2/3 for its own three colours, 1 for the part that glows), red the baked shadow, green the light it receives. The colours of the two lights are set for the whole picture with `setLight`. It turns into the haze with distance and is gone at 96 m. A fade adds haze |
| `halo` | Soft added light on a flat disc or band. It hides nothing, and is gone at 4 m and at 64 m. One draw call each |

**Open worlds (T029c, unfinished).** `Surroundings` in `lib/render/well/surroundings.dart` draws everything around the shaft. A world whose kit is loaded is an `OpenWorld`, and every other one is the old well (`Shaft`). This is decided when a world is 120 m away and does not change while it is in view.

- **Kit files.** `KitLibrary` reads `assets/models/w<world>_kit.json` and the models it counts: `ground_01`, `frame_01`, `mark_<n>` and `thing_<n>`. The JSON has `landmarks`, `props`, `goesOn` (numbers of landmarks that join themselves above and below) and `halos` (for each model: `x`, `y`, `z`, `radius`, with y up as in the GLB file). A new kit needs its files and its number in `KitLibrary.made`, which is empty now, so the game is unchanged.
- **Loading.** `readKitModel` reads one object with one material and no transform, in an isolate. `MeshSurface` writes the bytes for the GPU itself, because flame_3d makes one Dart object for every corner. The next kit is loaded from room 5 on, and a kit is dropped as soon as its world is behind the camera. A kit that fails is reported once, and its world shows the old well.
- **What stands where** follows from the world and the number of the piece alone: two rows of landmarks 24 m apart, at most 26 props, 64 points in 2 batches, 18 frames in 3 batches, and rings for up to 8 openings of gap panes in 2 batches.
- **Halos.** `HaloPool` draws at most 8 and keeps them under 12% of the picture each (20% around a frame) and 40% together. They come and go over 6 m of falling.
- **Colours.** `OpenColors` holds five colours for each world and works out the rest as `tools/assets/lib/looks.py` does. Tests compare both with `style.json` and with values printed by `looks.py`.
- **To look at it,** build with `--dart-define=WORLD=2`. `test/render/gpu/open_world_test.dart` measures a kit from any folder with `--dart-define=KIT=<folder>` and saves pictures with `--dart-define=PICTURES=<folder>`.

**Walls and props (T019b).** `loadModel` leaves out the flat ends of wall sections (`openEnds`), because the light on them showed as thin rings where two sections meet. `Shaft` in `lib/render/well/shaft.dart` draws 10 wall sections and the props of the nearest 6, so a prop is there for at least 30 m. Three of four sections have one prop. Each part is one draw call. Sections are counted from depth 0 through all rooms, and the wall, its turn, the prop and its place follow from that number alone through `SeededRandom`. A slot is set again only when its section changes. Worlds 2 to 12 use the shapes of world 1 in their own colours until they have their own. The wall texture is not used.

**Glints (T018c).** `Glints` in `lib/render/well/glints.dart` shows sparks at every `PaneBroken`: 12 for a ball and 24 for a crash, from a pool of 24. When the pool is full, the oldest make room. Where a glint is follows from the event and its age alone, so it is the same at any frame rate. All glints are one batch and cost one draw call and 192 triangles while any is live. Their shape, 8 triangles each, is made in code by `SceneRenderer.sparks`, because it is too simple for a file. They are hidden within 1.5 m of the camera and left out with reduced motion.

They use the finish `spark`: white in the middle, `edgeColor` towards the tips, and mostly added light, so they hide little.

The numbers are in `shaders/smashwell/surface_color.glsl`, and a test checks that the finishes have the same order there and in `SceneFinish`.

**Still not known:** how many meshes a cheap phone draws at 60 fps. Only gate 1 can answer this.

Fallbacks:

| Problem | Fallback |
| --- | --- |
| GLB does not load (not needed, see T004) | Export our own mesh file (points, normals, UVs, triangles) and build meshes from it |
| No see-through materials (not needed, see T004) | Solid pale glass with bright edges and wide gaps between shards |
| Too slow | Join shards with `SceneBatch`, fewer shards and lower render size, then ask the owner about Unity or Godot |

All flame_3d code stays in `lib/render/`, behind an interface called `SceneRenderer`.

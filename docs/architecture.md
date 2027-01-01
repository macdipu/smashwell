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

Events: `BallThrown`, `BallExploded`, `PaneCracked`, `PaneBroken` (with released shard IDs and hit point), `GemBroken`, `GemMissed`, `StreakLevelChanged`, `Crashed`, `PowerUpCollected`, `PowerUpUsed`, `PowerUpEnded`, `RoomEntered`, `RoomEnded`, `WorldEntered`, `RunEnded`. Why a run ended is `endReason` in the state. A door and rods have no events of their own: they come as `PaneCracked`, `PaneBroken` and `Crashed` with `type` null and `obstacle` set. The state lists them in `doors` and `rods`, beside `panes`. Wind zones are in `winds` and send no events. Linked panes share a `link` in the state and send one `PaneBroken` each when they shatter together. The Heart pane sends `PaneCracked` for its first three hits, also after a `BallExploded`. A ball that explodes during Burst sends one `BallExploded` with the point, then a `PaneBroken` for each thing it cleared and a `PaneCracked` for a Heart pane that holds, and has left the state by then. The `x` and `z` of these are those of the explosion, also for a pane that has no glass there, but for a button its own middle.

`RunAnalytics` in `lib/app/analytics/` turns these events into those of `docs/release.md` and gives them to an `AnalyticsSink`. `PlayingView` tells it when a run starts, is drawn, fails or is left. An error in it is only logged, and the file is written in the background.

## Game loop

- Add frame time to an accumulator and run as many fixed steps as fit, at most 5 per frame.
- Draw moving things between their last two positions, so motion is smooth at any frame rate. This also holds for the turn of a rotating pane (`angle`), the opening of an iris pane (`opening`), the place of a circling gem (`x` and `z`), the opening of a door (`slide`) and the swing of rods (`swing`), each with its `previous` value. Where the blade of an iris pane is follows from its `opening` through `Balance.irisBlades`, which the rules use too. Once the run has ended, both values are the same.
- `core` has no clock. Time is the step count.

## Coordinates

- Data uses depth as positive metres going down.
- The render layer uses `y = -depth`. Convert in one place only.
- In the turned world only the land has another up, see "The turned world". `SceneSpace` works that out too.
- Every 1,000 m, move the scene back towards the origin to avoid precision errors. Depth in `core` is not changed.

## Physics

- Written in `core`: moving sphere against flat pane, shard outline, box, sphere and level rod (`timeToRod` in `sweep.dart`). No physics package, because Forge2D is 2D only.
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

Load the next world's assets during room 5 of the current world. Free the previous world's assets in room 2 of the new one. The change must never show a loading screen or drop a frame below 45 fps. "Loading a kit" below says how open worlds do it.

**Rooms.** `RunRooms` in `core` builds the rooms of a run. The simulation asks for the first two when it is made, and for one more in the step after each room begins, 30 s before the camera gets there. Building a room there and then took up to 48 ms on a PC, too long for a frame on a phone. So call `prepare()` once in each frame, and while Home or the countdown is shown. It makes one try, mostly 0.25 ms on that PC and seldom over 1 ms, so a room is ready after 50 frames at the latest. A step that takes in a ready room took under 0.3 ms.

```dart
final segments = loadSegments(segmentTexts, balance);
final builder = RoomBuilder(
  balance,
  segments: segments,
  safeRooms: loadSafeRooms(safeTexts, segments, balance),
);
final rooms = RunRooms(builder, seed: seed, onSafeRoom: logSafeRoom);
final sim = WellGameSim(
  balance, seed: seed, glass: glass, rooms: rooms.planOf);
```

Both loaders take the texts of the files by name. `w01_room.json` is not a segment, so leave it out. Keep one `RoomBuilder` for all runs, and make a new `RunRooms` for each. The look of a room of Endless follows from the seed of the run and `room` in the state, see "Endless worlds" below. `GameRuns.seedOf` gives that seed to `WellView`, the screens and the save.

## Kits of open worlds

**Changing in stage R.** The turned world below takes the place of this section, world by world from T063 on. Until then the game shows what is described here.

The code is in `lib/render/open_world/`. `Surroundings` draws everything around the play zone: an open world from its kit, and the walled well for every world without one. Glass, gems, balls and obstacles are drawn by the same code in both.

**Which worlds are open.** `KitLibrary.made` lists the worlds whose kit is drawn from `assets/models/`. So far that is only world 2, Moss Valley. All others are walled. A room of Endless is open only if all kits are made that it takes things from, see "Endless worlds" below. To switch a world on, add its files and its number. To switch it off, take the number out. `--dart-define=KIT=<folder>` takes the kits from a folder of the device instead, for tests and pictures.

**The rooms come from `RunRooms`**, through `GameRuns` in `lib/app/runs/`. The renderer expects the next world after room 6, so a run that repeats a world would show a false border.

### Files

| File | What it is |
| --- | --- |
| `wNN_ground_01.glb` | The far ground, with y 0 at its level |
| `wNN_frame_01.glb` | One frame for all panes, around the axis, with its open side towards +x and already 0.12 m below the pane |
| `wNN_mark_MM.glb` | Landmarks from 01 on. The origin is at the foot |
| `wNN_thing_MM.glb` | Props from 01 on |
| `wNN_kit.json` | The rest, see below |

All shapes of a file become one part, so it costs one draw call. Every corner needs a `COLOR_0`, whose layout is in `docs/assets.md`. No file may have more than 65,535 corners. Six frames share a draw call, so together they may not have more either.

```json
{
  "landmarks": 3,
  "props": 4,
  "goesOn": [1],
  "halos": {
    "mark_01": [{ "x": 0.6, "y": 18.2, "z": 3.3, "radius": 5.2 }]
  }
}
```

- `landmarks` and `props`: how many files there are, 1 to 9.
- `goesOn`: numbers of the landmarks whose pieces of 24 m stand on each other. They stand in every room, or a stem would end in the air.
- `halos`: for `mark_NN` or `thing_NN`, the middle of each soft light in metres from the origin of the file, with y up, and its radius, up to 8 m. The light of frames comes from the renderer.

A kit with a mistake is refused while it loads, also one whose frame is too large, and the world is walled until the next run. A bad kit never stops a run.

### Colours

The colours come from `OpenColours`, a copy of `openWorlds` in `style.json` that a test compares. `OpenPaint` makes the looks from them. A world with a kit has `kitColours` there: three colours for `near` (frames, landmarks and props) and three for `ground`, for slots 0, 1/3 and 2/3. They do not change with the light of the room. A world without them gets the colours in the table, until its kit has its own. The blue channel of a corner chooses one of these:

| Slot | Frames, landmarks, props | Far ground |
| --- | --- | --- |
| 0 | `groundColour2` with 25% of the large main light: caps and leaves | `groundColour` |
| 1/3 | `groundColour2` with 12% of the large main light | `groundColour2` |
| 2/3 | `groundColour2` with 18% of the second light: stems, wood and stone | `groundColour2` with 50% of the large main light |
| 1 | The small main light. It has less haze | The same |

The large main light is mixed with the haze by the share of the room. A model cannot say that a glowing part has the second light or is a large one, so parts in slot 1 always have the main light.

**The light that leads (T029g).** `RoomLight.lead` says how far the second light takes the place of the main one: the difference of their shares, divided by 0.5, from 0 to 1. That is 1 in Test and 0 in all other rooms, which look exactly as they would without a second light. In the first 3 s of a room it changes with the shares, without a step. `OpenPaint` works out the colours, so it costs no draw call and nothing in the shader.

- **Halos** go from one light to the other and have its full share: 100% in Test, where the main light has 50%.
- **What is near** receives the main light until the middle of the change, and the second one after it. Both together would be too light behind the edges of glass. It takes 50% of the second light with the own colours of a kit, and 30% with the colours of the table.
- **The far ground** receives none of the second light. It is behind most of the edge of a pane, and a lit river there was the main reason for places under the limit.
- The points of each light, slot 2/3 of what is near, and all small lights stay as they are.

**Darker in the main light (T029h).** While the main light leads, `OpenPaint` shows landmarks and props, and the light on the far ground, at 75% (`mainSurfaces`), and halos at 60% (`mainHalos`). In Test both have 100%, because there the second light is held back already, and in between they change with `lead`. In full, stems, caps and halos behind a pane were too light for its edge. One share for all slots keeps the hues. Glowing parts, points, the far ground's own colours, frames and their halos stay as they are. A frame lies behind 39 to 70% of the edge and comes with the pane, so with darker frames all the rest had to be darker too. Halos get a darker colour and not less `strength`, so the same ones are chosen as before. The rule holds for every open world.

Two finishes were added. `land` is solid and takes these colours, the baked shadow and the received light. The haze covers a piece fully at 51 m. `halo` is a flat disc that only adds light. See-through parts write depth, so halos are sorted by height alone and cost one draw call each. `land` cannot be see-through.

### How well things stand out

The app draws the scene at the full size of the screen: `Flame3dSceneRenderer.renderScale` is 1 and nothing sets it. A phone 1080 pixels wide shows 1080, so `open_world_test.dart` measures there. These are the lowest values at 7, 15 and 30 m, with the kit of w02 (which w12 borrows), and the same at 360 pixels, which no phone draws unless `renderScale` is lowered to a third:

| What | Limit | 1080 pixels | 360 pixels |
| --- | --- | --- | --- |
| Ball, w02 | 0.22 | 0.337, 0.405, 0.428 | 0.311, 0.415, 0.341 |
| Ball on flat glass, w02 | 0.22 | 0.264, 0.401, 0.385 | 0.246, 0.378, 0.299 |
| Ball, w12 | 0.22 | 0.359, 0.459, 0.468 | 0.333, 0.451, 0.376 |
| Ball on Heart glass, w12 | 0.22 | 0.266, 0.420, 0.391 | 0.246, 0.398, 0.309 |
| Edge of flat glass, w02 | 0.25 | 0.265, 0.340, 0.386 | just under 0.25, 0.292, 0.328 |
| Edge of Heart glass, w12 | 0.25 | 0.366, 0.554, 0.704 | 0.353, 0.526, 0.593 |

Gems and power-ups need 0.14. This is the lowest of their values at 7, 15 and 30 m, always the one at 7 m, at 1080 pixels. The glass is a flat pane 1.5 m below or above them, and world 1 is the walled well:

| What | w01 alone, on glass, behind glass | w02 | Colours of w12 |
| --- | --- | --- | --- |
| Amber | 0.349, 0.277, 0.267 | 0.425, 0.332, 0.322 | 0.474, 0.351, 0.352 |
| Jade | 0.238, 0.174, 0.174 | 0.363, 0.268, 0.268 | 0.324, 0.225, 0.240 |
| Star | 0.301, 0.226, 0.193 | 0.374, 0.247, 0.253 | 0.335, 0.206, 0.216 |
| Feather | 0.372, 0.266, 0.276 | 0.389, 0.290, 0.294 | 0.518, 0.377, 0.380 |

The 360 pixels are from before the second light led (T029g) and surfaces were made darker (T029h). Both tables come from four places in each measured room, so they are samples and not the lowest of a world.

**Edges of glass (T029g, T029h).** Limit 0.25, at 1080 pixels. The first row is rooms 1 to 5, the others Test:

| World | Measured | Lowest |
| --- | --- | --- |
| w02, rooms 1 to 5 | 4,250 values: every 1.5 m, panes 6, 6.5, 7, 7.5, 8 and 9 m away, their number and turn changing; again with other numbers at 6 and 7 m; the weakest turn of the frame, pane 2, at 6 m; every 0.25 m around the worst places | Mix 0.2541 at 6.25 m, Calm 0.2570 at 120.5 m, Meet 0.2589 at 135.25 m, Practise 0.2605 at 117 m, all 6 m away, and Push 0.2680 at 97.5 m, 8 m away |
| w02 | All of Test: every 1.5 m, panes 6.5, 7, 7.5 and 8 m away, three turns | 0.2529, 42 m into the room, 7 m away |
| w07 | 24 places at 7 m, and the worst ones again at 6.5 and 7 m in two turns | 0.2503, 117.1 m into the room, 6.5 m away |
| w24 | The same | 0.2530, 162.8 m into the room, 7 m away |
| The other 20 without a kit, not w12 | 24 places at 7 m, one turn | 0.2682, w17 |

The last metres of a room are left out for the worlds without a kit, see below. Those worlds have the shapes of w02 in these tests. At 7 m in one place of each, the lowest others in Test are 0.288 for the ball on glass (w07), 0.190 for a gem beside glass (Star, w19) and 0.169 for a power-up beside glass (Rain, w24).

`open_world_test.dart` repeats 20 of the worst places of w02 and one place of each other world. For a scan of all six rooms add `--dart-define=EDGE_SCAN=true`, and `--dart-define=EDGE_WORLD=7` for another world. It takes about an hour.

**Known to be under 0.25:**

- **Panes nearer than 6 m in w02.** 6 m is the near end of all these scans: nearer, more and more of the edge is off the screen, and the band of thick glass gets wide enough to show its darker tint. Of 155 places each in rooms 1 to 5, none is under 0.25 at 5.5 m (lowest 0.2574) or 5 m (0.2519), one at 4.5 m (0.2324) and ten at 4 m (0.2392). A review found one more at 5 m, in Calm (0.2424).
- **With the frame hidden** the edge in w02 has 0.234 to 0.257 at 14 of the worst places. It had 0.212 to 0.239 before T029h. So a part of what stands out is the frame. Of linked panes only the first has one, and the edges of the others were not measured in all rooms.
- **Worlds without a kit** have few measured places. Before T029h, Calm of seven of them was under 0.25. At the same 12 places at 7 m the lowest now is 0.2517 in w07 and 0.2663 in the others (w04, w14, w15, w17, w19, w24). The kit task of each world must measure all its rooms again, also at 6 m, where the edge is weaker.
- **The last metres before a walled world**, where the pane is already in that world: down to 0.184 (w06) in 11 of the worlds without a kit. The walls behind the pane are probably the reason, so measure it again when the next world has its kit.

In an open world the ball mirrors a pale haze, 75% of the way to white. With the haze itself, half of the ball was as dark as what is behind it, and it had only 0.222 at 7 m in w02. If `renderScale` is ever lowered, measure again at that size.

### Where things stand

- **By number:** place, turn and model follow from the number of a piece, counted from depth 0, through `SeededRandom`. `Route` knows which room is at which depth, one room ahead and one back. So nothing moves at a border.
- **Free space:** landmarks and props stay 4 m from the axis (`KitPiece.freeMetres`). Only frames are nearer. The rim of a rotating pane reaches 3.45 m and the blades of an iris 3.49 m.
- **Frames** hang around the axis, never around the pane, and do not turn with it. The open side points to the strip that a rotating pane leaves free. Doors and rods have one too. Of linked panes only the first has one.
- **Limits:** up to 18 frames in 3 draw calls, 64 points in 2, 8 halos, and pieces up to 48 m away. `Allowance` counts triangles up to 30,000. Props come last, so they give way first.
- **Halos:** the share of the picture, the overlap and the distance follow `docs/style-old.md`. Around a frame of the usual size, the limit of 20% of the picture hides the halo nearer than about 18 m.
- **Borders:** walls end where an open world begins. Fog and the shares of light change over the first 3 s of a room. Between two walled worlds the fog changes at once, as before. From one open world to the next, both far grounds go into the haze at the border.

### Endless worlds

Each room of Endless is a world of its own, by "Endless worlds" in `docs/style-old.md`.

- **`EndlessWorld.of(seed, room)`** in `endless_world.dart` works out all of it: the kits, the colours of its open place, and those of its walled well. It is `endless_world` and `endless_open` of `tools/assets/lib/looks.py` in Dart. Python is the truth. Its numbers come from `style.json` through `endless_data.dart`, which a test compares and can write again. The random generator is that of the project.
- **Both give the same worlds.** `tools/assets/lib/endless_values.txt` holds 138 worlds that `looks.py --write-values` wrote, and tests in Python and Dart compare them. 40,000 more were compared once with `--dart-define=ENDLESS_VALUES=<file>`.
- **Id:** the renderer knows a designed world by its number, 1 to 24, and an endless one by a negative id made from seed and room. `KitLibrary`, `OpenColours.of` and `WorldLook.open` take both.
- **Open or walled:** it is open if every kit is made that it takes things from: the ground, the guest landmark and the three props. Otherwise it is a walled well in its own colours. So with fewer than three kits all of Endless is walled, and from then on some rooms are open. Nothing has to be switched on.
- **Models:** `KitPlan.mixed` puts one kit together from the others: ground, frame, landmarks 1 and 2 and one prop from the first, landmark 3 from the guest in half of the worlds, and two more props from two kits. Only these files are read. What comes from another kit is a dark shape without glow, halos or light from the ground. The own colours of a kit (`kitColours`) are not used, because they belong to its designed world.
- **Light:** the rooms go through the light of the six kinds of room in turn, with all three landmarks in each, because a room is a whole world. The ground comes as near in one room as it does in the six of a designed world.
- **Kits in memory:** the kit of the next room loads from the start of a room, and that of the last one goes at once. The first one loads from room 5 of the last world on.
- **Worked out ahead:** from 1 s into a room on, the next two worlds, one in a frame. One took at most 3.4 ms on the PC in debug mode, with 9 tries, and was not measured on a phone. A run that starts in Endless works out its first world behind the cover.
- **Screens** use the colours of the open place, as they do for designed worlds that are still walled, with the button, letters and landmark of its first kit. Rings of openings do too.
- **Measured** in `endless_test.dart`, with the shapes of w02 for all kits: the fullest rooms have at most 191 draw calls and 54,626 triangles, the lowest edge of glass is 0.280, the ball 0.291, a gem 0.204 and a power-up 0.185 (29 worlds). In walled wells a gem has at least 0.188 and a power-up 0.172. `ENDLESS_WORLDS=24` measures all 29, otherwise 8 at 7 m. When a third kit is made, measure again: other shapes give other values.

### Loading a kit

`KitLibrary` holds the kits near the camera: the next one from room 5 on, the last one until room 2. The kit of the world in which the last run began stays in memory from then on, so there are at most three.

A run that starts in an open world waits for its kit, also when it is a new run in the same view: `WellScene.prepare` comes before `restart`, and the haze of the world covers the screen. If the kit is in memory, nothing waits. The first run of the app waits up to 10 s, any later one 0.7 s, so that Play again works within 1 s.

1. The files are read, and `LandReader` turns them into packed numbers in an isolate. flame_3d's own loader drops vertex colours and works beside the frames.
2. One model goes to the GPU in each frame, so none is sent when it is first drawn.
3. Freeing takes the parts out of the scene and lets go of the models. flame_3d has no call that frees GPU memory at once.

If a kit fails, or is not there when its world comes into view, the world is walled until the next run, which tries again. So no world is ever empty or changes in the middle of a run.

When the view of a run goes, all kits are freed except that of the world where runs begin. The app takes the view away at the end of a run, so otherwise Play again would read that kit anew.

## The turned world

Built in T061 from "The turned world" in `docs/open-worlds.md`. Since T063 world 1 is the snow village, from its own kit. It is still behind a switch, and the default game does not use it.

```
flutter run --enable-flutter-gpu --dart-define=TURNED=true
```

With the switch, the worlds in `TurnedStyle.made` are turned land. So far that is only world 1. All others look as they do without it. To turn another world, add its files and its style there. `SEED` and `WORLD` work with it, and `SLOPE`, from 0 to 10 degrees, takes the place of the world's own slope. The switch also works in a release build, for a phone. In tests, give `WellView` or `WellScene` a `KitLibrary`: `BorrowedKits.ofGame()` is the game with the switch, and `BorrowedKits.allTurned()` gives all worlds the land of world 1.

The code is in `lib/render/turned_world/`:

| File | Holds |
| --- | --- |
| `turned_style.dart` | The slope, sky, sun and haze of each turned world. Copied from `daylight` in `style.json`, and a test compares them |
| `turned_kit.dart` | `TurnedPlan` reads `wNN_place.json`, which has the light and the paints. `TurnedKit` holds the models |
| `turned_place.dart` | Where everything stands |

`KitLibrary` loads, frees and gives up a turned kit just as a kit of an open world, see "Loading a kit" above. `Surroundings` draws it, and `DayLooks` in `world_look.dart` has the glass, balls and rims by day.

### What is turned

- **Only the land.** `ScenePart.slope` leans a part, so that y of its file is up in the land and -z is ahead. `SceneSpace.leanOf` and `fromLand` are the one place that knows how. Camera, glass, gems, balls and `slopeAt` do not know of it. A test plays 240 runs twice with the same taps and compares every aim, event, ball and tilt of the camera.
- **What falls apart** falls by `PictureGravity`: at a slope `s`, `cos s` of gravity goes to the bottom of the picture and `sin s` along the flight. That holds for glass, pieces of gems, rods and doors. Balls fall too, but only in the picture: see "Balls" below.

### Where things stand

- **Sky:** one face, 960 m ahead, with the finish `sky`. It is drawn last of all solid things, so it costs a pixel only where it is seen. From the haze at the horizon it goes through three colours: just over it, at 15 degrees and high up.
- **Backdrops:** rows of mountains around the eye. They move with the camera and turn slowly to the sides by up to 6 degrees, so that they do not stand still. Haze lies over their foot by their height above the horizon, not by distance. It also hides where the ground ends.
- **Ground:** pieces of 80 m, 5 at a time, which reach at least 320 m. They lie along the flight, 12 m below it, at any slope. So they always join, and only what stands on them is upright. None is the same as the one before it, and half of them have half a turn.
- **Pieces:** by number, as in "Where things stand" above. Each kind is one group with one draw call. A new one appears further away than the end of the haze, and an old one goes when it is behind the camera. The renderer reads the height of the ground from its model.
- **Free middle:** nothing but a holder is nearer to the axis than 4 m. Tall pieces go further out by themselves.
- **Holders:** one for each pane, door and set of rods. Of linked panes only the first has one, and the others get none when it is gone. One pane after the other has the next of three kinds: a gate, a mast on the left and a mast on the right. Each run begins with the first, so the same run has the same ones. A ninth one of a kind is not drawn, and the app reports it once a run. Doors and rods always have the gate and do not count. They come into view over 14 m, just before the pane.
- **Haze:** all of it at 240 m, and 60% more in the middle of the picture, behind far panes. Glass, gems and balls keep their own fog from 34 to 64 m, in the same colour.
- **Finish `scenery`:** the four slots and the baked shadow of `land`, lit by a sun and by a light in the shade. Green of `COLOR_0` is not used.

### Balls

By the rules a ball flies straight to where the player tapped. Over turned land it is drawn beside that path, so that it falls to the ground. `BallArcs` in `lib/render/well/` works out the offset. It reads the game state and changes nothing, so aim, hits and rooms are those of the rules.

`BallForecast` looks ahead along the real path when a way is chosen. It knows panes with their holes and their turning, gems, power-ups, doors, rods, wind and the wall of the shaft. It has its own copy of these rules, so `ball_forecast_test.dart` compares it with what the rules then do. What it finds decides how the ball is drawn:

| The ball | In the picture |
| --- | --- |
| will hit something | rises and comes down in an arc. In the whole step of the hit it is exactly on its real path |
| will first bounce off the wall of the shaft, which nobody can see over land | flies in one arc to what it hits after that, if such an arc bends down. If not, it is seen to bounce in mid-air |
| hits nothing in view | falls until it touches the ground, and is gone. If it flies through a hole first, it falls after that |

- **Numbers:** `ballGravity` 18 m/s² and `mostRise` 0.2 in `TurnedStyle`. A far target would need a high throw, so the arc is flatter there: a ball is thrown at most 0.2 m higher for each metre ahead. These are values of the picture, not of the balance.
- **Nodes:** a way is chosen where the ball is on its real path, and comes back to it just before the next hit. So most of what other balls break changes nothing: a hole for the real ball is one for the drawn ball too.
- **Nothing in the way:** each way is tested against all glass that stands, gems, doors and rods. If an arc would touch something, it gets lower, down to none. On its real path a ball is always clear. Balls of one throw all rise by the same.
- **Changes on the way:** a ball looks again in the middle of its way only if glass stops turning or opening there, rods begin to swing or break, a door opens, or another ball hits what it flies to. At most two balls do so in one step. The others wait their turn, unless the thing is nearer than 10 m or the way ends within 12 steps.
- **No jumps:** a ball comes back to its path by no more than 0.25 m a step, half of what it flies. Only if something new is too near for that does it turn harder, because the hit comes first. A ball that has fallen far goes on falling then. `ball_arcs_runs_test.dart` has the limits. In world 1 none may ever be passed. In the other worlds, which are not turned yet, a few may.
- **Put back at once:** if no way back is clear, a ball that is at most 0.5 m beside its path is put on it in one step. This is rare in world 1 too: the largest such bend was 0.40 m in 528 runs.
- **Open, rods:** rods begin to swing when something hits them. A ball that was to fly past them can then have to hit them a few steps later, while it is drawn far beside its path. So it can visibly jump several metres (6.4 m was seen), fly through glass on its way back, or hit rods from the ground. **This must be solved before a world with rods is turned.** World 6 is the first. Two such runs are in `ball_arcs_runs_test.dart` as skipped tests marked NOT MET.
- **Frames:** the offset is worked out once a step and mixed between steps like the ball itself. Memory is used only when a way is chosen, not in every frame.
- **Borders:** a new arc needs land around the camera. One that began over land ends as it began.
- Worlds that are not turned draw balls on their real path, as before. Without `TURNED=true` there is no `BallArcs`.

### The border to another world

Turned land has another "up" than all other worlds, so the two are never in one picture. Over the last 3 seconds of a world a veil of haze closes over its land, and over the first 3 seconds of the next it opens again, while the haze takes the new colour. `Surroundings` works it out and `SceneRenderer.setVeil` draws it. It lies over sky, land, walls and halos only: glass, gems, balls and obstacles stay as clear as they are. Holders of panes are land, so at the border panes hang free in the haze for a moment.

- **Nothing waits.** The next kit loads in room 5. In a run on a PC it was ready 60 seconds before the border.
- **Looks:** a thing keeps the look with which it came into view. So the first 64 m of world 2, and what comes into view in its first 3 seconds, have the glass and rims of day.
- **Loose pieces** keep the direction in which they began to fall.

### Things of play by day

`daylight.play` in `style.json`, drawn with three finishes that only turned worlds use. All others kept their looks.

| Finish | What it does |
| --- | --- |
| `rimmedGlass` | Whole panes, and what is left of a broken one. Two lines go around the pane: a dark one of 0.07 m outside and a white one of 0.06 m inside it, both up to 55% wider between 14 and 40 m. One of them stands out from any land. The sides of holes and cracks are white. From 34 m on the pane goes into the haze, and over the last 10 m before 64 m it comes in from nothing, so that far rims do not line up into a tube |
| `steel` | The ball: bright above, a sharp line, dark below and around the edge |
| `pearl` | The free ball: a dark ring around half of the disc |

Loose shards keep the finish `glass`. Every gem and power-up has a dark rim of 0.04 m, which costs one more draw call each. An iris pane keeps its old glass, because its edge is not round.

### Cost and budget

Counted in the fullest Calm room over the snow village, with all pools full and four explosions. This is a count and says nothing about frames per second:

| Part | Draw calls | Triangles | Limit |
| --- | --- | --- | --- |
| Sky | 1 | 2 | 1 and 2 |
| Backdrops | 2 | 989 | 2 and 1,000 |
| Ground, 5 pieces | 5 | 5,900 | 5 and 6,000 |
| Pieces, 8 kinds with all their copies | 8 | 9,860 | 8 and 10,000 |
| Holders, 3 kinds, some of them fading in | 5 | 2,227 | 6 and 3,000 |
| **All land at once** | **21** | **18,978** | **22 and 20,000** |
| **All of the picture**, with glass flying | **184** | **48,986** | **200 and 60,000** |
| **All of the picture**, with gems breaking too | **192** | **47,952** | **200 and 60,000** |

So the play zone needs up to 171 calls and 30,000 triangles by itself. That is about 30 calls more than T061 counted, because every gem and power-up now has a rim, which is a draw call of its own.

**Not enough is left for weather and effects.** T061 planned 4 calls and 2,000 triangles for weather, and 12 calls and 3,000 triangles for the effects of T070 to T081. With 192 calls only 8 are left in the fullest room, which no real level reaches. Before T070, save calls: for example draw the rims of all gems of a kind together, as holders are.

The halos, points and large landmarks of the old open worlds give way for it: they cannot be added to this land. A group draws its copies up to the last one in use, also hidden ones before it. Pieces take their places in turn, so count all of their copies.

**Holders:** at most 125 triangles each, in three kinds. A kind is drawn twice while one of its copies fades in, so what counts is copies drawn, not holders in view. In 72 runs through all 24 worlds and 12 runs of ten rooms of Endless there were at most 15 holders in view, 6 of one kind and 19 copies drawn (2,375 triangles at 125 each). A test allows 24, which is the 3,000 of the table.

If a phone is too slow, effects go first, then weather, then pieces far up the slopes. Holders and ground stay. Pixels may matter more than calls, because land and sky now fill the picture. Only a phone can show that.

### Known problems

- **Glass behind glass is an open breach of the style.** "In a finished picture" in `docs/style.md` asks 0.25 of the rim of every pane up to 34 m away. World 1 does not keep that for panes behind other whole panes. The rule stands, and the owner decides what changes. Measured in a run with the seed 7:

  | Whole panes before it | Played run: too faint, least | Nobody throws: too faint, least |
  | --- | --- | --- |
  | None | 0 of 37, 0.392 | 0 of 64, 0.392 |
  | 1 | 0 of 9, 0.291 | 32 of 74, 0.191 (8.1 m away, the pane before it 2.6 m) |
  | 2 | 2 of 2, 0.246 | 33 of 42, 0.135 |
  | 3 | none seen | 12 of 12, 0.124 |

  One pane before it is enough if that one is near. Levels have whole panes only 5 m apart, and the bodies and white stripes of the near ones lie over the rims behind them. Blender shows the same for such panes (0.164 to 0.202 behind one that is 3 m away), so the engine draws the approved look. `day_contrast_test.dart` holds the limit for the next pane, and in the played run also for panes behind one. It prints the rest. `--dart-define=DAY_SCAN=true` measures more places and the run in which nobody throws.
- **Gems, balls and power-ups behind glass.** In all rooms of world 1 they pass the limits of `daylight` with nothing before them. Behind whole panes they have less, and no rule says how much they need there. The test prints it. The least in six places, one in each room:

  | | 7 m away, pane at 5 m | 15 m, panes at 5 and 10 m | 30 m, panes at 5, 10 and 15 m | Limit in the open |
  | --- | --- | --- | --- | --- |
  | Ball | 0.242 | 0.163 | 0.214 | 0.3 |
  | Free ball | 0.260 | 0.195 | 0.235 | 0.3 |
  | Burst | 0.218 | 0.214 | 0.231 | 0.25 |
  | Rain | 0.385 | 0.320 | 0.238 | 0.25 |
  | Feather | 0.376 | 0.300 | 0.214 | 0.25 |
  | Gem, faintest body | 0.147 | 0.120 | 0.132 | 0.1 |
  | Gem, faintest rim where the body is under 0.15 | 0.345 | 0.304 | 0.301 | 0.35 |
- **Six panes in a row** no longer look like a tube, because land and sky are around them. But their round rims still lie inside each other, and that comes from the rules.
- **Haze at 520 m**, as in the table of `docs/style.md`, does not work with this land. Its pieces repeat too soon, so new copies would appear in front of the haze. `TurnedKit` refuses such a kit, and the world is walled. 240 m is in use.
- At a slope of 10 degrees a wide empty band of haze lies between the ground and the mountains.

## flame_3d

Known from its [package page](https://pub.dev/packages/flame_3d): it is experimental, needs Flutter 3.47 or newer, uses Flutter GPU and Impeller, was tested on Android, and advises against production use. During development, run with `flutter run --enable-flutter-gpu`.

**Proved in T004 with flame_3d 0.3.2:**

- **GLB files load.** Export them uncompressed, under 65,535 vertices per mesh, with one object per shard. Draco files fail. GLB colours and alpha mode are not used: colours come from the style data.
- **See-through glass works** with our own shader and `SceneBatch`. The built-in lit material ignores alpha. Solids draw first, near to far, then see-through parts far to near. Glass, metal, gems, sparks and halos are drawn only from their near side. Other see-through things, such as the halves of a sliding door, are drawn back faces before front faces.
- **Glass edges come from the shape.** A face whose own normal, before the object turns, is not straight up or down is an edge. Where a pixel is on the band comes from its height in the file: 0 at the outer side, 0.025 m at the flat glass. So a glass model needs corners at height 0. Edge strength is 1 for glass and 0 for gems and balls. `preview.py` copies the glass part of the shader, so change both together, and run `tools/assets/test_preview.py` after any shader change. `preview_well.py` copies the wall and gem parts, and the same test checks them. No preview draws the game's metal, frosted glass, the white gem rim or the fog on gems.
- **Release builds** need `io.flutter.embedding.android.EnableFlutterGPU` set to `true` in the Android manifest, and Android 10 (API 29) or newer. Devices with a Vivante GPU cannot run it.
- **Draw calls:** flame_3d has no instancing. A solid part and glass cost one call, other see-through parts two. `SceneBatch` can join up to 32 parts that share a look.
- **Smooth edges (T018d).** flame_3d has no setting for them and makes textures with 1 sample. `SmoothBackend` in `lib/render/flame3d/` replaces its backend and draws into textures with 4 samples, which the GPU joins at the end of the pass. `--dart-define=SMOOTH_EDGES=false` turns it off. If `GpuContext.doesSupportOffscreenMSAA` is false or the textures cannot be made, the picture is drawn as before, with jagged edges. Flutter GPU says false for OpenGL ES drivers that only have `EXT_multisampled_render_to_texture`, so a cheap phone may get no smooth edges. This is not measured on a phone yet.
- **Vertex colours are dropped** by flame_3d's GLB loader. `ShadedModel` reads the red channel of `COLOR_0` itself, as the baked shadow: 1 in the open, 0 in full shade. A file without vertex colours counts as open. Bytes, shorts and floats work. `LandReader` reads all three channels for open worlds.

**Finishes (T018a).** One shader draws every surface. `SceneLook.finish` picks a branch by a number that is the same for a whole draw call, so there are no extra draw calls, passes or textures:

| Finish | What it does |
| --- | --- |
| `matte` | Own colour times the light, then linear fog. The default |
| `wall` | From the dark colour (`shadeColor`) to the main colour by `0.85 × wrap² × baked shadow`, at 0.8 of its brightness in the open and 0.2 in full baked shadow, so the well is dark stone like the one painted on the screens, where wrap is half of 1 plus the cosine to the light, so it falls smoothly all the way round. On top comes a soft shine in `edgeColor` on edges between the light and the camera, and a weak second light from the other side. Near walls get stronger colours. All of it fades to the fog colour by `(1 - distance / fog end)²`. It ignores the start of the fog |
| `glass` | Matte, plus white and opacity by `slant × (0.25 + 0.6 × slant)`, where slant is 1 minus the cosine of the viewing angle, plus a wide and a thin soft stripe like a window's reflection. The stripes add up to 0.2 of light and no opacity, so a near pane lets about 75% through everywhere. Beyond 5 m it gets clearer towards the middle of the shaft. An edge is a tinted band with a bright line on its inner side and a fainter one on its outer side, and becomes all bright between 4 and 12 m. The default when edge strength is over 0 |
| `metal` | Mirrors a made-up sky that is brightest at the horizon, a dark line, `mirrorColor` below it and one lamp, with a light rim |
| `gem` | Two lamps give each facet its own brightness, three more make facets flash as it turns, and a line cuts each facet in two. The line of sight bends at each facet, so the small glow at its middle shows in another place in each. All facets get brighter with depth, by 0.005 of the way to the full colour for each metre and at most 0.2, so that a far gem stands out while its facets still differ. Fog takes the square of its usual share, so a gem half way into the fog keeps 75% of its colour. Not for batched parts |
| `land`, `halo` | Only in open worlds, see "Kits of open worlds" |
| `scenery`, `sky`, `rimmedGlass`, `steel`, `pearl` | Only in the turned world, see there |

**Walls and props (T019b).** `loadModel` leaves out the flat ends of wall sections (`openEnds`), because the light on them showed as thin rings where two sections meet. `Shaft` in `lib/render/well/shaft.dart` draws 10 wall sections and the props of the nearest 6, so a prop is there for at least 30 m. Three of four sections have one prop. Each part is one draw call. Sections are counted from depth 0 through all rooms, and the wall, its turn, the prop and its place follow from that number alone through `SeededRandom`. A slot is set again only when its section changes. All other worlds, also 13 to 24, use the shapes of world 1 in their own colours until they have an open kit. Each room of Endless has the colours that its seed gives, see "Endless worlds" above. The wall texture is not used.

**Glints (T018c).** `Glints` in `lib/render/well/glints.dart` shows sparks at every `PaneBroken`: 12 for a ball and 24 for a crash, from a pool of 24. When the pool is full, the oldest make room. Where a glint is follows from the event and its age alone, so it is the same at any frame rate. All glints are one batch and cost one draw call and 192 triangles while any is live. Their shape, 8 triangles each, is made in code by `SceneRenderer.sparks`, because it is too simple for a file. They are hidden within 1.5 m of the camera and left out with reduced motion.

They use the finish `spark`: white in the middle, `edgeColor` towards the tips, and mostly added light, so they hide little.

**Gems and power-ups (T024d).** `WellModels` has a whole and a broken model for each kind of gem and one model for each power-up.

- **Broken gems:** `FlyingShards` holds the 8 pieces of a gem in the same pool of 60 as glass, so gems add no draw calls to the fullest frame. They start exactly where they were in the whole gem, at its turn and height. `SceneModel.originOf` has `up` for this, because the origins of the pieces are not level.
- **Too many at once:** if more shards and pieces come loose in one step than fit, each pane and gem shows the same share of its own. Across steps the oldest go first, as before.
- **Their look:** the finish `gem` without a rim. Only the near side of a fading piece is drawn, so each costs one draw call. All pieces share the glow of the whole gem (`ModelShape.heart`), so at the hit their colours differ from the gem by 0.002 in OKLab at most.
- **The rim of a broken gem:** `LeavingRims` keeps the white rim where the gem was and fades it within 5 steps, so that it does not vanish at the hit. It has 8 places and costs one draw call for each gem that had a rim. `SceneLook.rimOnly` draws a rim without its shape, and only such a rim can fade.
- **Near the camera** a piece hides more than clear glass. So it is gone at 0.4 m and fully there at 1.2 m.
- **Reduced motion** keeps the pieces, like shards, because they show what broke.
- **Contrast in the walled wells:** with their own shapes, jade and star have up to 0.05 less than with the amber shape, and `_gemLimits` in `well_scene_test.dart` was lowered for these two. The needed 0.14 was measured for all gems in worlds 1 to 12 at 1080 px, 7 m away, alone and with flat glass 1.5 m above or below, in 24 turns and 12 places. Only jade in w07 was under it, with 0.128 under glass. It now has a white rim there and 0.171. The lowest others are jade in w01 and w12 with 0.149. The rule is `gemRim.also` in `style.json`: a gem also gets the rim if it is under 0.15 from the walls as the game shows them. A test measures jade in w07 under glass.

The fullest Calm room of w02, with every pool full and four explosions, takes at most 192 draw calls and 54,568 triangles with glass flying, and 189 and 49,130 with pieces of gems and their rims instead. With four explosions at three panes and then eight jade gems broken one step apart, which no real room does, it takes exactly 200 calls. The limits are 200 and 60,000, so nothing more can be added to such a frame.

**Burst and Rain (T035c).** The test room is `powerUpRoom` in `test/render/well/obstacle_room.dart`, and the game never plays it.

- **Flash:** `Flashes` in `lib/render/well/flashes.dart` shows each `BallExploded` as a flat star with 12 points, white in the middle and in the colour of Burst at the tips. In 0.3 s it grows to the radius that the explosion clears (`burstRadius`) and fades. It has a pool of 8, one draw call and 192 triangles for all. The newest explosion also has a soft light, a halo that fades within 0.2 s, for one more call.
- **Near the camera** a flash is not drawn within 1.5 m, and has its full strength from 6 m on, so that it never fills the screen with light.
- **Several flashes at once:** together they are never brighter than 1.5 new ones: `Flashes` shares that out by the strength each has left. More than three a second are normal in play, so what counts is the size: under 25% of any circle of 10 degrees may get brighter by 0.1 of relative luminance or more. On a phone 6.6 cm wide at 30 cm, the most of the measured cases in w01, w07 and w12, the brightest walled worlds, was 46% before and is 14% now: up to eight explosions within 6 steps, 4 to 8 m away. A test measures it in w07, and in all three with `ALL_WORLDS=true`.
- **Free throws:** a ball from a `BallThrown` with cost 0 is a dull pearl, #F2ECFF (`ItemLooks.freeBall`), until it is gone, also after Rain has ended. A paid ball is metal that mirrors the main colour of its world, so no metal is unlike it in every world: violet metal was only 0.061 from it in w06, and white metal 0.052 in w07. `SceneLook.nearSideOnly` keeps it at one draw call while it fades in.
- **Glints:** of all that one explosion breaks, only the first thing, which the ball hit, throws glints. Otherwise the last panes would take them away. A power-up that is hit throws 12 glints from the same pool.
- **Reduced motion** leaves out the flashes and all glints. The falling shards and the look of free balls stay.
- **Size:** `ScenePart.size` makes a part larger around its own origin. Only the stars use it.
- **Contrast in the walled wells:** Rain has a white rim there, for one more draw call. Without it, it had only 0.122 behind glass in w07 and 0.137 on glass in w14, and three more worlds had under 0.15. Now all power-ups have at least 0.17 in all 24 worlds, at 1080 px, 7 m away, alone and with flat glass 1.5 m above or below: the lowest is Burst behind glass, with 0.172 in w07 and 0.174 in w14. A free ball has at least 0.19 at five places in all of them, and is at least 0.13 from a paid ball there. In open worlds Rain has no rim: it has at least 0.20 in w02 and in the colours of w12.

**Obstacles (T035a).** `Obstacles` in `lib/render/well/obstacles.dart` draws doors, buttons, rods and the lines on panes from the state alone. `WellScene` draws the panes themselves. The test room is `test/render/well/obstacle_room.dart`, and the game never plays it.

- **Panes:** the origin of a file goes to `glassOriginDepth`, which is 0.045 m higher for thick glass. Whole panes, remains and flying shards all use it, and all use the `x`, `z` and turn of the pane.
- **Lines:** a rotating pane has a ring at its opening, in the colour of `gap_ring` in `looks.py`. In an open world a gap pane has one too, from the same code. In the well the walls behind it show the opening. Whole thick glass has a second white line 0.4 m inside its rim, so it shows one line for each hit that it takes. Both are gone after the first hit. They are flat rings of 96 triangles from `SceneRenderer.ring`, one draw call each. `ObstacleModels` makes them while loading, so they are warmed up like the sparks.
- **Doors:** the halves are solid until they are 1.2 m out. Then they fade, and are gone at 3 m, so that they do not cut through what stands around the shaft. While they fade they cost two draw calls each. A ball can still bounce off a half that has nearly faded, until it is 3 m out, because only the picture fades. The button disappears with the hit, and glints show it.
- **Rods:** all are the first rod of the file, turned.
- **Broken metal:** `FlyingMetal` has its own pool of 8 pieces beside the 60 shards. Rods drop from their hinges. The halves of a door that the camera bursts through swing open ahead of it. They fade within 1.5 s and touch nothing.
- **Pools:** 24 lines, 4 doors and 8 sets of rods. If more are in view, an error says so.

The fullest test room has 16 rotating panes, 3 doors, 4 sets of rods and 9 gems in 60 m, more than any real room. It takes at most 119 draw calls and 51,692 triangles in the walled well.

**Obstacles (T035b).** The same, for worlds 7 to 12. New code is in `iris_panes.dart`, `link_lines.dart` and `wind_dust.dart` beside `obstacles.dart`.

- **Frosted glass:** `SceneLook.isFrosted` reaches the shader as `detail.x`. Such glass does not get clearer from 14 m on, and it is about 98% opaque. At the 85% in `style.json`, an opening ring below it could still be made out. In the pixel test, what is below changes no colour by more than 5 of 255. All other glass keeps its exact look.
- **Iris:** `IrisPanes` finds the blades by name, puts each where `Balance.irisBlades` has it for the opening between two steps, and draws all 8 with one draw call. Remains and flying shards keep the shift that their blade had at the break. `shardPlace` in `glass_place.dart` works this out for both.
- **Heart pane:** its file goes 0.06 m above the middle of the glass. It shows one line for each hit that it still takes, as thick glass does: the bright rim, and 3 rings, 0.45 m apart. Each hit takes the innermost ring away. From the first hit on, its shards are drawn in place.
- **Linked panes:** 4 upright strips near the rim join the first pane of a group to its last, in the colour that opening rings have in that world. A line on the axis would be a dot when seen from above. Most groups are only 1 to 2 m deep, so from afar these strips are a few pixels long. So each pane also has 4 broad marks at its rim in the same colour, in one draw call of 48 triangles from `SceneRenderer.arcs`. All of it goes in the step in which the group breaks. If a group has more shards than the pool of 60, each pane throws the same share of its shards. Only the first panes of a group throw glints.
- **Circling gems:** drawn between their last two places, like balls.
- **Wind:** pale streaks lie in each zone, one for each 0.5 m of depth. They point and drift the way the wind blows, at 4 m/s. The place of a streak depends only on its depth and the time, so nothing is stored. They fade within 3 m of the camera. They stay with reduced motion, because they say where the wind blows.
- **Pools:** 48 whole panes (a group of 4 counts as 4), 12 iris panes at the start and more if needed, 12 groups of linked panes with marks for 48 panes, and 128 streaks. The builder puts at most 12 obstacles in 64 m in worlds 3 to 6. If more are in view, an error says so.

The fullest test room of these worlds has 5 groups of 4 linked panes, 5 irises, a thick pane, a Heart pane, 9 circling gems and wind everywhere. It takes at most 142 draw calls and 43,460 triangles.

The numbers are in `shaders/smashwell/surface_color.glsl`, and a test checks that the finishes have the same order there and in `SceneFinish`.

**Still not known:** how many meshes a cheap phone draws at 60 fps. Only gate 1 can answer this.

Fallbacks:

| Problem | Fallback |
| --- | --- |
| GLB does not load (not needed, see T004) | Export our own mesh file (points, normals, UVs, triangles) and build meshes from it |
| No see-through materials (not needed, see T004) | Solid pale glass with bright edges and wide gaps between shards |
| Too slow | Join shards with `SceneBatch`, fewer shards and lower render size, then ask the owner about Unity or Godot |

All flame_3d code stays in `lib/render/`, behind an interface called `SceneRenderer`.

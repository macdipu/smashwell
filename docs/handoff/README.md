# Handoff

## Start here, 2026-12-31

This goes before everything below, which is older.

- **The look changes.** The owner wants real open worlds, each with its own weather and view, seen while flying **forward**. Read `docs/open-worlds.md` first.
- **Next tasks:** T060 (art-director) and T061 (renderer) in stage R of `TASKS.md`. They touch different folders and can run at the same time. Nothing of stage R is built yet.
- **Stop at gate R1** for the owner, and after each of the 12 effects.
- **Do not go on with T034 or the w01 part of T024a.** T062 and T083 replace them. The kit and pictures of Moss Valley here show the old look.
- **T029j (Endless music)** is on the branch `worktree-agent-af8bf66f6b64e9966`. See its line in `TASKS.md`: if it is not ticked, finish its checks and review, then merge it.
- **Still waiting for the owner:** the ball budget (T022, T036, T037), listening to the music and sounds, and all measurements on a phone. Gates 2 and 3 have not passed.

## Older: 2026-12-24 evening

## Update, 2026-12-26, on the Windows PC

This goes before everything below, which is kept for its details only.

- **The work of the three lost branches is made again and on `main`:** T022 (rooms of worlds 1 and 2), T024a for w02, T026a and T029c. T022c and T026b are done too: the app plays real rooms, from world 1 into Moss Valley and on. World 3 and later are walled wells until they have kits.
- **Still open:** T022, T036 and T037 because of the ball budget. For all other tasks see `TASKS.md`.
- **The owner decides next:** the look of world 2 (24 worlds wait for it), the ball budget together with throws that hit what is tapped, and a test on the phone: frame rate in world 2 and in room 5, load times, sounds, music.
- **Nothing of this has run on a phone.** Gates 2 and 3 are not passed.

## Update, 2026-12-25, on the Windows PC

This replaces the update of 2026-12-24.

- **Later on 2026-12-25, also done:** T035a and b (all obstacles are drawn, in test rooms only), T038 (rooms of all worlds and Endless in the rules), T039b and c (13 music loops). T036 and T037 (rooms of worlds 3 to 12) are on `main` but open, because they miss the ball budget. The newest test counts are in the commits and in `TASKS.md`.
- **The owner decides next:** the trial of throws that hit what is tapped, together with fewer balls from gems. See the top of `docs/decisions.md`. With the present values, a fair player who starts at world 7 hardly ever runs out of balls.
- **To play real rooms, the app must** list `assets/levels/safe/` in `pubspec.yaml`, load all segments but `w01_room.json`, make one `RoomBuilder`, give `RunRooms.planOf` to `WellGameSim`, and call `RunRooms.prepare()` in each frame. Without T022 this works only with `firstWorld: 3`.
- **Done, reviewed and on `main`:** T024b, T025, T025b (music plays), T027b (Paused, Game over, power-up button), T028b and T028c (events to a local file), T029b, T029e, T030, T031 and T032 (rules of all obstacles and power-ups), T033a to c (all glass, door, button, rods, Burst and Rain as models), T039a (all sound effects), T039d (menu sounds). 1,225 core, 685 app, 75 GPU and 48 Kotlin tests passed.
- **What a player sees:** still the one test room of world 1. The new obstacles, gems and power-ups have rules and models, but nothing draws them.
- **Not passed:** gates 2 and 3. The owner asked for more parallel work, so tasks of stage 4 started early. Nothing of this has run on a phone, and nobody has listened to the music and sounds in the game.
- **The three branches below are still not on GitHub.** They are on the owner's Mac and in the bundle on the drive. On 2026-12-26 the owner chose to have that work made again. If the branches still turn up, compare them before merging anything.
- **They hold back:** T022, T024a, T029c, T024d, T026a and b, T035a to c (same drawing code as T029c), T036 and T037 (rooms).
- **When they arrive:** the Endless safe room of T022 was made for 288 m at 9.6 m/s and must fit 360 m at 12 m/s. Its segments from world 5 on need `turn` for rods and the new places of rotating panes and buttons. `WorldLook.of` crashes from world 13 on (T029c). `main` has changed much since they were cut, so expect conflicts.
- **Waiting for the owner, besides the list at the end:** the branches or a yes to making them again; `music_w01.ogg` and `music_w02.ogg` by ear, before T039b; whether a record counts if the player leaves that run from Paused; a phone for `docs/testing.md`, "Music check on a phone".
- **Open points** found on the way are in `docs/decisions.md`, in the rows that start with "Open".

The owner goes on with another machine. Delete this folder when the steps below are done.

## Where the game stands

- **Look:** all 24 worlds become open places in the dark, lit by things that glow: direction B, "Light in the dark", chosen by the owner. No tube or shaft. See `docs/style.md`, `docs/ui.md`, and the pictures in `docs/handoff/pictures/`.
- **On `main`, checked:** streaks and Feather (T023), gap panes with rules and models (T021b, T024c), the specs of the 24 worlds (T029f). 840 core and 489 app tests passed on `75e7512`, 75 GPU tests on the T021b branch. Later commits on `main` change only docs, `style.json` and asset scripts.
- **What a player sees:** still the old well of world 1. The button and display for Feather come with T027b.
- **Gate 2 is not passed.** The owner chose to go on without it. Nothing new has run on a phone.

## Branches to finish

| Branch | Task | State |
| --- | --- | --- |
| `t022-segments` | T022, rooms for worlds 1 and 2 | Finished and tested, not reviewed. One part of the acceptance is not met, see below |
| `t024a-open-kit-w02` | T024a, models of Moss Valley (w02) | 9 models and the Home picture built at `fc4dbc9`, all pass `check.py`. Not reviewed by `asset-checker`, not in the game |
| `t029c-open-kits` | T029c, the game draws open worlds | At `1c82e5b`. The real scene draws Moss Valley from a draft of the kit. Not switched on, not reviewed. The default game is unchanged |

All other branches are merged or no longer used.

## Steps

1. **T022.** Run `qa-reviewer` on `git diff main...t022-segments`, then merge. The simulated player ends each room with 8.9 (world 1) and 8.2 (world 2) balls more, where the budget says about 4. Cause: one throw often breaks several things, and the budget counts one throw for each. The level designer proposes to keep the numbers, correct the budget table in `docs/levels.md`, and decide after players have tried it. **The owner has to choose.** Until then T022 is not ticked, and 2 tests are skipped and marked NOT MET.
2. **T024a.** The finished files are in `docs/handoff/kit02/`, so Blender is not needed to go on. In Blender's preview the playing view (`pictures/moss_valley_play.jpg`) looks dull, but the engine shows it bright and clear (`pictures/game_moss_valley_45.jpg`), so judge it in the engine only. Weak points: caps look angular up close, the vine's leaves are small, and the triangles are close to the limit. The kit script does not write `w02_kit.json` yet (format in `docs/architecture.md` on `t029c-open-kits`). The one here was written by hand from `HALOS` and `GOES_ON` in `w02.py`. Then `asset-checker`, copy to `assets/`, set the statuses, merge. "Adding a world" in `docs/assets.md` on the branch explains the next kits, one module per world in `tools/assets/lib/kits/`.
3. **T029c.** Done: loading kits, one scene for both kinds of world, batches, halo limits, the ring at openings, unchanged rules. Left:
   1. Measure with the final kit: `flutter test --no-pub --enable-impeller --enable-flutter-gpu --dart-define=GPU_TESTS=true --dart-define=KIT=<repo>/docs/handoff/kit02 --dart-define=PICTURES=<folder> test/render/gpu/open_world_test.dart`. The numbers so far are from a slightly older draft.
   2. When `asset-checker` passes the kit, copy it to `assets/models/` and set `KitLibrary.made` to `{2}` in `lib/render/open_world/kit_library.dart`.
   3. Start the real app with `--dart-define=WORLD=2`. This was never run.
   4. Draw and test a border between two worlds, and a full Calm room with the most panes, gems, balls and shards. Never done.
   5. The kit's models are not warmed up, so each uploads when first drawn. Measure or fix.
   6. Repeat all GPU tests: 77 passed and 1 failed because of a wrong count in the test, which was corrected, and only that file was repeated. Then `tools/check.sh` and `qa-reviewer`.

   Measured: at most 45 draw calls and 29,364 triangles for the surroundings (limits 70 and 30,000), 68 calls for everything in the scripted run. Whether 200 holds in the fullest room is open. If something must give way, cut props first. All gems, ball and glass are over their contrast limits, and the 28 pictures of the old well are byte-identical.

   Record in `docs/decisions.md` when merging: the landmark that joins itself stands in every room. A kit is freed as soon as its world is behind the camera. Frames are up to 18 in 3 batches. Fireflies are split evenly between the two lights. A nearly dark halo counts less towards the 40%. `PlayingView` repeats its world until the room builder is used.

   flame_3d 0.3.2: its loader took up to 57 ms for one kit file on a Mac, so kits are read in an isolate. See-through parts write depth, so halos cost one draw call each. A see-through look on `land` draws nothing.
4. Send the owner pictures and, if they want it, a test build of Moss Valley in the real game. The first pictures from the real scene are `pictures/game_moss_valley_45.jpg` and `_380.jpg`. The other 23 worlds wait for their yes.
5. Then: T029b (screens in the look of a world), T027b (counters, Feather button), the app plays the real rooms (T022 lists what it needs), w01's open kit, and a test build for the phone.

Notes from T022 for later tasks:

- The app must add `assets/levels/safe/` to `pubspec.yaml`, load all segments except `w01_room.json`, then the safe rooms, and give `RoomBuilder` rooms to the run through `toPlan()`, with the gap glass files. It needs an end or a fallback after world 2.
- Meet, Practise and Mix feel nearly alike. A field for the rooms a segment may appear in would fix that, and needs Dart code. More segments with gems only would make Calm calmer.
- 7 segments for world 5 on exist already, because the safe room of Endless needs them.

## Waiting for the owner

- The ball budget (step 1).
- Whether they like the Home picture of Moss Valley (`pictures/moss_valley_home.jpg`) and the names Moss Valley (was Moss Shaft) and Tide Lights (was Tide Pipe).
- Phone measurements (T016b, T017b): frame rate, memory, load time, sound delay. Gate 2 with 10 players. Whether the name Smashwell stays.
- Whether balls should go on bouncing off the invisible wall at 3 m in open places. Judge it in play.

## Working on another machine

- **Get everything:** `git fetch`, then `git worktree add ../smashwell-kit t024a-open-kit-w02` and so on, or check the branches out one by one.
- **Flutter 3.50.1** is needed. With 3.50.0 the shader check fails. Put its `bin` first in `PATH`. **Blender 4.5** builds the assets.
- **Checks:** `bash tools/check.sh`. Its steps are independent after `pub get`, so they can run side by side. The GPU tests took 2 minutes on a free Mac and over 10 on a busy one, where two of them timed out.
- **Only on the external drive**, not in Git: `build/gate2/` (test build with the old look), `build/worlds/` (all design pictures) and `build/handoff/` (engine pictures, concept scripts, level scripts, and one file with all branches, `smashwell-all-branches.bundle`).
- **The drive dropped out several times on 2026-12-24** while it was on a USB hub. Plug it straight in, and commit often.

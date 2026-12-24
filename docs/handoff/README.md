# Handoff, 2026-12-24 evening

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
| `t029c-open-kits` | T029c, the game draws open worlds | Unfinished. The large change is at `cd19c71`, "(unfinished)". Later commits on the branch, if any, say more |

All other branches are merged or no longer used.

## Steps

1. **T022.** Run `qa-reviewer` on `git diff main...t022-segments`, then merge. The simulated player ends each room with 8.9 (world 1) and 8.2 (world 2) balls more, where the budget says about 4. Cause: one throw often breaks several things, and the budget counts one throw for each. The level designer proposes to keep the numbers, correct the budget table in `docs/levels.md`, and decide after players have tried it. **The owner has to choose.** Until then T022 is not ticked, and 2 tests are skipped and marked NOT MET.
2. **T024a.** The finished files are in `docs/handoff/kit02/`, so Blender is not needed to go on. The playing view (`pictures/moss_valley_play.jpg`) is duller than the light the owner liked (`pictures/engine_target_light.jpg`): halos are hardly seen and the amber mushrooms are muddy. It is a Blender preview, so judge again in the engine (step 3) before changing models. Other weak points: small caps look angular up close, and the vine's leaves are small. Then `asset-checker`, copy to `assets/`, set the statuses, merge. "Adding a world" in `docs/assets.md` on the branch explains the next kits, one module per world in `tools/assets/lib/kits/`.
3. **T029c.** Read the last commits of the branch, run the analyzer and `test/render`, and go on with the 6 points: loading kits from GLB with the `COLOR_0` layout, one scene for both kinds of world, batches for rings and points with limits for halos, loading ahead, a dart-define to start in world 2, and no change to the simulation. The default game must look as before.

   Facts for this work:
   - The view: landmarks have +x away from the shaft and stand at least 7.4 m from the axis, in two rows on opposite sides, one piece every 24 m. `mark_01` stacks every 24 m with the same turn. Props stand at least 3.3 m plus their reach from the axis, in 26 slots turned by the golden angle. Frames go at the pane's own height. `HALOS` in `lib/kits/w02.py` lists where halos go.
   - flame_3d writes depth for see-through parts too, so halos cannot safely share a draw call.
   - Flat glass must be about 65% clearer in the dark.
   - All together must stay at 200 draw calls. The surroundings may take 70, but everything else took 145 in the worst frame, so measure the sum.
4. Put Moss Valley into the real game, look at it at three depths next to `pictures/engine_target_light.jpg`, and send the owner pictures. The other 23 worlds wait for their yes.
5. Then: T029b (screens in the look of a world), T027b (counters, Feather button), the app plays the real rooms (T022 lists what it needs), w01's open kit, and a test build for the phone.

Notes from T022 for later tasks:

- The app must add `assets/levels/safe/` to `pubspec.yaml`, load all segments except `w01_room.json`, then the safe rooms, and give `RoomBuilder` rooms to the run through `toPlan()`, with the gap glass files. It needs an end or a fallback after world 2.
- Meet, Practise and Mix feel nearly alike. A field for the rooms a segment may appear in would fix that, and needs Dart code. More segments with gems only would make Calm calmer.
- 7 segments for world 5 on exist already, because the safe room of Endless needs them.

## Waiting for the owner

- The ball budget (step 1).
- Whether they like the Home picture of Moss Valley (`pictures/moss_valley_home_first.jpg`) and the names Moss Valley (was Moss Shaft) and Tide Lights (was Tide Pipe).
- Phone measurements (T016b, T017b): frame rate, memory, load time, sound delay. Gate 2 with 10 players. Whether the name Smashwell stays.
- Whether balls should go on bouncing off the invisible wall at 3 m in open places. Judge it in play.

## Working on another machine

- **Get everything:** `git fetch`, then `git worktree add ../smashwell-kit t024a-open-kit-w02` and so on, or check the branches out one by one.
- **Flutter 3.50.1** is needed. With 3.50.0 the shader check fails. Put its `bin` first in `PATH`. **Blender 4.5** builds the assets.
- **Checks:** `bash tools/check.sh`. Its steps are independent after `pub get`, so they can run side by side. The GPU tests took 2 minutes on a free Mac and over 10 on a busy one, where two of them timed out.
- **Only on the external drive**, not in Git: `build/gate2/` (test build with the old look), `build/worlds/` (all design pictures) and `build/handoff/` (engine pictures, concept scripts, level scripts, and one file with all branches, `smashwell-all-branches.bundle`).
- **The drive dropped out several times on 2026-12-24** while it was on a USB hub. Plug it straight in, and commit often.

# Tasks

Take the first unchecked task whose dependencies are checked. Tick it when its acceptance line is met and add a short result after it. Do not start a new stage before the last gate is recorded in `docs/decisions.md`.

Format: **ID title** · agent · needs · specs, then the acceptance line.

## Stage 1: engine test

- [x] **T001 Project setup** · app-ui · needs none · architecture
  - Accept: the Flutter app runs in portrait, versions are pinned, folders match `AGENTS.md`, `tools/check.sh` runs format, analyze and all tests.
  - Result: `check.sh` passes (3 core, 3 app tests); debug APK runs in portrait on an Android 16 emulator. Not run on a real phone.
- [x] **T002 Style file and manifest** · art-director · needs T001 · style, assets
  - Accept: `style.json` holds every value in `docs/style.md`, `manifest.json` lists all assets with a seed, and both load without errors.
  - Result: 214 assets with unique seeds; both files load in Blender 4.5.10 and the 11 loader tests pass. Colours not yet checked in a render.
- [ ] **T003 First Blender assets** · glass-maker, modeller · needs T002 · assets, style
  - Accept: a flat pane, one broken pane with its JSON, an amber gem and a ball pass the size and shape limits, and preview images exist.
- [ ] **T004 flame_3d proof** · renderer · needs T003 · architecture
  - Accept: `docs/decisions.md` answers all four unknowns in `docs/architecture.md`, each with evidence.
- [ ] **T005 Engine test scene** · renderer · needs T004 · architecture, testing
  - Accept: one shaft, 10 panes and 60 flying shards repeat for 5 minutes, with the performance display and text export, in a release-mode APK.
- [ ] **GATE 1** · owner · needs T005 · testing

## Stage 2: fun test

- [ ] **T010 Core package and random generator** · game-core · needs GATE 1 · architecture, gameplay
  - Accept: `core` has no Flutter import, the generator matches stored outputs, `balance.json` loads with checks.
- [ ] **T011 Throwing and ball movement** · game-core · needs T010 · gameplay, architecture
  - Accept: swept tests catch a 30 m/s ball on a thin pane, and the throw limit holds.
- [ ] **T012 Glass breaking rules** · game-core · needs T011 · gameplay
  - Accept: tests cover release radius, unsupported shards and the camera's gap.
- [ ] **T013 Gems, ball count, crash and run end** · game-core · needs T012 · gameplay
  - Accept: every event row and every edge case row except power-ups, Feather and continue has a test.
- [ ] **T014 Render the simulation** · renderer · needs T013 · architecture
  - Accept: one 30-second room is playable, and motion is smooth between fixed steps.
- [ ] **T015 First sounds** · sound-maker · needs T002 · audio, assets
  - Accept: throw, 6 breaks, 8 gem chimes and 2 crashes pass the audio checks.
- [ ] **T016 Sound, vibration and shake** · app-ui · needs T014, T015 · audio, ui
  - Accept: feedback plays within 50 ms of the event, measured in a log.
- [ ] **T017 Test build** · app-ui · needs T016 · testing, ui
  - Accept: one room, a simple game over with Play again, and a counter of replays saved on the device.
- [ ] **GATE 2** · owner · needs T017 · testing

## Stage 3: first two worlds

- [ ] **T020 Level loader and checker** · game-core · needs GATE 2 · levels
  - Accept: a bad file fails with its name and field, and R1 to R7 each have a passing and a failing test.
- [ ] **T021 Room builder** · game-core · needs T020 · levels
  - Accept: same seed gives the same room, and depth is exact.
- [ ] **T022 Segments for worlds 1 and 2** · level-designer · needs T021 · levels
  - Accept: 10,000 rooms per world pass, and the simulated player is within 2 balls of the budget.
- [ ] **T023 Streaks and Feather** · game-core · needs T021 · gameplay
  - Accept: streak levels, resets and Feather timing have tests.
- [ ] **T024 Assets for worlds 1 and 2** · modeller, glass-maker · needs GATE 2 · assets, style
  - Accept: all approved by asset-checker or replaced by a listed fallback.
- [ ] **T025 Music for worlds 1 and 2** · sound-maker · needs GATE 2 · audio
  - Accept: 60-second loops with no click, passing the audio checks.
- [ ] **T026 World loading and change** · renderer · needs T022, T024 · architecture
  - Accept: world 1 to 2 shows no loading screen.
- [ ] **T027 Screens and saving** · app-ui · needs T023 · ui
  - Accept: Home, Playing, Paused, Game over and Settings work, and best depth survives a restart.
- [ ] **T028 Local analytics** · app-ui · needs T027 · release
  - Accept: every event except `continue_offer` is written to a local file.
- [ ] **GATE 3** · owner · needs T025, T026, T027, T028 · testing

## Stage 4: full content

- [ ] **T030 Obstacles for worlds 3 to 6** · game-core · needs GATE 3 · levels, gameplay
  - Accept: rotating pane, door, thick pane and rods have rule tests.
- [ ] **T031 Burst and Rain** · game-core · needs GATE 3 · gameplay
  - Accept: all power-up edge cases have tests.
- [ ] **T032 Obstacles for worlds 7 to 12** · game-core · needs T030 · levels, gameplay
  - Accept: frosted, iris, circling gems, wind, linked and Heart have rule tests.
- [ ] **T033 Glass and mechanical assets** · glass-maker, modeller · needs GATE 3 · assets
  - Accept: all 8 pane types with 4 breaks each, plus door, button, rods and power-ups, are approved.
- [ ] **T034 Wall and prop kits, worlds 3 to 12** · modeller · needs GATE 3 · assets, style
  - Accept: 40 walls, 30 props and 10 textures approved, and a side-by-side image shows 12 distinct worlds.
- [ ] **T035 Draw new obstacles** · renderer · needs T032, T033 · architecture, levels
  - Accept: every obstacle type appears and works in a test room.
- [ ] **T036 Segments, worlds 3 to 6** · level-designer · needs T030, T031 · levels
  - Accept: same as T022.
- [ ] **T037 Segments, worlds 7 to 12** · level-designer · needs T032, T036 · levels
  - Accept: same as T022.
- [ ] **T038 Endless well** · game-core · needs T037 · levels
  - Accept: speed rises by 0.2 to 12 m/s, and 1,000 endless rooms pass the checker.
- [ ] **T039 Remaining sound and music** · sound-maker · needs GATE 3 · audio
  - Accept: 30 effects and 13 loops pass the checks.
- [ ] **T040 Beat timing** · renderer · needs T035, T039 · audio
  - Accept: moving panes stay within 50 ms of the beat for 5 minutes.
- [ ] **T041 World select and icons** · app-ui, modeller · needs T034 · ui, assets
  - Accept: 12 worlds unlock correctly, and those runs do not change best depth.
- [ ] **T042 Full asset rebuild** · packager · needs T033, T034, T039, T041 · assets
  - Accept: `build_all.sh` works from a clean checkout, the total is 45 MB or less, and the report lists fallbacks.
- [ ] **T043 Full test pass** · qa-reviewer · needs T038, T040, T042 · testing, product
  - Accept: a table shows every requirement ID with its evidence.
- [ ] **GATE 4** · owner · needs T043 · testing

## Stage 5: closed test

- [ ] **T050 Continue with an ad** · app-ui · needs GATE 4 · release, ui, gameplay
  - Accept: works with test ads, and the game is unchanged when `adsEnabled` is false.
- [ ] **T051 Analytics and crash reporting** · app-ui · needs GATE 4 and answer Q5 · release
  - Accept: offline events arrive later, and a test crash is received.
- [ ] **T052 Store files** · modeller, packager · needs GATE 4 · release, style
  - Accept: icon, feature graphic, 6 captured screenshots and listing text are ready.
- [ ] **T053 Release build** · app-ui · needs T050, T051, T052 · release
  - Accept: the unsigned release bundle builds, is under 60 MB to download, and every agent item in the checklist is ticked.
- [ ] **GATE 5** · owner · needs T053 · testing

## Stage 6: release

- [ ] **GATE 6** · owner · needs GATE 5 · release

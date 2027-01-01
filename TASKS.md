# Tasks

Take the first unchecked task whose dependencies are checked. Tick it when its acceptance line is met and add a short result after it. Do not start a new stage before the last gate is recorded in `docs/decisions.md`.

Format: **ID title** · agent · needs · specs, then the acceptance line.

`[ ]` is open, `[~]` is running, `[x]` is done and `[-]` is replaced by another task. A letter marks part of a task: "needs T024" means every T024 part.

## Working in parallel

- Start every open task whose needs are met, at most 3 at once on this computer. Run one Gradle build at a time.
- Each parallel agent works in its own git worktree and changes only the files it owns.
- Tasks in `packages/smashwell_core` run one at a time, because they change the same simulation.
- Agents never edit `TASKS.md`, `docs/decisions.md`, `manifest.json` status or `pubspec.yaml` in a worktree, except T004a, which may try config edits. They report the change, and the main session applies it.
- The main session brings in one worktree at a time, runs `tools/check.sh`, gets the review, then ticks and commits.
- Gates still hold: no task from the next stage starts early.

| Stage | Runs together first | Then |
| --- | --- | --- |
| 1 | T003a, T003b, T004a | T003c, T003d, T004b, T005 |
| 2 | T010, T015 | T011 to T013 in order, beside T014a, T016a and T017a. Then T014b, T016b beside T018a and T018b, T018c beside T019a, T019b, T017b |
| 3 | T020, T024a to c, T025, T026a, T027a, T028a | T021. Then T022 beside T023. Then T026b, T027b, T028b |
| R | T061, T062 | T063, T065, GATE R1, T068, T069, T064b, T064c, T066 in order. Then T070 to T081 one at a time, each after the owner's yes. Then T082 to T087 |
| 4 | T030, T033a to c, T034a to c, T039a to c, T041a | T031, T032, T034d, T035a. Then T035b, T036, T037, T038, T040, T041b, T042, T043 |
| 5 | T050, T051, T052a | T052b, T053 |

## Stage 1: engine test

- [x] **T001 Project setup** · app-ui · needs none · architecture
  - Accept: the Flutter app runs in portrait, versions are pinned, folders match `AGENTS.md`, `tools/check.sh` runs format, analyze and all tests.
  - Result: `check.sh` passes (3 core, 3 app tests); debug APK runs in portrait on an Android 16 emulator. Not run on a real phone.
- [x] **T002 Style file and manifest** · art-director · needs T001 · style, assets
  - Accept: `style.json` holds every value in `docs/style.md`, `manifest.json` lists all assets with a seed, and both load without errors.
  - Result: 214 assets with unique seeds; both files load in Blender 4.5.10 and the 11 loader tests pass. Colours not yet checked in a render.
- [x] **T003a Gem, ball and shared asset tools** · modeller · needs T002 · assets, style
  - Accept: an amber gem and a ball pass `check.py` and have preview images. Owns `tools/assets/` except the shard files.
  - Result: gem 28 triangles, ball 300; both pass `check.py` and have 5 previews each. 59 check tests pass. Not yet loaded in flame_3d; `asset-checker` reviews the look in T003d.
- [x] **T003b Glass shard cutting** · glass-maker · needs T002 · assets, style, gameplay
  - Accept: all 4 flat patterns pass the shard limits in `test_shards.py`. Owns `lib/shards.py` and its test.
  - Result: 18 to 22 shards per pattern, 98.86% fill, and a centre hit clears the camera path in all 4. 36 tests pass. No GLB made yet.
- [x] **T003c Flat pane assets** · glass-maker · needs T003a, T003b · assets, style
  - Accept: a flat pane and one broken pane with its JSON pass `check.py` and have preview images.
  - Result: whole pane 140 triangles, broken pane 22 shards; both pass `check.py`, as do the other 3 flat patterns. 70 check tests pass. Not yet loaded in flame_3d.
  - Added 2026-12-23: flat break patterns 2 to 4, approved by `asset-checker`, so the first playable room (T014b) can use all four.
- [x] **T003d First asset review** · asset-checker · needs T003c · assets, style
  - Accept: all four assets are passed, or replaced by a listed fallback.
  - Result: all four models passed, no fallbacks. White glass edges do not show from above with the current shader (T004b), and glass is too faint on the w07 wall (T024a).
- [x] **T004a flame_3d proof without assets** · renderer · needs T001 · architecture
  - Accept: all four unknowns have an answer from the source or a run, with evidence. Owns `lib/render/` and Android config.
  - Result: GLB loads, glass works with our own shader, and Flutter GPU runs in a release APK on an Android 11 emulator. 12 GPU tests pass on the PC. Later fixes not yet run on Android; no phone used.
- [x] **T004b flame_3d proof with real assets** · renderer · needs T003d, T004a · architecture
  - Accept: the pane, gem and ball draw correctly, and `docs/decisions.md` answers all four unknowns with evidence.
  - Result: all four assets draw correctly on the PC (20 GPU tests) and in a release APK on an Android 11 emulator. Three unknowns are answered. Mesh count at 60 fps needs the gate 1 phone. The camera code moved after the last APK, so T005 confirms it on Android.
- [x] **T005 Engine test scene** · renderer · needs T004 · architecture, testing
  - Accept: one shaft, 10 panes and 60 flying shards repeat for 5 minutes, with the performance display and text export, in a release-mode APK.
  - Result: the 5-minute run finished in a release APK on an Android 17 emulator: average 60.0 fps, lowest 58, always 60 live shards. The moved camera code works there. Reviewed twice; `check.sh` passes with Flutter 3.50.1. Not run on a real phone.
- [x] **GATE 1** · owner · needs T005 · testing
  - Result: passed on a Xiaomi 2201117TG, unplugged: average 59.8 fps, lowest 56 over 5 minutes. The owner accepted the look.

## Stage 2: fun test

- [x] **T010 Core package and random generator** · game-core · needs GATE 1 · architecture, gameplay
  - Accept: `core` has no Flutter import, the generator matches stored outputs, `balance.json` loads with checks. `GameSim`, `GameState` and every event type exist, with a scripted fake that plays a fixed 30-second run for T014a, T016a and T017a.
  - Result: all 13 event types occur in the scripted run, and the PCG32 generator matches its published outputs. 190 core tests pass. Reviewed. The game rules themselves come in T011 to T013.
- [x] **T011 Throwing and ball movement** · game-core · needs T010 · gameplay, architecture
  - Accept: swept tests catch a 30 m/s ball on a thin pane, and the throw limit holds.
  - Result: no ball passed through a pane in the tests or in the reviewer's own comparison of about 203,000 ball steps, and at most 8 throws fit in any 60 steps. 243 core tests pass. Reviewed. T012 adds three tests the review asked for.
- [x] **T012 Glass breaking rules** · game-core · needs T011 · gameplay
  - Accept: tests cover release radius, unsupported shards and the camera's gap.
  - Result: release circle, unsupported shards and the camera's gap are tested on real shard shapes. The reviewer's own geometry agreed on about 225,000 breaks. Reviewed. T013 adds a few tests the review asked for.
- [x] **T013 Gems, ball count, crash and run end** · game-core · needs T012 · gameplay
  - Accept: every event row and every edge case row except power-ups, Feather and continue has a test.
  - Result: every row in scope is tested on the real rules, and whole runs repeat exactly. In the reviewer's 2,798 simulated runs the ball count always added up and each run ended once. Its one must-fix, a test for the size of the crash circle, is closed.
- [x] **T014a Draw from the scripted fake** · renderer · needs T010 · architecture
  - Accept: the shaft, panes, balls, gems and shards follow a scripted run, with smooth motion between fixed steps.
  - Result: the scripted run draws in 3D with smooth motion at 60, 90, 120 and 144 Hz in tests, with all four flat patterns. On an Android 17 emulator it averaged about 57 fps and fell to 9 in the first second, cause unknown. Reviewed twice. Patterns 2 to 4 and the pausing are tested on the PC only, and nothing has run on a real phone.
- [x] **T014b Draw the real simulation** · renderer · needs T013, T014a · architecture
  - Accept: one 30-second room is playable, and motion is smooth between fixed steps.
  - Result: the room plays from start to game over and Play again on an emulator, and repeats faster with fewer gems. In the reviewer's 14-room test the camera never jumped, across all speed changes. Reviewed. On the Xiaomi, while charging, four runs averaged 58.4 to 59.1 fps, lowest 53, with no slow first second.
- [x] **T015 First sounds** · sound-maker · needs T002 · audio, assets
  - Accept: throw, 6 breaks, 8 gem chimes and 2 crashes pass the audio checks.
  - Result: 18 sounds pass the audio checks and `asset-checker`, and rebuild byte for byte. Nobody has listened to them yet: the owner does that before gate 2.
- [x] **T016a Sound and vibration service** · app-ui · needs T010, T015 · audio, ui
  - Accept: every event in the scripted fake triggers the right sound and vibration, with a test. Owns `lib/app/audio/`.
  - Result: the whole scripted run is checked step by step, and 220 app and 12 Kotlin tests pass. On an emulator, a call, other apps' audio, quick pauses and overlapping loads all behaved. Reviewed twice. Not run on a real phone, and nobody has listened yet.
- [~] **T016b Feedback in the game** · app-ui · needs T014b, T016a · audio, ui
  - Accept: sound, vibration and shake play within 50 ms of the event, measured in a log.
  - Code is merged and reviewed. Only the measurement on the phone is open. Later tasks may start.
  - Measure on the lowest-spec phone as in `docs/audio.md`, "Measuring the delay". Also check the frame rate while pitch copies load in the first seconds.
- [x] **T017a Game over and replay counter** · app-ui · needs T010 · testing, ui
  - Accept: a simple game over with Play again works on the scripted fake, and the replay count survives a restart. Owns `lib/app/screens/` and `lib/app/save/`.
  - Result: Play again works on the scripted run, and the count survived a force-stop on an Android 17 emulator. Tapping straight through the end of a run counts nothing. Reviewed twice. The last small fix was tested on the PC only, and nothing has run on a real phone.
- [x] **T018a Light, metal and glow** · renderer · needs T014b · style, architecture
  - Accept: balls, glass, gems and distance meet the quality bar in `docs/style.md`, shown in before and after pictures, with no more draw calls than before. Owns `shaders/`, `lib/render/flame3d/` and `tools/assets/preview.py`.
  - Result: chrome balls, glowing gems, glass that catches light and walls that fade with depth, at the same 71 draw calls and 21,108 triangles at most. Reviewed. The glints are in T018c. Not run on a phone: measure the frame rate in the normal app at T017b, because the engine test draws only part of the new look.
- [x] **T018b Look of the screens** · app-ui · needs T017a · ui, style
  - Accept: the start screen, counters and game over follow "Look of the screens" in `docs/ui.md`, fit at 130% font size, and keep every tap guard and replay count rule.
  - Result: start, counters, game over and the replay counts share one cut-glass style. Every tap guard and count rule is unchanged, and nothing overflows full screen from 320x480 up, at 100%, 130% and 200% font size. Reviewed. In split screen under about 330 dp high, the depth can go behind Play again. Not run on a phone.
- [x] **T018c Glints and clearer stacked glass** · renderer · needs T016b, T018a · style, architecture
  - Accept: breaking glass throws small glints at the hit point, for at most 2 more draw calls, from a pool. Gems behind three panes in w01 are easier to see than before, shown in pictures, and a single pane is still clear to see in all 12 worlds. Owns `lib/render/well/`, `lib/render/flame3d/` and `shaders/`.
  - Result: 24 pooled glints for 1 more draw call. Glass is now drawn on its near side only, so an amber gem behind three panes in w01 has 2.4 times the contrast, and the scripted run needs at most 45 draw calls instead of 71. A pane keeps an OKLab contrast of at least 0.084 up to 30 m in all 12 worlds, w07 being the weakest. Reviewed. Not run on a phone.
- [x] **T018d Richer light, glass and smooth edges** · renderer · needs T019b · style, architecture
  - Accept: pictures before and after show every point of the second list under "Quality bar" in `docs/style.md` that belongs to light and edges. Glass and gems stand out at least as well as before in all 12 worlds, and the draw limits hold. Smoothing can be turned off, and a device without it still plays. Owns `lib/render/` and `shaders/`.
  - Result: smooth edges with a switch, dark joints, tinted glass edges and cut gems. In all 12 worlds glass and gems have more contrast than before at every distance measured, w07 being the weakest for glass (0.108 at 45 m). At most 46 draw calls and 34,044 triangles. Without smoothing the game still draws. Reviewed. Not run on a phone: smoothing may cost about 80 MB there.
- [x] **T018e Richer models and the icon** · modeller · needs T019a · assets, style
  - Accept: `asset-checker` approves a faceted amber gem, a rounder ball, world 1 walls and props with baked shadow in the vertex colour, and the app icon.
  - Result: all 10 files approved by `asset-checker` and used in the game: gem 62 triangles, ball 432, walls up to 2,762 and props up to 768. The icon is installed as an adaptive icon and shows in the launcher of an Android 17 emulator.
- [x] **T018f Drawn name and richer screens** · app-ui · needs T027a · ui, style
  - Accept: the name is drawn lettering, and Home, the counters, Settings and game over look richer in pictures at 360x780. Every tap guard and count rule stays. Owns `lib/app/screens/`.
  - Result: the name, titles and numbers are our own cut-glass letters, and Home, the counters, Settings and game over look richer at 360x780. Every tap guard and count rule is unchanged, and nothing overflows up to 200% font size. The counters are painted once, 9 draw calls instead of 180. Reviewed. Not run on a phone.
- [x] **T018g Rounder panes** · glass-maker · needs T018d · assets, style
  - Accept: `asset-checker` approves whole and broken panes whose rim shows no corners at 10 m, with the break patterns and shard data unchanged for the rules.
  - Result: all 5 flat panes approved by `asset-checker`, with 72 sides instead of 24, so the rim is within half a pixel of a circle at 10 m. The shard data is byte for byte as before. A whole pane has 214 triangles and a shard at most 74. The fullest frame is 53,942 triangles of 60,000. Not run on a phone.
- [x] **T019a World 1 walls, props and texture** · modeller · needs T018a · assets, style
  - Accept: the 4 walls, 3 props and 1 texture of w01 are approved by `asset-checker` or replaced by a listed fallback. Moved here from T024a by the owner.
  - Result: all 8 assets approved by `asset-checker`, the 4 walls at the second try. Walls have 1,144 to 1,426 triangles and props 540 to 684, and all rebuild byte for byte. The game does not use the texture. Drawn in the game since T019b.
- [x] **T019b Draw the world 1 set** · renderer · needs T018c, T019a · architecture, style
  - Accept: the room shows the w01 walls and props instead of the stand-ins, stays inside the limits in `docs/architecture.md`, and glass and gems stand out at least as well as before, shown in pictures.
  - Result: the approved walls and props are drawn, with a softer wall light that also shapes the dark side. At most 49 draw calls and 21,422 triangles. On average panes stand out as well as before or better in all 12 worlds, though single spots are 3 to 11% weaker. Worlds 2 to 12 use the same shapes in their own colours. Reviewed. Not run on a phone.
- [~] **T017b Test build** · app-ui · needs T016b, T017a, T018, T019 · testing, ui
  - Accept: a build with one room, game over, Play again and the saved replay counter.
  - Release build of `e5fccfb` made (45.2 MB). On an Android 16 emulator, one run, game over and Play again worked, and the replay count went from 0 to 1 and survived a force-stop. That run averaged 59.8 fps, with at most 67 draw calls and 23,484 triangles.
  - That build has the old look. The new one is of `f86aebb` (48.8 MB, Flutter 3.50.1), in `build/gate2/` on the owner's Mac. Use this one.
  - On Android 17 emulators, runs, game over and Play again worked, and the best depth survived a force-stop. The best runs averaged 59.4 and 59.7 fps, lowest 55, with at most 56 draw calls and 36,908 triangles. Others fell to 40 to 56 fps while other programs loaded the computer. Three runs in a row needed no more processor time or memory each time. The replay count was not checked on this build.
  - Open: T016b, and on the phone the frame rate, memory with smooth edges, load time and how clear the glass of w07 is. An emulator result is not a phone result.
- [ ] **GATE 2** · owner · needs T017 · testing

## Stage 3: first two worlds

- [x] **T020 Level loader and checker** · game-core · needs GATE 2 · levels
  - Accept: a bad file fails with its name and field, and R1 to R7 each have a passing and a failing test.
  - Result: segment files load with exact errors for the file and field, and `checkRoom` applies R1 to R7. The fairness numbers and ball budgets are in `balance.json`. The gate 2 room passes all seven. Reviewed. There are no segment files yet, so only made-up rooms were checked.
  - `assets/levels/w01_room.json` is the gate 2 room, not a segment file. See `docs/levels.md`.
- [x] **T021 Room builder** · game-core · needs T020 · levels
  - Accept: same seed gives the same room, and depth is exact. A world has 6 rooms: Meet, Practise, Calm, Mix, Push, Test.
  - Result: rooms are built from segments for any number of worlds up to 63. In 250,000 rooms every one had its exact depth and kept R1 to R7, and 8 needed a safe room. The reviewer found no fault in 63,599 more with a checker of their own. Reviewed. There are no real segments or safe rooms yet, and the app does not use the builder.
- [x] **T021b Rules for gap panes** · game-core · needs T021, T024c · gameplay, levels
  - Accept: a gap pane lets balls through its opening, breaks like a flat pane elsewhere, and `toPlan` accepts it, with tests. The opening never reaches the camera's path, so the player still breaks the middle. The loader accepts only the one opening of `docs/levels.md`, with 0.55 and 0.3 from `balance.json`. World 2 cannot be played without it.
  - Result: a ball passes only if it fits whole, and touching the edge is a hit. Reviewed, with 122,000 random runs against a second model and no mismatch. 840 core, 489 app and 75 GPU tests passed. The models are loaded and drawn, but no room uses the pane until T022.
- [~] **T022 Segments for worlds 1 and 2** · level-designer · needs T021, T021b · levels
  - Accept: 10,000 rooms per world pass, and the simulated player is within 2 balls of the budget.
  - Make a safe room for each room and one for Endless. World 1 needs segments with 2 panes, with gems only, and of 8 to 9 m. See T021.
  - Made again since 2026-12-26, because the branch `t022-segments` never reached GitHub. Its first version had 56 segments and 13 safe rooms, passed 10,000 rooms per world, and left the simulated player about 4 to 5 balls a room above the budget.
  - On `main`: 47 segments and 12 safe rooms. 10,000 rooms per world pass without a safe room, and so did 59,976 more in the review. `RunRooms` plays from world 1 into Endless. Reviewed. Not met: the simulated player ends 3.6 to 8.4 balls a room above the budget, so the owner has to choose. Those tests are skipped and marked NOT MET. 1,284 core tests passed.
- [x] **T022b Last world of a segment** · game-core, then level-designer · needs the segments of T022 · levels
  - Accept: a segment can say in which world it is used last, with tests, and world 24 needs its safe room in clearly under 1% of 20,000 rooms with seeds outside the tests.
  - Result: `maxWorld`, and one new segment with thick glass. World 24 needs its safe room in 0.077% of 60,000 rooms of the review, before 1.05%. Rooms of worlds 1 to 12 are unchanged, in 108,000 rooms. Tightest now is world 23 with 0.36%. Reviewed, 11 of 11 planted faults caught. 1,294 core tests passed.
  - Follow-up: two more pairs of thick panes, `w16_thick_quick_pair` and `w16_thick_wind_thick`. `w16_thick_far_pair` is now in 35 to 47% of the rooms of worlds 16 to 24 (before 48 to 61%) and in 50% of Endless (before 66%). Safe rooms there: at most 0.16% (world 23). Worlds 1 to 15 are unchanged. Reviewed. Nobody has played them.
- [x] **T022c The app plays the real rooms** · app-ui · needs the segments of T022, T029c · levels, architecture
  - Accept: a run goes through built rooms from world 1 on, into world 2 and later ones, with events, music, saving and game over working. Shown on an emulator.
  - List `assets/levels/safe/` in `pubspec.yaml`, load all segments but `w01_room.json`, make one `RoomBuilder`, give `RunRooms.planOf` to `WellGameSim`, and call `RunRooms.prepare()` in each frame. Then set `KitLibrary.made` to `{2}`.
  - Result: a run goes through the built rooms of world 1 into Moss Valley and on. Reviewed twice, and on an emulator a run went from world 1 to 1,716 m in world 3 with the right events, saves and looks, and no crash. The next loop is ready before the border. 1,284 core, 810 app, 102 GPU and 48 Kotlin tests passed. Not run on a phone: measure the frame rate in world 2 and in room 5, where the next loop and kit load. `RoomRuns` and `w01_room.json` are left only for tests in `test/render`.
- [x] **T023 Streaks and Feather** · game-core · needs T021 · gameplay
  - Accept: streak levels, resets and Feather timing have tests.
  - Result: Feather is held, used with the button and slows the fall for its time; streak rules needed no change. Reviewed. 804 core tests and 75 GPU tests passed on the branch. T031 must also remove the refusal of Burst and Rain, and say what happens when Rain is replaced with no balls left. T027b clears the Feather display on `RunEnded` too.
- [~] **T024a Open kits, worlds 1 and 2** · modeller · needs GATE 2 · assets, style
  - Accept: the open kits of w02, then w01, in `docs/assets.md` (ground, landmarks, frame, props, picture of Home) are approved or replaced by a listed fallback, with their rules in `check.py`. The planned walls and props of w02 to w24 leave `manifest.json`.
  - w02 is done since 2026-12-26: a script builds its 9 models, the picture of Home and `w02_kit.json`, the same bytes each time. All 11 parts passed `asset-checker`, two of them (Home, curled fern) at the second try, with no fallback. They are in `assets/`, and Home shows the picture once a run has ended in world 2. 1,280 core, 723 app and 91 GPU tests passed. Not run on a phone.
  - w01 is not started and waits until the owner likes the look of w02.
  - w02 comes first: it is the first complete world shown to the owner. The old stone kit on the branch `t024a-world2-kit` is not used.
- [x] **T024b Remaining gems and Feather** · modeller · needs GATE 2 · assets, style
  - Accept: broken amber, whole and broken jade and star, and Feather approved or replaced by a listed fallback.
  - Result: all six passed `asset-checker` at the first try, with no fallback, and rebuild byte for byte. They are in `assets/models/`. The game draws them since T024d.
- [x] **T024d Draw all gems and the Feather** · renderer · needs T024b, T029c · architecture, style
  - Accept: amber, jade, star and Feather are drawn with their own models, a broken gem flies apart in its 8 pieces, and the draw calls, triangles and flying shards stay inside the limits, shown in pictures and tests.
  - Result: all four have their own models, and a broken gem flies apart in its 8 pieces. The fullest Calm room of w02 has at most 190 of 200 draw calls and 55,958 of 60,000 triangles, and at most 60 pieces fly. Reviewed, 17 of 17 planted faults caught, and the findings are fixed. Not run on a phone.
- [x] **T024c Flat and gap panes** · glass-maker · needs GATE 2 · assets, style
  - Accept: both pane types with 4 breaks each approved or replaced by a listed fallback.
  - Result: the gap pane, whole and with 4 breaks, passed `asset-checker` with no fallback. The flat panes are unchanged since T018. Not seen in the game yet (T021b).
- [x] **T025 Music for worlds 1 and 2** · sound-maker · needs GATE 2 · audio
  - Accept: 60-second loops with no click, passing the audio checks.
  - Result: both loops passed `asset-checker`: exactly 60 s, no click at the join in 3 decoders, -16.0 LUFS, and clearly different. They are in `assets/audio/`. Judged by measurement only, so the owner still has to listen. Not played on a phone, and the game does not play music yet (T025b).
- [x] **T025b Play the music** · app-ui · needs T025 · audio, ui
  - Accept: the loop of the running world plays without a gap or click, measured on a device, follows the pause, call, crash and calm room rules of `docs/audio.md`, and has a switch in Settings that is saved.
  - The music is louder than the effects in the files. Start near -12 dB and judge it by ear on a phone. `SoundDecoder.kt` refuses stereo. A decoded loop takes 11.5 MB.
  - Result: the loop of the world plays during a run, with a saved Music switch in Settings and Paused. Reviewed. On an emulator only: first music 0.2 to 2 s after Play, and no difference and no underrun at the joins of the long runs. 1,069 core, 612 app, 75 GPU and 47 Kotlin tests passed. Open: the check on a phone (`docs/testing.md`), the effect on the frame rate, and the calm rooms, which wait for T022.
- [x] **T026a World loader** · renderer · needs GATE 2 · architecture
  - Accept: one world loads while another is on screen and the old one is freed, tested with stage 1 assets.
  - Result: done together with T029c. Kits are read in an isolate, one model goes to the GPU per frame, and old kits are freed, shown by weak references over 75 runs. Reviewed twice. On this PC a kit is read in about 44 ms and no draw took over 1 ms. Not run on a phone.
- [x] **T026b World change** · renderer · needs T022, T024, T026a · architecture
  - Accept: world 1 to 2 shows no loading screen.
  - Result: done by T029c and T022c. On an emulator the end of the well opens onto Moss Valley without a loading screen or an empty frame, also seen in the review. Not run on a phone.
- [x] **T027a Home, Settings and saving** · app-ui · needs GATE 2 · ui
  - Accept: Home and Settings work, and best depth and settings survive a restart. Owns `lib/app/screens/` and `lib/app/save/`.
  - Result: Home with the best depth, and Settings with sound, vibration, reduced motion, privacy and credits. Counts saved by the gate 2 build stay intact. The review found that a double tap could change a setting. That is fixed for every page. The music switch waits for T025. On an Android 16 emulator, best depth and settings survived a force-stop, and a replay count from the gate 2 build survived the update. Not run on a phone.
- [x] **T027b Playing, Paused and Game over** · app-ui · needs T023, T027a · ui
  - Accept: Home, Playing, Paused, Game over and Settings work together, and best depth survives a restart.
  - Result: Paused, streak dots, the button for a power-up, and Home and Settings on game over. Reviewed, and the findings are fixed. 854 core, 559 app and 75 GPU tests passed. On an Android 16 emulator the main flow worked and the best depth survived a force-stop. Not run on a phone. Nobody can reach the power-up button yet, because the room of world 1 has no Feather.
  - Settings opens only from Home so far, so game over needs a way there. Decide whether the second tap of a double tap on Play may throw a ball. World select needs its own task.
- [x] **T028a Analytics file writer** · app-ui · needs GATE 2 · release
  - Accept: `AnalyticsSink` writes every event type to a local file and keeps at most 1,000. Owns `lib/app/analytics/`.
  - Result: all 7 event types go to `analytics.jsonl` in the background, at most 1,000. Failed writes wait and never reach the game. Reviewed with 2,700 injected faults, and none lost or doubled an event. Not connected to the game (T028b) and not run on Android.
- [x] **T028c Room and run ends in the rules** · game-core · needs T023, T028a · release, gameplay
  - Accept: the simulation reports the end of each room, with its world, number and balls at start and end, and why a run ended, both with tests. No rule and no stored run changes. Split from T028b.
  - Result: `RoomEnded` and `endReason`, with 22 new tests. 3,000 random runs on the old and new rules were identical in every step, and the balls added up in 9,075 rooms. Reviewed. 876 core, 559 app and 75 GPU tests passed.
- [x] **T028b Send the events** · app-ui · needs T027b, T028a, T028c · release
  - Accept: every event except `continue_offer` is written to a local file during a run.
  - The run number is counted by the app. Make one `AnalyticsFile` at app start, and update the privacy text.
  - `run_end` also needs the world and room, or nobody can see which room ends the most runs. Take the world and room of each event from the order of events, not from the state after the step. See `docs/release.md`.
  - Result: all six events are written to `analytics.jsonl` on the phone, and nothing is sent. Reviewed, and the findings are fixed. 1,069 core, 649 app, 75 GPU and 47 Kotlin tests passed. Five events were also written on an emulator; `powerup_used` only in tests, because the test room has no power-up. Not run on a phone.
- [x] **T029a Plan of the 24 worlds** · art-director · needs none · style, levels, assets, ui
  - Accept: `docs/style.md`, `style.json` and `manifest.json` hold 24 worlds that differ in shape, props and colour, a look of the screens for each, and the rules by which a seed makes an endless world. The loader and its tests pass. Started before gate 2 by the owner.
  - Result: worlds 13 to 24 have their own name, wall shape, props and colours, and all 24 a look of the screens and an ornament. The loader refuses a world where glass, gems or the ball stand out too little. The endless rules gave no fault in 10,000 seeds, and about 3,000 clearly different worlds by a colour estimate. Judged on drawn sketches, not on models.
- [x] **T029f New direction for worlds and screens** · art-director · needs T029a · style, ui
  - Accept: the owner chooses one of three directions, shown as finished-looking pictures of the same 4 worlds. All show open worlds, not a closed shaft. Then `docs/style.md`, `docs/ui.md` and `style.json` follow it for all 24 worlds. The owner rejected the look of T029a on 2026-12-24.
  - Chosen by the owner on 2026-12-24: direction B, "Light in the dark", after first choosing A.
  - Result: 24 open worlds in the dark, with place, light, frame, rooms, buttons and endless rules in `docs/style.md`, `docs/ui.md` and `style.json`. The loader checks contrast. Judged on flat sketches only, `preview_open.py`.
- [x] **T029b Screens in the look of a world** · app-ui · needs T029f · ui, style
  - Accept: Home, the counters, Settings and game over take the look of the world reached, in pictures of all 24, with text contrast of at least 4.5 to 1. Every tap guard and count rule stays.
  - Result: all four take the look of the world reached, in pictures of all 24. The lowest text contrast is 4.83 to 1 on game over with a new best depth and 4.91 elsewhere. The review found that text off-centre on a new best depth, which is fixed. 854 core, 500 app and 75 GPU tests passed. Without approved pictures of Home the worlds are drawn flat in code. The app only plays world 1, so players see only its look. Not run on a phone, and the first drawing of Home should be timed there.
- [x] **T026c Open worlds in the engine, a prototype** · renderer · needs stage 1 assets · architecture
  - Accept: pictures and numbers from the real engine show whether open worlds in the chosen direction can be drawn inside the limits.
  - Result: yes, without an extra render pass. Most triangles 27,357 of 30,000, draw calls 58 to 77 until rings and points are batched (target 55). Frame rate not measured, nothing ran on a phone. The code goes on in T029c.
- [x] **T029c Draw open kits** · renderer · needs T024a, T026a · architecture, assets
  - Accept: each world draws its own kit, a world without one falls back to world 1, and only the kits near the camera are in memory.
  - Result: w02 is drawn from its approved kit, worlds without one as walled wells. Off in the app until T022c; `--dart-define=KIT=assets/models` turns it on for tests. The fullest test room has 190 of 200 draw calls and 57,134 of 60,000 triangles. 128 pictures of the default game are unchanged. Reviewed twice, and the findings are fixed. Not run on a phone, and the real app was never started with an open world.
  - The renderer now covers worlds 13 to 24.
- [x] **T029g Second light of open worlds** · renderer · needs T029c · style, architecture
  - Accept: the second light leads in the Test room as `docs/style.md` says, shown in pictures, with all contrast limits kept.
  - Result: in Test the halos and the light on near surfaces take the second light. The edge of flat glass in w02 has at least 0.2525 of 0.25 there, in about 1,800 values of author and review. Rooms 1 to 5 are unchanged, and there are no extra draw calls. Reviewed twice. Not run on a phone.
- [x] **T029h Glass edges in Moss Valley** · renderer · needs T029g · style, architecture
  - Accept: the edge of flat glass has at least 0.25 in rooms 1 to 5 of w02 too, in a scan of all of them, and the look stays the same at a glance.
  - Result: at least 0.2541 in rooms 1 to 5 for panes 6 m away or further, in 4,250 values. Before, 100 of 2,760 were under 0.25. The scenery is a little darker, by about 0.02 in OKLab, and Test is unchanged after its first 3 s. No extra draw calls. The owner has pictures and has not answered yet. Not run on a phone.
- [x] **T029d Endless worlds** · renderer · needs T029a, T029c · style, architecture
  - Accept: the same seed and room always give the same world, 10,000 seeds in a row pass the contrast limits for glass and gems, and pictures of 24 of them look different.
  - Result: each room of Endless is a world from the seed, the same in Dart and `looks.py`. 10,000 seeds pass, and 116,000 other worlds in the review. The nearest is jade, at its limit of 0.15 open and 0.14 walled. 24 in a row look different. All are walled until kits are made. Not run on a phone.
  - When the third kit is made, run `endless_test.dart` with `--dart-define=ENDLESS_WORLDS=24` and look at worlds that mix kits.
- [x] **T029i Names of endless worlds** · app-ui · needs T029d · style, ui
  - Accept: Game over names the endless world by a word for its light and one for its kit, from the translation file.
  - Result: Game over names each endless world by its light and kit, such as "Azure Dunes", from one message in the translation file. Dart and `looks.py` agree on the 138 shared worlds and on 20,000 more. All 192 names fit on 320x480 and 360x780 up to 200% text. Reviewed. Not run on a phone.
- [x] **T029j Music of Endless** · app-ui · needs T029d · audio
  - Accept: `docs/audio.md` says which loop a room of Endless plays, and the app plays it. Now all rooms play `music_w00`.
  - Result: room 1 of Endless plays `music_w00`, each later room the loop of the world that gives its ground. Reviewed, 18 of 20 planted faults caught. Its one real bug, three loops in memory for a room, is fixed, and 150 random runs then held two at most. 1295 core, 952 app and 187 GPU tests passed. If a loop file cannot be loaded, Endless may be silent for a while. Not run on a phone, and the owner still has to listen.
- [x] **T029e 24 worlds in the rules** · game-core · needs T021, T029a · levels, gameplay
  - Accept: depth, speed, budget and mix of worlds 13 to 24 are in `balance.json` with checks, and Endless starts after world 24.
  - Set Endless to start at 12 m/s, or it is slower than world 24.
  - Result: worlds 13 to 24 are in `balance.json` with checks, and Endless starts at 38,124 m at 12 m/s. Rooms of worlds 1 to 12 are unchanged. Reviewed. 854 core, 489 app and 75 GPU tests passed. There are no real segments for these worlds, most of their obstacles have no rules yet, and the Endless safe room of T022 must be checked again.
- [ ] **GATE 3** · owner · needs T025, T026, T027, T028 · testing

## Stage R: real open worlds

The owner's plan of 2026-12-31, in `docs/open-worlds.md`. It goes before the open tasks of stage 4. By the owner's decision it starts although gates 2 and 3 have not passed. In all these tasks the rules, controls, physics and scoring stay unchanged.

- [x] **T060 Daylight and weather style** · art-director · needs none · open-worlds, style, assets
  - Accept: `docs/style.md` and `style.json` have sky, sun, haze, shadow, weather, slope and view for all 24 worlds. Neighbours differ in all of place, hour, weather and view. One concept picture of w01 at the size of a phone shows glass, gems and ball over their contrast limits by day.
  - Propose new names for worlds that no longer fit, such as Dawn Well. The owner decides.
  - Result: `docs/style.md` and `style.json` have all 24 places, the old look is in `docs/style-old.md`, and the loader checks contrast for every allowed tone of land. All four concept views of w01 pass the limits; the other places are colour sketches only. New names are proposed and wait for the owner. Passed `qa-reviewer`; its findings are fixed and were checked by the main session, not reviewed again.
- [x] **T061 Turned world** · renderer · needs none · open-worlds, architecture
  - Accept: with simple stand-in land, the view flies forward, with horizon and sky at slopes of 0 to 10 degrees. A test proves that the same taps give the same throws and the same run as before. Tests cover shards, crash shake and the move of the scene every 1,000 m.
  - Turn the scenery only, not the camera or the play. Propose a budget of triangles and draw calls for land, weather and effects from measurements.
  - Result: `--dart-define=TURNED=true` with `SLOPE` 0 to 10 shows it over stand-in land; without it the default pictures are byte-identical. The same taps give the same run at three slopes. Fullest Calm room: 157 calls, 36,768 triangles, of which land 17 and 8,832. Budget for land: 22 and 20,000, of the 200 and 60,000 for the whole picture. Passed `qa-reviewer` at the second try. No phone has run it.
- [x] **T067 The same tests on every computer** · game-core · needs none · testing, architecture
  - Accept: `old_runs_test.dart` passes on Mac and Windows and still notices a changed rule, and `test_near_side_only` checks the code as it is now. The recorded numbers come from another computer, whose sine and cosine differ in the last digit: on this Mac the commits where they were recorded give the same numbers as today's main, and not the recorded ones.
  - Result: passes on Mac, on Windows (4 of 4 tests, 2026-12-31) and in review. Whole numbers and events must be equal, decimals within 1e-5; 0.1% more gravity or ball speed is noticed in all seeds.
- [x] **T062 Snow village kit, w01** · modeller · needs T060, T061 · open-worlds, assets, style
  - Accept: far peaks, snow slopes, firs, wooden houses, masts and what holds the panes come from scripts, pass `check.py` and `asset-checker`, and fit the budget of T061.
  - Result: 16 models and `w01_place.json`, made by `make_land.py` and passed by `asset-checker` in the third round, are in `assets/models/`. 328,924 of 330,000 bytes, at most 19,879 of 20,000 triangles with all holders, 19 draw calls. The contrast limits hold in Blender; the ball has the least room, 0.318 of 0.3. Two builds on Windows gave the same bytes. Not seen in the game or on a phone yet.
- [~] **T063 Snow village in the game** · renderer · needs T061, T062 · open-worlds, architecture, style
  - Accept: w01 plays from room 1 to 6 in the open valley with a plain sky and haze, goes on into w02 without a loading screen, and passes the contrast limits. Panes in a row do not read as a tube in a moving picture.
  - Also: turn on the contrast limits in `turned_world_test.dart` (`hasLimits`), report a ninth holder of one kind through `_reportTooMany`, cover Endless in the count of holders, and test that `WellScene.restart` restarts the land.
  - So far (merged on 2027-01-01, not ticked): with `TURNED=true`, all 6 rooms of w01 play in the snow village and go on into w02 through a veil of haze, without a loading screen. The full check passes: 1,295 core, 978 app and 193 GPU tests. `qa-reviewer` failed one clause: the rim of a pane behind other whole panes can be under 0.25 (2 of 48 in a played run, 77 of 128 panes behind others when nobody throws). The next pane always has 0.392 or more. **Open:** the owner chooses between another look of the glass and a rule for the nearest panes only, see `docs/decisions.md`. Not seen on a phone.
  - Balls (merged on 2027-01-01): thrown balls fall in an arc in turned worlds, in the picture only. `qa-reviewer` passed it for w01 in the second round: in 480 runs no ball through glass or gems, and 0 of 25,897 hits off the path. Open: jumps with swinging rods before w06 is turned, and the bounce off the invisible wall (Q12).
- [x] **T064a Pictures of the new screens** · art-director · needs T060 · open-worlds, ui, style
  - Accept: pictures at phone size of Home, Playing, World select and Game over in the snow village, and of Home in one night world, follow the plan in `docs/ui.md`. Then the owner chooses or asks for changes.
  - Result: pictures of six screens in w01 and Home in w14, measured at 5.4 to 1 or better. The owner said yes on 2026-12-31. The scripts are `tools/assets/preview_screen*.py`.
- [x] **T065 Test build of the valley** · app-ui · needs T063 · testing, open-worlds
  - Accept: `tools/check.sh` passes, a release build is ready for the owner's phone, and pictures and a short film are made.
  - Result: release build of `7a32242` with `TURNED=true`, 58 MB, debug key. The full check passed on the same code (`cca978f`). Films, pictures and the APK are in `build/t065/`, not in git. On an Android 11 emulator the village loads and plays to Game over without an error: one run of 64 m, 56.3 fps on average, lowest 41, while it was filmed and the PC was busy. That is not a phone result. T063 is still open for the glass (Q10).
- [ ] **GATE R1** · owner · needs T065 · open-worlds
  - Pass: the owner likes the valley on the phone, and it holds 60 fps there, never below 45.

The order the owner chose on 2026-12-31: scenery, glass break, gems, in-game screen, menus, world effects. After each of T068, T069, T064b and T064c: a test build, the measured fps on the phone, how to check it, and the owner's yes.

- [ ] **T068 Glass break and ball** · renderer · needs GATE R1 · open-worlds, architecture, ui
  - Accept: a crack flash, tumbling shards that mirror the sky, a burst of sparkles, a frosty ball trail and an impact flash, all from fixed pools and inside the budget of T061. A slight shake only on big breaks. Shards never hide glass or targets, also right after flying through a pane. Reduced motion is respected.
- [ ] **T069 Gems and combo** · renderer, then sound-maker · needs T068 · open-worlds, architecture, ui, audio
  - Accept: gems spin, glint and burst, and a picture of the gem flies to the ball counter while the count changes at once. A new combo level gives a short glow and its own sound at full speed, never slow motion.
- [ ] **T064b In-game screen by day** · app-ui · needs T069 · ui, open-worlds, style
  - Accept: Playing looks like the picture of T064a, says distance and Combo, uses the font Nunito, and is readable over the bright valley, also at 130% text and on a 720 x 1280 screen.
- [ ] **T064c Menus by day** · modeller, then app-ui · needs T064b · ui, assets, style
  - Accept: Home, World select, Paused, Game over, Settings and the continue offer look like the pictures of T064a. Buttons squash, panels slide in, numbers count up, and reduced motion stops that. Settings has shake and flashes each by itself. The worlds have their new names. The icon of World select is a path or map, not a planet. All screens are readable at 130% text and on a 720 x 1280 screen.
- World effects of the snow village (light snow, chimney smoke, flags, the ringing bell, ice reflections) come with T076, T078 and T082.
- [ ] **T066 Quality setting** · app-ui, then renderer · needs T064c · open-worlds, ui
  - Accept: Settings has low, medium and high and a switch for each effect. They are saved, work at once, and low equals the look of gate R1.

The 12 effects, one at a time. Each needs the one before **and the owner's yes to it**. Accept for each: "For each effect" in `docs/open-worlds.md` is met, and w01 still passes the contrast limits.

- [ ] **T070 Procedural noise** · renderer · needs T066 · open-worlds, architecture
- [ ] **T071 Normal maps** · renderer, modeller · needs T070 · open-worlds, architecture, assets
- [ ] **T072 Roughness maps** · renderer, modeller · needs T071 · open-worlds, architecture, assets
- [ ] **T073 Ambient occlusion** · modeller, renderer · needs T072 · open-worlds, assets
- [ ] **T074 Sky light** · renderer, modeller · needs T073 · open-worlds, architecture, assets
- [ ] **T075 Soft shadows** · renderer, modeller · needs T074 · open-worlds, architecture
- [ ] **T076 Reflections** · renderer · needs T075 · open-worlds, architecture
- [ ] **T077 Inner glow** · renderer · needs T076 · open-worlds, architecture
- [ ] **T078 Particles** · renderer · needs T077 · open-worlds, architecture
- [ ] **T079 Light beams** · renderer · needs T078 · open-worlds, architecture
- [ ] **T080 Speed streaks** · renderer · needs T079 · open-worlds, architecture
- [ ] **T081 Colour grading** · renderer, art-director · needs T080 · open-worlds, style

All worlds:

- [ ] **T082 Weather kit** · renderer · needs T081 · open-worlds, architecture
  - Accept: every kind of weather in `docs/open-worlds.md` comes from numbers in the world's data, shows in a test room, keeps gems and glass over their limits, and respects reduced motion.
- [ ] **T083a Worlds 2 to 4** · modeller, renderer · needs T082 · open-worlds, assets, style
  - Accept, for a to g: each world is approved by `asset-checker`, plays in the game with its weather and view, and the owner has pictures. w02 is made again for the turned world.
- [ ] **T083b Worlds 5 to 7** · modeller, renderer · needs T083a · open-worlds, assets, style
- [ ] **T083c Worlds 8 to 10** · modeller, renderer · needs T083b · open-worlds, assets, style
- [ ] **T083d Worlds 11 to 13** · modeller, renderer · needs T083c · open-worlds, assets, style
- [ ] **T083e Worlds 14 to 17** · modeller, renderer · needs T083d · open-worlds, assets, style
- [ ] **T083f Worlds 18 to 21** · modeller, renderer · needs T083e · open-worlds, assets, style
- [ ] **T083g Worlds 22 to 24** · modeller, renderer · needs T083f · open-worlds, assets, style
- [ ] **T084 World comparison** · art-director · needs T083 · open-worlds, style
  - Accept: a side-by-side picture shows 24 distinct places, and no two neighbours share hour, weather or view.
- [ ] **T085 Endless in open worlds** · renderer · needs T084 · open-worlds, architecture
  - Accept: the same seed and room always give the same place, weather and light, and 10,000 seeds pass the contrast limits.
- [ ] **T086 Home pictures and app icon** · modeller · needs T084 · open-worlds, assets, ui
  - Accept: Home shows the reached world by its new look, and the icon fits the game.
- [ ] **T087 Remove the walled well** · renderer, packager · needs T085, T086 · open-worlds, architecture, assets
  - Accept: no code or asset of the walled well is left, all tests pass, and a missing kit still shows a plain open place.

## Stage 4: full content

- [x] **T030 Obstacles for worlds 3 to 6** · game-core · needs GATE 3 · levels, gameplay
  - Accept: rotating pane, door, thick pane and rods have rule tests.
  - Result: all four have rules and tests, and rooms without them play as before, compared over thousands of runs. Reviewed, and the findings are fixed. 1,013 core, 558 app and 75 GPU tests passed. Nothing draws them yet (T035a), and no file with real rotating glass was tested (T033a). When T022 arrives, check its segments for world 5 on: rods need `turn`, and rotating panes and buttons have fixed places.
- [x] **T031 Burst and Rain** · game-core · needs GATE 3 · gameplay
  - Accept: all power-up edge cases have tests.
  - A free throw during Rain must not set `endReason` to "out of balls" (`well_game_sim.dart`).
  - Result: both have rules, and every edge case has a test. Reviewed: 1,200 random runs gave no mismatch, and 2,100 runs of rooms without them play as before. Nothing draws them (T035c), and nobody has played them yet.
- [x] **T032 Obstacles for worlds 7 to 12** · game-core · needs T030 · levels, gameplay
  - Accept: frosted, iris, circling gems, wind, linked and Heart have rule tests.
  - Result: all six have rules and tests, and the checker knows them. Reviewed, and the findings are fixed. 3,000 runs of rooms without them play as before. Tested with made-up glass, because the real files come with T033b. Nothing draws them yet (T035b), and nobody has judged the wind in play.
- [x] **T033a Rotating, thick and frosted panes** · glass-maker · needs GATE 3 · assets
  - Accept: 3 pane types with 4 breaks each approved or replaced by a listed fallback.
  - Result: 3 whole and 12 broken panes, 17 to 22 shards each, no fallback used. `asset-checker` passed all 15. The rules of rotating panes work with the real files. Seen only in Blender previews: nothing draws them in the game yet (T035a, T035b).
- [x] **T033b Iris, linked and Heart panes** · glass-maker · needs GATE 3 · assets
  - Accept: 3 pane types with 4 breaks each approved or replaced by a listed fallback.
  - Result: 3 whole and 12 broken panes, 18 to 24 shards each, no fallback used. `asset-checker` passed all 15, and the rules of T032 work with the real files. Seen only in Blender previews: nothing draws them in the game yet (T035b).
- [x] **T033c Mechanical parts, Burst and Rain** · modeller · needs GATE 3 · assets
  - Accept: door, button, rods, Burst and Rain approved or replaced by a listed fallback.
  - Result: five models, no fallback used. `asset-checker` passed button, rods and Rain at once, and door and Burst after one change each. Seen only in Blender previews: nothing draws them in the game yet (T035a, T035c). `check.py` still accepts a flattened rod, flat door panels and an octahedron as the glass of the button.
- [-] **T034a Open kits, worlds 3 to 5** · modeller · needs GATE 3 · assets, style
  - Replaced by T083, see `docs/open-worlds.md`.
  - Accept: the open kit of each world approved or replaced by a listed fallback.
- [-] **T034b Open kits, worlds 6 to 8** · modeller · needs GATE 3 · assets, style
  - Replaced by T083, see `docs/open-worlds.md`.
  - Accept: the open kit of each world approved or replaced by a listed fallback.
- [-] **T034c Open kits, worlds 9 to 12** · modeller · needs GATE 3 · assets, style
  - Replaced by T083, see `docs/open-worlds.md`.
  - Accept: the open kit of each world approved or replaced by a listed fallback.
- [-] **T034e Open kits, worlds 13 to 18** · modeller · needs T029f · assets, style
  - Replaced by T083, see `docs/open-worlds.md`.
  - Accept: the open kit of each world approved or replaced by a listed fallback.
- [-] **T034f Open kits, worlds 19 to 24** · modeller · needs T029f · assets, style
  - Replaced by T083, see `docs/open-worlds.md`.
  - Accept: the open kit of each world approved or replaced by a listed fallback.
- [-] **T034d World comparison** · art-director · needs T034a, T034b, T034c, T034e, T034f · assets, style
  - Replaced by T084, see `docs/open-worlds.md`.
  - Accept: a side-by-side image shows 24 distinct worlds.
- [x] **T035a Draw obstacles, worlds 3 to 6** · renderer · needs T030, T033a, T033c · architecture, levels, assets
  - Accept: rotating pane, door, thick pane and rods appear and work in a test room.
  - Rotating panes and their remains must be drawn at `x` and `z` of the pane, and their opening needs a ring like that of gap panes. Draw thick glass 0.045 m higher than its depth, whole and broken. Replace the stand-ins in `well_models.dart`, and correct the heights in the comment of `vertex_inputs.glsl`. See the open entries in `docs/decisions.md`.
  - Result: all four are drawn and follow the rules in a test room that only tests can open. Reviewed: no picture disagrees with the rules, and 16 of 17 faults made on purpose were found; the last has a test now. At most 119 draw calls and 51,692 triangles. No frame rate was measured, and nothing ran on a phone. Frames, landmarks and the door in the open w04 wait for T029c.
- [x] **T035b Draw obstacles, worlds 7 to 12** · renderer · needs T032, T033b, T035a · architecture, levels
  - Accept: every obstacle type appears and works in a test room.
  - Find blades by name and draw all 8 with one draw call. Place the Heart model 0.06 m above the middle of its glass. Show its cracked layers and the line between linked panes. See `docs/assets.md` and the open entries in `docs/decisions.md`.
  - The blades of an iris slide by `Balance.irisBlades`, and need 0.49 m beyond the shaft. The glowing line of linked panes and the dust of wind have no rules yet.
  - Frosted glass needs a formula that does not clear the middle. See `docs/decisions.md`.
  - Result: all six are drawn and follow the rules in a test room that only tests can open. Reviewed: 60 simulated runs through real rooms showed no picture that disagrees with the rules, and all 25 faults made on purpose were found. Linked panes got marks after the review. At most 142 draw calls and 43,460 triangles. No frame rate was measured, and nothing ran on a phone.
- [x] **T035c Draw Burst and Rain** · renderer, then app-ui · needs T031, T033c, T024d · architecture, style, ui
  - Accept: both items, the flash of `BallExploded`, and free throws can be seen in a test room, and the power-up button shows Feather, Burst and Rain apart.
  - Result: Burst, Rain, the flash, free balls and three marks on the button are drawn, and can be seen in a test room that only tests can open. At most 192 of 200 draw calls and 55,168 of 60,000 triangles in the fullest Calm room of w02. Reviewed twice, and the findings are fixed. The frame rate with explosions was not measured: do it on the phone. Nothing ran on a phone or emulator.
- [~] **T036 Segments, worlds 3 to 6** · level-designer · needs T030, T031 · levels
  - Accept: same as T022.
  - Nothing checks the first world of a power-up, so set `minWorld` by hand: 3 for Burst, 5 for Rain.
  - On `main`: 88 segments and 24 safe rooms. 10,000 rooms per world pass, with safe rooms for at most 0.12%. Reviewed. Not met: the simulated player ends above the budget in 7 of 8 cases, so the owner has to choose, as for T022. The 7 tests are skipped and marked `NOT MET`; turn them into real limits after the choice.
  - `pubspec.yaml` must list `assets/levels/safe/` when the app plays real rooms.
- [~] **T037 Segments, worlds 7 to 12** · level-designer · needs T032, T036 · levels
  - Accept: same as T022.
  - Keep 0.1 s from the edges of the open beats of an iris (`docs/levels.md`). Settle first how room 1 of world 9 gets circling gems.
  - On `main`: 132 segments and 36 safe rooms. 10,000 rooms per world pass, with safe rooms for at most 0.05%. Reviewed. Not met: the simulated player ends above the budget in every world, so the owner has to choose, as for T022 and T036. The 12 tests are skipped and marked `NOT MET`.
- [x] **T038 Endless well** · game-core · needs T037 · levels
  - Accept: speed rises by 0.2 to 12 m/s, and 1,000 endless rooms pass the checker.
  - Includes safe rooms for worlds 13 to 24 and Endless: with the segments of worlds 3 to 12, 56 of 7,920 rooms could not be built, all in worlds 13, 17, 18, 23 and 24. The Endless safe room replaces the one on the branch of T022, which was made for the old depth and speed.
  - Result: `RunRooms` plays all worlds and then Endless without an end. 10,000 Endless rooms pass, and 1,000 in each test run. 73 safe rooms are used for at most 0.8% of the rooms of a world. Reviewed: the same seed gave the same rooms in 10,412 comparisons. With the present values Endless stays at 12 m/s; a lower start with steps of 0.2 is tested. Not met here either: the ball budget, see T037. The app does not use it yet, and needs T022 for worlds 1 and 2.
- [x] **T039a Remaining sound effects** · sound-maker · needs GATE 3 · audio
  - Accept: all 30 effects pass the checks.
  - Result: the 12 missing effects passed `asset-checker`, and both gaps in `check.py` are closed. The game plays 27 of the 30. The 3 menu sounds wait for T039d. Judged by measurement only, so the owner still has to listen.
- [x] **T039d Play the menu sounds** · app-ui · needs T025b, T039a · audio, ui
  - Accept: tap, back and new record are played by the screens, follow the Sound switch, and never sound like a throw during a run.
  - Result: the shared controls play tap and back, and Game over the new record. A run has no menu sound. Reviewed, and the findings are fixed; TalkBack is told of each press. Seen in the log of an emulator. Nobody has listened to it, and it was not run on a phone or with TalkBack.
- [x] **T039b Music, worlds 3 to 7** · sound-maker · needs GATE 3 · audio
  - Accept: 5 loops pass the checks.
  - First add rules to `lib/music.py`: clicks and gaps anywhere in the file, beats on the 96 BPM grid, the loss in mono, and the strongest tone outside the scale. Altered loops with these faults passed the review of T025.
  - Result: 5 loops pass, and `asset-checker` approved each. It refused the first version of the new rules, which then got better at the loop point and at crackle. The app plays the loops of worlds 1 to 7. Judged by measurement only, so the owner still has to listen. Not run on a phone.
- [x] **T039c Music, worlds 8 to 12 and Endless** · sound-maker · needs GATE 3 · audio
  - Accept: 6 loops pass the checks, and all 13 have matching loudness.
  - Hard attacks may be refused as crackle: the limit is 8, and w05 reaches 6.0. Then soften the attack, and do not raise the limit.
  - Result: 6 loops pass, `asset-checker` approved each, and all 13 are within 0.1 dB of each other. The app plays each in its world, and worlds 13 to 24 use that of world 12. Judged by measurement only, so the owner still has to listen. Not run on a phone.
- [x] **T040 Beat timing** · renderer · needs T035, T039 · audio
  - Accept: moving panes stay within 50 ms of the beat for 5 minutes.
  - Result: the panes were exact already, but the music was not in time with them. In simulation it now stays within 45 ms for over 5 minutes, with clocks up to 0.03% apart. Not counted: 1.5 s after a start, about 1 s after a frame that loses steps, and about 1.5 s after the sound delay changes. Reviewed twice. Not measured on a phone, and nobody has listened to it.
- [x] **T041a Menu icons** · modeller · needs GATE 3 · ui, assets
  - Accept: 20 icons approved or replaced by a listed fallback.
  - Result: 20 icons of 192 px, 49 KB together, white so that the app colours them, the same bytes each time. All passed `asset-checker`, motion and credits at the second try, with no fallback. They are in `assets/ui/`. T041b adds that folder to `pubspec.yaml` and shows them, always with a word beside motion, credits and privacy. Not seen in the app or on a phone.
- [ ] **T041b World select** · app-ui · needs T084, T041a · ui, assets
  - It is a path through the places, see the plan in `docs/ui.md`. It is built in T064c with w01 and the old worlds, and T041b completes it.
  - Accept: 12 worlds unlock correctly, and those runs do not change best depth.
- [ ] **T042 Full asset rebuild** · packager · needs T033, T087, T039, T041 · assets
  - Accept: `build_all.sh` works from a clean checkout, the total is 45 MB or less, and the report lists fallbacks.
- [ ] **T043 Full test pass** · qa-reviewer · needs T038, T040, T042 · testing, product
  - Accept: a table shows every requirement ID with its evidence.
- [ ] **GATE 4** · owner · needs T043 · testing

## Stage 5: closed test

- [ ] **T050 Continue with an ad** · app-ui · needs GATE 4 · release, ui, gameplay
  - Accept: works with test ads, and the game is unchanged when `adsEnabled` is false.
  - `continueRun` must set `endReason` back to null, and the 15 balls need an event, or the balls of that room no longer add up.
- [ ] **T051 Analytics and crash reporting** · app-ui · needs GATE 4 and answer Q5 · release
  - Accept: offline events arrive later, and a test crash is received.
- [ ] **T052a Store images** · modeller · needs GATE 4 · release, style
  - Accept: icon and feature graphic are approved.
- [ ] **T052b Screenshots and listing** · packager · needs T052a · release, style
  - Accept: 6 captured screenshots and the listing text are ready.
- [ ] **T053 Release build** · app-ui · needs T050, T051, T052 · release
  - Accept: the unsigned release bundle builds, is under 60 MB to download, and every agent item in the checklist is ticked.
- [ ] **GATE 5** · owner · needs T053 · testing

## Stage 6: release

- [ ] **GATE 6** · owner · needs GATE 5 · release

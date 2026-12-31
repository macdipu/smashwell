# Handoff, 2026-12-31

## Start with this

1. **Finish T062, the snow village models** (modeller). All work so far is in `main`; `pictures/snow_village_so_far.jpg` shows it at 40, 245, 330 and 580 m. `asset-checker` rejected the first version, and the repair was stopped before its end so that the owner could change computers. Open:
   - Go through the faults: houses on ponds and through fences, hovering on slopes, the hole in the snowman, the loose rope of hold_02, plain mountains, vanishing fence rails, grey shade, masts inside houses, path, footprints. Most look repaired, but only the tests and four small pictures were looked at. The last build shows nearly empty snow at the sides close to the camera, and the path fence looks like a chain of brown blocks.
   - Measure contrast again (`preview_land.py --measure`), as the shade changed. The ball had only 0.319 against 0.3.
   - Build twice for the same bytes, make the final pictures (three moments, the parts, and 12 moments, 8 of them within 0 to 720 m), then `asset-checker` again and tick.
   - Make the models first: they are not in git. `blender --background --factory-startup --python-exit-code 1 --python tools/assets/make_land.py -- --world w01 --part all --out build/assets`
2. **T063 Snow village in the game** (renderer). Build the kit from `w01_place.json` and its GLBs, with the kit's own light and the haze, sky and day look of `daylight` in `style.json`. The row in `TASKS.md` lists what else T061 left for it.
3. **T065 Test build**, then **stop at gate R1**: the owner tries the valley on the phone and the fps is measured there.
4. After the gate, in the owner's order: T068 glass break and ball, T069 gems and combo, T064b in-game screen, T064c menus, T066 quality setting, then the 12 effects one by one. **Stop after each** with a test build, the fps on the phone and how to check it.

Apart from that chain:

- **T029j (Endless music)** is on the branch `worktree-agent-af8bf66f6b64e9966`, which is only on the owner's other computer. It must be pushed from there. Then GPU tests, `qa-reviewer`, merge and tick.
- **T067** needs one run on Windows, in `packages/smashwell_core`: `bash ../../tools/dart.sh test test/old_runs_test.dart`. Then tick it.

`/next-task` finds these in `TASKS.md`.

## What was done on 2026-12-31

- **T060:** light, weather and colours of all 24 places. **T061:** the world flies forward. **T064a:** pictures of the new screens, approved by the owner. **T067:** the rules tests pass on this Mac again.
- The owner also approved the new world names, the font Nunito, the word "Combo" on the screen, and glow and sound instead of slow motion. All are in `docs/decisions.md`. None is in the app yet.
- **The normal game still shows the fall down the well.** To see the forward flight over stand-in land: `flutter run --enable-flutter-gpu --dart-define=TURNED=true --dart-define=SLOPE=5`.
- Full check of `main` at `c42c3e4`: 1,295 core, 929 app and 187 GPU tests passed. Nothing of this has run on a phone.

## Pictures to aim for

In `pictures/`, as `build/` is not in git: `goal_village_*.jpg`, `goal_screens.jpg`, `goal_screen_*.jpg` and `the_24_places.jpg`. The full-size versions are in `build/worlds/` on the owner's drive, and the scripts `tools/assets/preview_valley.py`, `preview_places.py` and `preview_screens.py` make them again.

## Do not

- Do not go on with T034 or the w01 part of T024a. T062 and T083 replace them.
- Do not use `kit02/` and the older pictures in this folder as the goal. They show the old look of Moss Valley.
- Do not change `packages/smashwell_core`, `balance.json` or `assets/levels/` for the look.

## Waiting for the owner

- The ball budget (T022, T036, T037).
- Listening to the music and sounds.
- `pubspec.lock` in the main checkout on the Mac has a change that no task made (cupertino_ui 1.1.8, vector_math 2.4.4). It is not committed; ask before undoing it.
- Everything on a phone: frame rate, memory, load times, sound delay. Gates 2 and 3 have not passed.

The three branches that `older.md` calls lost are joined into `main` as history only. Their files are not used.

Older notes, also on building on another machine, are in `older.md`.

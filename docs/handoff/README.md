# Handoff, 2027-01-01

## Start with this

1. **T063 Snow village in the game** is in `main`, but not ticked. It shows with `TURNED=true` (`pictures/village_in_engine.png`, `village_to_world_2.png`). Open: panes behind other whole panes can be too faint, question Q10 in `docs/decisions.md`. Everything else passed `qa-reviewer`.
2. **Gate R1, stop here:** the test build of T065 is ready. The owner tries the valley on the phone, answers Q10, and the fps is measured there. Build it again with `flutter build apk --release --dart-define=TURNED=true --dart-define=COMMIT=$(git rev-parse --short HEAD)`. For T068: on snow, the white lines of a pane look very thick in the moment of a crash.
3. After the gate, in the owner's order: T068 glass break and ball, T069 gems and combo, T064b in-game screen, T064c menus, T066 quality setting, then the 12 effects one by one. **Stop after each** with a test build, the fps on the phone and how to check it.


`/next-task` finds these in `TASKS.md`.

## What was done on 2026-12-31

- **T060:** light, weather and colours of all 24 places. **T061:** the world flies forward. **T064a:** pictures of the new screens, approved by the owner. **T067:** the rules tests pass on this Mac again.
- The owner also approved the new world names, the font Nunito, the word "Combo" on the screen, and glow and sound instead of slow motion. All are in `docs/decisions.md`. None is in the app yet.
- **The normal game still shows the fall down the well.** For the snow village: `flutter run --enable-flutter-gpu --dart-define=TURNED=true`, with `SLOPE` 5 by default.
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

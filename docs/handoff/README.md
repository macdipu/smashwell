# Handoff, 2026-12-24

Work on the richer look (T018d to T018g) stopped half way. Everything so far is in `main`. Delete this folder when the steps below are done.

All steps of `tools/check.sh` and all Blender tests passed on this state, on a PC. The new look has not run on an emulator or a phone.

| Task | State | Next |
| --- | --- | --- |
| T018f name and screens | Built. First review's points fixed, second review not finished | `qa-reviewer` on `git diff c73f11d 4c2f5da` |
| T018d light, glass, edges | Built. The last commit makes the stone darker and is not reviewed | Look at pictures of all worlds, then `qa-reviewer` |
| T018e models and icon | Scripts done, all 10 files pass `check.py`. The gem and `w01_prop_01` were rejected once and recut, the new versions are not reviewed | See below |
| T018g rounder panes | Not started | `glass-maker` |

The game still uses the old approved models in `assets/models/`. The stricter `check.py` rules are for the new ones, so the old ones may fail them.

## Steps

1. Build the new models with `make_wall.py`, `make_prop.py`, `make_gem.py`, `make_item.py` and `make_store.py` in `tools/assets/` (Blender 4.5). Let `asset-checker` review the gem, all props, the ball, the walls without their outside, and the icon.
2. Copy the approved models to `assets/models/`, set their status in the manifest, and run `git apply docs/handoff/new_model_tests.patch`. The patch expects the shapes of the first new models, so adjust its triangle counts: gem 62, ball 432.
3. Install the icon as an Android adaptive icon. The app still has Flutter's default icon.
4. Finish the reviews, tick the tasks, and add the new choices to `docs/decisions.md`: smoothing with a switch, baked shadow in `COLOR_0`, the new triangle limits, the drawn name and numbers, and how a new best depth is judged.
5. Do T018g, then check the whole game on an emulator and send the owner pictures.
6. Make the gate 2 build again (T017b). Do not start the test with 10 players with the build of `e5fccfb`, which has the old look.

Waiting for the owner: measurements on the phone (T016b, T017b), gate 2, and whether the name Smashwell stays.

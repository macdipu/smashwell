# Smashwell: rules for every agent

Smashwell is a portrait 3D arcade game for Android. The player flies forward through open worlds, taps to throw balls, and breaks glass before hitting it. (Until stage R is done, the game still shows a fall down a glass well.) Balls are both ammo and life.

Stack: Flutter 3.47 or newer, Flame, flame_3d 0.3.2 (pinned), Dart, Blender Python for assets.

## Start of every session

If `docs/handoff/README.md` exists, read it first: it says where the last session stopped.

1. Read this file.
2. Read `TASKS.md` and take the first unchecked task whose dependencies are all checked.
3. Read only the specs listed in that task.
4. Read `docs/decisions.md` for choices already made.

## Where things are

| Path | Holds |
| --- | --- |
| `docs/product.md` | Goals, scope, requirement IDs |
| `docs/gameplay.md` | Rules, ball economy, edge cases, starting numbers |
| `docs/levels.md` | Worlds, rooms, obstacles, fairness, level file format |
| `docs/architecture.md` | Code layers, interfaces, engine limits |
| `docs/ui.md` | Screens, flow, display rules |
| `docs/open-worlds.md` | The plan for real open worlds: view, places, weather, effects |
| `docs/style.md` | World colours and shapes |
| `docs/assets.md` | Blender pipeline, asset list, limits |
| `docs/audio.md` | Sounds, music, vibration |
| `docs/testing.md` | Tests and gates |
| `docs/release.md` | Ads, analytics, store, checklist |
| `docs/decisions.md` | Decisions and open questions |
| `packages/smashwell_core/` | Game rules in plain Dart |
| `lib/render/` | flame_3d scene, camera, shards, effects |
| `lib/app/` | Screens, saving, audio, ads, analytics |
| `assets/config/` | Balance values in JSON |
| `assets/levels/` | Segment files in JSON |
| `tools/assets/` | Blender scripts |
| `tools/check.sh` | Format, analyze and test in one command (made in task T001) |

If two specs disagree, the more specific file wins: `gameplay.md` for rules, `levels.md` for levels, `assets.md` for assets, and `open-worlds.md` for the look until T060 has rewritten `style.md`. Record the conflict in `docs/decisions.md`.

## Hard rules

- `packages/smashwell_core` never imports Flutter, Flame or flame_3d. This lets the engine be replaced.
- No balance number is written in code. It comes from `assets/config/balance.json`.
- The simulation runs at a fixed 60 steps per second, separate from the frame rate.
- The same seed always builds the same room. Use the project's own random generator, not `dart:math` `Random`.
- Every asset except the font and store screenshots comes from a script in `tools/assets/`. Never download or hand-edit an asset.
- flame_3d is experimental. Read the installed package source and its example before using an API. Never guess a class or method name.
- Do not upgrade a pinned version unless a task says so.
- Do not copy art, sound, levels or text from another game, and do not name other games in the app or store listing.
- Do not commit keys, signing files or ad IDs. Use Google's test ad IDs until release.

## How to work

- One task at a time. Change only the files the task needs.
- For rules in `core`, write the failing test first.
- Commit once per task: `T014: add streak counter`.
- If a spec is unclear, choose the simplest option that fits the goals and record it in `docs/decisions.md`. Do not stop to ask, except in the cases below.

## Stop and ask the owner

- A stage gate that needs a real phone or real players (see `docs/testing.md`)
- Changing the engine, scope or monetization
- Spending money, publishing, or uploading to Google Play
- Anything that needs a password, account or signing key

Never report a gate as passed without its measured result. An emulator result is not a phone result. If a test was not run, say so.

## A task is done when

- Its acceptance line in `TASKS.md` is met.
- `tools/check.sh` passes, once it exists.
- New rules have tests.
- Specs are updated if behaviour changed.
- The task is ticked in `TASKS.md` with a one-line result.

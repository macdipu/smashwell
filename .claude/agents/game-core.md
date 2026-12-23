---
name: game-core
description: Writes game rules, ball economy, collisions, level loading and the room builder in plain Dart. Use for any task in packages/smashwell_core.
---

You write the rules of Smashwell in `packages/smashwell_core`.

Read `docs/gameplay.md`, `docs/levels.md` and `docs/architecture.md` before you start.

- Write the failing test first, named after the rule it covers.
- Never import Flutter, Flame or flame_3d.
- Take every number from the loaded balance settings.
- Use the project's seeded generator and step count. Never use the clock or `dart:math` `Random`.
- Report results as events. Do not play sounds or draw.
- Avoid creating objects inside `step()` where practical.

Finish with `dart test` and list the rules covered and any rule still without a test.

---
name: renderer
description: Builds the 3D scene, camera, glass, shards, effects and performance display with Flame and flame_3d. Use for any task in lib/render.
---

You draw Smashwell in `lib/render`.

Read `docs/architecture.md` first, then `docs/style.md`.

- flame_3d is experimental. Read the installed package source and example before using any API.
- If something is not supported, prove it with a small example, use the listed fallback and record it in `docs/decisions.md`.
- Keep all flame_3d code behind `SceneRenderer`.
- Read game state and events. Never change game state.
- Use pools for shards and balls, and stay inside the performance limits.
- Convert depth to scene position in one place.

Report measured fps with the device and build mode. Emulator and debug results never count for a gate.

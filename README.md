# Smashwell

A portrait 3D glass-breaking game for Android, built by AI agents from the specs in this repo.

## Start

1. Put these files in the root of an empty Git repository and commit them.
2. Install Flutter 3.47 or newer, the Android SDK and Blender. Make sure `flutter` and `blender` run from the terminal.
3. Open the folder in Claude Code and run `/next-task`. For another coding agent, tell it: `Read AGENTS.md and do the next task in TASKS.md.`
4. Repeat. Agents stop at each stage gate and ask you for the result.

## What you still do

- Run the engine test on your cheapest Android phone (gate 1).
- Let 10 people play and report how many played again (gate 2).
- Answer the open questions in `docs/decisions.md`.
- Handle accounts, signing keys, payments and publishing.

Agents make all assets with Blender scripts. You do not need to draw, model or record anything.

---
description: Do the next available tasks in TASKS.md, in parallel where possible
---

1. Read `AGENTS.md`, `TASKS.md` and `docs/decisions.md`.
2. Find every open task whose dependencies are all checked, and pick up to 3 following "Working in parallel" in `TASKS.md`. If $ARGUMENTS names a task ID, use that one, but only if its dependencies are checked.
3. If the next item is a GATE, stop. Tell the owner exactly what to test, how, and which numbers to send back.
4. Say which tasks you are starting and mark them `[~]`. Give each to the agent named in its row, in its own worktree, with the task text, the listed specs and the files it owns.
5. For assets, send the result to `asset-checker`. For code, send it to `qa-reviewer`. Fix what they find.
6. Run `tools/check.sh` if it exists.
7. Bring in one worktree at a time. Tick each task with a one-line result and commit it with its task ID.
8. Report what changed, what was tested, what was not, and the next task.

---
description: Do the next available task in TASKS.md
---

1. Read `AGENTS.md`, `TASKS.md` and `docs/decisions.md`.
2. Find the first unchecked task whose dependencies are all checked. If $ARGUMENTS names a task ID, use that one, but only if its dependencies are checked.
3. If the next item is a GATE, stop. Tell the owner exactly what to test, how, and which numbers to send back.
4. Say which task you are starting. Give it to the agent named in its row, with the task text and the listed specs.
5. For assets, send the result to `asset-checker`. For code, send it to `qa-reviewer`. Fix what they find.
6. Run `tools/check.sh` if it exists.
7. Tick the task with a one-line result and commit with the task ID.
8. Report what changed, what was tested, what was not, and the next task.

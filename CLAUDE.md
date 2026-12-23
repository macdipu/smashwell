@AGENTS.md

## Claude Code notes

- Project agents are in `.claude/agents/`. Give each task to the agent named in its `TASKS.md` row.
- Run `/next-task` to pick up the next available task.
- Run agents in parallel only when their tasks touch different folders and neither depends on the other.
- The agent that made an asset never reviews it. Use `asset-checker`.
- After a code task, use `qa-reviewer` before ticking it.
- Only the main session edits `TASKS.md` and commits, so parallel agents do not collide.

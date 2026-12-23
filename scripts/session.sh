#!/usr/bin/env bash
# Multi-machine progress tracking. Git is the shared memory.
#   bash scripts/session.sh start
#   bash scripts/session.sh end "what was done" "next step"
# Machine name: $GAME_MACHINE if set, else hostname.
set -euo pipefail
cd "$(dirname "$0")/.."

machine="${GAME_MACHINE:-$(hostname)}"
today="$(date +%Y-%m-%d)"
now="$(date +%H:%M)"
branch="$(git symbolic-ref --short HEAD 2>/dev/null || echo no-git)"
commit="$(git rev-parse --short HEAD 2>/dev/null || echo uncommitted)"

case "${1:-}" in
  start)
    echo "== Session start: $machine · $today $now · $branch@$commit =="
    if git rev-parse --git-dir >/dev/null 2>&1 && git remote | grep -q .; then
      git fetch --quiet && git status -sb | head -1
    fi
    echo
    echo "== In progress / blocked =="
    grep -nE '^\*\*(IN PROGRESS|BLOCKED)' progress/TASKS.md || echo "(none)"
    echo
    echo "== Next TODO milestone =="
    grep -nE '^\*\*TODO' -B1 progress/TASKS.md | head -2 || true
    echo
    echo "== Last 2 session log entries =="
    awk '/^### /{n++} {buf[n]=buf[n] $0 "\n"} END{for(i=(n>1?n-1:1);i<=n;i++) printf "%s", buf[i]}' progress/SESSION_LOG.md
    echo "== Open questions =="
    sed -n '/^## Open questions/,/^## /p' progress/MEMORY.md | sed '1d;$d'
    ;;
  end)
    summary="${2:?summary required}"
    next="${3:?next step required}"
    {
      echo
      echo "### $today $now · machine: $machine · branch: $branch@$commit"
      echo "- **Summary:** $summary"
      echo "- **Next:** $next"
    } >> progress/SESSION_LOG.md
    echo "Logged to progress/SESSION_LOG.md. Update progress/TASKS.md, run scripts/check.sh, then commit (owner pushes)."
    ;;
  *)
    echo "usage: session.sh start | end \"summary\" \"next\"" >&2
    exit 1
    ;;
esac

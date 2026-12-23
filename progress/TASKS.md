# Task board (template)

Status words: TODO, IN PROGRESS (machine, date), BLOCKED (reason), DONE (date).

## T0: Template base
**DONE (2026-12-04)**
- [x] Flutter + Flame app with placeholder tokens (new_game / New Game / NewGame / newGame)
- [x] Harness: CLAUDE.md, AGENTS.md, progress/, scripts/, ADR-0001 (bloc + flame_bloc)
- [x] Pure Dart engine package packages/game_engine with tests
- [x] flutter-flame-games skill in .agents/skills (linked from .claude/skills)
- [x] scripts/create_game.sh: copy, rename, fresh progress, checks, first commit

## T1: Shared pieces to add (port from Tint Tangle when needed)
**TODO**
- [ ] Service interfaces + fakes: AdsService (test ids), AnalyticsService, persistence (BlobStore)
- [ ] Asset generator skeleton in tool/ (writePng art kit), golden test setup
- [ ] Release basics: signing config from key.properties, R8 keep rules (Room/WorkManager), privacy policy site/ + Pages workflow

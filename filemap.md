# filemap

- `CLAUDE.md` — commands and rules for agents; keep under 60 lines
- `filemap.md` — this index; update when adding or moving files
- `docs/SPEC.md` — game design and architecture; source of truth for behaviour
- `docs/PLAN.md` — ordered tasks, tiers, status checkboxes
- `docs/screenshots/` — screenshots attached to task reviews
- `.gitignore` — Godot ignores (`.godot/` cache etc.)
- `tools/godot.sh` — runs the Godot 4.7.2 console binary; use for every Godot command
- `.claude/agents/` — project agents: game-core, game-design, game-animation

## Project

- `project.godot` — engine settings (480×270 viewport, integer scale, Compatibility
  renderer, nearest filter, pixel snap, GDScript warnings), input map (SPEC 4.14)
- `main.tscn` — main scene: `Node2D` root with a centered scaffold label
- `*.gd.uid` — Godot UID sidecars next to every script; commit them, never hand-edit
- `.gdkeep` — empty placeholder keeping an otherwise empty folder in git; delete once
  the folder has real files

## Source

- `src/core/state/` — pure data state classes, serializable (empty)
- `src/core/commands/` — Command classes; the only way to change state (empty)
- `src/core/systems/` — pure game logic (survival, clock, crafting, combat, quests...) (empty)
- `src/core/worldgen/` — seed → WorldState (empty)
- `src/game/main.gd` — script on the main scene root (placeholder)
- `src/game/ui/` — UI scenes, theme and panel scripts (empty)
- `data/` — `.tres` content definitions (empty)
- `assets/placeholder/` — generated pixel art (do not hand-edit; regenerate) (empty)

## Tests and tools

- `tests/run_tests.gd` — headless runner (`extends SceneTree`): finds `tests/**/test_*.gd`,
  runs every `test_*` method on a fresh instance, `-- --filter=<substring>`, exit 1 on any
  failure, load/compile error or error logged during a test
- `tests/test_case.gd` — `TestCase` base class: assert helpers, `before_each`/`after_each`
- `tests/test_sanity.gd` — sample tests for the runner and asserts
- `tools/` — editor/headless tool scripts (art generator comes in task 3)

# filemap

- `CLAUDE.md` — commands and rules for agents; keep under 60 lines
- `filemap.md` — this index; update when adding or moving files
- `docs/SPEC.md` — game design and architecture; source of truth for behaviour
- `docs/PLAN.md` — ordered tasks, tiers, status checkboxes
- `.gitignore` — Godot ignores (`.godot/` cache etc.)
- `tools/godot.sh` — runs the Godot 4.7.2 console binary; use for every Godot command
- `.claude/agents/` — project agents: game-core, game-design, game-animation

Planned layout (created by task 1, see SPEC 5):

- `project.godot` — engine settings, input map, autoloads
- `src/core/state/` — pure data state classes, serializable
- `src/core/commands/` — Command classes; the only way to change state
- `src/core/systems/` — pure game logic (survival, clock, crafting, battle, quests...)
- `src/core/worldgen/` — seed → WorldState
- `src/game/` — scenes and view scripts (world, player, HUD, panels, battle screen)
- `data/` — `.tres` content definitions
- `assets/placeholder/` — generated pixel art (do not hand-edit; regenerate)
- `tests/` — headless test runner and `test_*.gd` files
- `tools/` — editor/headless tool scripts (art generator)

# CLAUDE.md

Godot 4.7.2 + statically typed GDScript, 2D, Compatibility renderer. Windows, Git Bash.

## Commands

Godot is not on PATH: always call it through `tools/godot.sh` (console binary).

- Run game: `tools/godot.sh --path .`
- Tests (headless): `tools/godot.sh --headless --path . -s tests/run_tests.gd` (exit 1 on failure);
  to run a subset, append `-- --filter=<substring>` (matches `path::method`). Needs the
  global class cache: on a fresh clone, or after adding/renaming a `class_name`, run the
  `--import` command below first.
- Import/check: `tools/godot.sh --headless --path . --import`, then
  `tools/godot.sh --headless --path . --quit` (no `ERROR` / `SCRIPT ERROR` lines)
- Build the Windows game: `tools/godot.sh --headless --path . --export-release Windows build/PatWorld.exe`.
  For a new release raise `config/version` in `project.godot` and both versions in `export_presets.cfg`, and
  add the version to `data/whats_new.json` (the "What's New" page; same words for the GitHub release);
  the GitHub release file must stay named `PatWorld.exe` (README.md links to it). Friend codes need
  one file in `extras/`, which is not in git: `docs/BUILD.md`
- Regenerate placeholder art: `tools/godot.sh --headless --path . -s tools/gen_placeholder_art.gd`

## Rules

- Game rules live only in `src/core/` (state, commands, systems, worldgen): no Node
  references there. Views in `src/game/` read state, listen to `GameServer` signals,
  and send commands. Never change state from a view.
- Every state change is a `Command` submitted to `GameServer`. Commands carry `player_id`
  (always 1 for now; multiplayer comes later).
- Every state class implements `to_dict()`/`from_dict()`; add new fields to both and to
  the save round-trip test.
- Randomness only through the seeded RNG service, one stream per system. Never
  `randi()`/`randf()` directly in `src/core/`.
- Content (items, recipes, enemies, skills, quests, crops, dialogue) is `.tres` data
  in `data/`, never hardcoded in scripts.
- Art comes from `assets/placeholder/` (generated; never hand-edit, regenerate). Sheet
  layout and sizes: "Asset conventions" in `docs/PLAN.md`.
- Static typing everywhere; no untyped `var` in `src/`. Treat GDScript warnings as errors.
- Agent ownership (`game-core`, `game-design`, `game-animation`): see `docs/PLAN.md`.

## Pointers

- Spec: `docs/SPEC.md` · Plan and task status: `docs/PLAN.md` · Navigation: `filemap.md`

# Plan

Approved 2026-12-14. Each task's brief points to sections of `docs/SPEC.md`.
Mark tasks `[x]` when accepted in review.

## Agents

| Agent | Owns |
|-------|------|
| `game-core` | Foundation and core mechanics: project setup, state, commands, systems, worldgen, entity simulation, combat rules, save/load, tests |
| `game-design` | Everything the player sees that isn't motion: placeholder pixel art, tilesets, UI theme, HUD, panels, menus, map look |
| `game-animation` | Everything that moves: sprite animation setup, entity interpolation, attack/hit/death effects, tweens, particles, screen shake, day/night transitions |
| `savvy-light` … `savvy-heavy` | Extra tiers when needed: Light for mechanical chores, Heavy for hard investigations. (Fable is not available on this account: it needs usage credits.) |

Ownership rule: `game-core` never writes view polish; `game-design` and `game-animation`
never change `src/core/`. If a view needs new state or a new event, the task says so and
`game-core` adds it first.

Every task ends with: headless tests pass (`tools/godot.sh --headless --path . -s tests/run_tests.gd`),
the project imports cleanly (`tools/godot.sh --headless --path . --import` then
`tools/godot.sh --headless --path . --quit`, no `ERROR` / `SCRIPT ERROR` lines),
and `filemap.md` is updated for added or moved files.

## Asset conventions (shared contract between design and animation)

- Tiles and items 16×16. Characters 16×16 in a 16×24 cell (head room). Large enemies 32×32.
- Character sheets: `assets/placeholder/chars/<id>.png`, rows = direction
  (0 down, 1 left, 2 right, 3 up), columns = frames grouped by action in this order:
  idle (2), walk (4), attack (3), hurt (1). Enemies that don't face directions use one row.
  Each sheet has a sidecar `<id>.json` describing cell size, rows and frame ranges per action.
- Enemy wind-up frames are the first attack frame held; the animation agent controls timing.
- Since 2.0 many sheets have other cells and actions (animals 32×32 with `eat`, babies and pets
  24×24, the dragon with aliases): read cell, anchor and actions from the sidecar, never assume them.
- `_over` sheets (`horse_saddled_over`) are drawn over the rider. `_big` effects are for large bodies.
- Portraits: 160×32, five 32×32 cells per NPC.
- `ui/map_markers.png` and `ui/shape_markers.png`: 11×11 cells in one row. A key that is in both
  gets its own shape with "Colour-blind markers" on (SPEC 11.9).
- The parts of the generator are in `tools/art/`, one file per theme.

## Phase 1: foundation

- [x] **1. Scaffold** · game-core · after: none
  Godot 4.7.2 project: `project.godot` (name "Survival RPG (working title)", Compatibility
  renderer, 480×270 viewport, stretch mode `viewport`, integer scale, window 1920×1080,
  nearest filter, pixel snap, input map from SPEC 4.14), folder layout from SPEC 5,
  `main.tscn` showing a label, headless test runner `tests/run_tests.gd`
  (extends `SceneTree`, finds `tests/**/test_*.gd`, runs every `test_*` method, prints
  pass/fail with file and method, exits 1 on any failure or script error) with a tiny
  assert helper and one sample test.
  Verify: runner exits 0; a deliberately failing test makes it exit 1 (then remove it).

- [x] **2. Core state, commands, GameServer, tick, clock, RNG** · game-core · after: 1
  SPEC 5 and 6 backbone: state classes (`WorldState`, `PlayerState` with inventory,
  `ClockState`, `EntityState` for enemies/NPCs/ground items/projectiles) with
  `to_dict()`/`from_dict()`; `Command` base with `validate`/`apply` returning `GameEvent`s;
  `GameServer` autoload with `submit(command)`, a fixed 20 Hz tick, and typed signals per
  event type; seeded RNG service with named streams; clock system (SPEC 4.3).
  Verify: tests for serialization round-trip of every state class, command reject
  paths, clock phases over a full day, RNG stream independence and determinism.

- [x] **3. Placeholder art generator** · game-design · after: 1 (parallel with 2)
  `tools/gen_placeholder_art.gd` (run headless) draws all MVP art per the asset
  conventions above: terrain per biome with variants and transitions, resource nodes,
  structures, item icons, player and enemy sheets with all action frames, 3 NPCs + trader,
  crops per stage, UI 9-slice frame, bar fills, a 5×7 pixel font as a bitmap font.
  One palette of ~24 colors at the top of the script. Commit the PNGs.
  Verify: script runs headless, prints a checklist of every file; contact sheet PNG
  `assets/placeholder/_contact_sheet.png` for review.

- [x] **4. UI theme** · game-design · after: 3
  A Godot `Theme` (`src/game/ui/theme.tres`) using the 9-slice frame, bitmap font and
  SPEC 8 palette: Panel, Label variations (default/muted/highlight/outlined, one font size), Button states, ProgressBar styles
  for health/hunger/stamina, tooltip. A `ui_gallery.tscn` scene showing every style.
  Verify: gallery scene screenshot.

## Phase 2: world and player

- [x] **5a. World generation (data)** · game-core · after: 2
  SPEC 4.2 in `src/core/worldgen/` (terrain, single landmass, resource nodes, three rare
  NPC dwellings, troll lair, spawn with safe radius, difficulty rings, walkability), plus
  a PNG preview tool.
  Verify: same seed → identical map; spawn rules; dwellings ≥60 tiles apart and
  reachable (flood fill); 256×256 in under 3 s; previews of two seeds.

- [x] **5b. World rendering** · game-design · after: 3, 5a
  `TileMapLayer` rendering of the generated map with the dual-grid terrain transitions,
  tile variants, water shimmer, resource node sprites with y-sorting.
  Verify: screenshots of two seeds at 1× in-game.

- [x] **6a. Movement, collision, survival (core)** · game-core · after: 5a
  Tile-grid collision, `MoveCommand` validation, survival system (SPEC 4.4), faint/respawn
  with item drops, interaction target.

- [x] **5c. Terrain polish** · game-design · after: 5b
  Art generator writes transparent lower areas in transition tiles (drop the keyed
  transparency hack), adds deep-over-shallow water and dirt-over-grass dual-grid sets,
  weights grass variants 2:2:1; renderer uses them.
  Verify: screenshots of coast with deep water and of dirt patches; tests pass.

- [x] **6b. Player view, camera, main game scene** · game-core · after: 5b, 6a
  Main game scene (world view from 5b + player), player controller: input → local
  prediction with `Collision.move_and_slide` at the 20 Hz tick, exactly one `MoveCommand`
  per tick, snap back on `position_corrected`, no sprint flag at 0 stamina; camera
  following with map limits; interaction target outline hook for the HUD.
  Verify: manual walk with sprint, collisions, no rubber-banding at 60 FPS.

- [x] **7. HUD and day/night look** · game-design · after: 4, 6b
  HUD per SPEC 4.13 and section 8 (stats, clock, quest tracker placeholder, hotbar,
  interaction prompt, target outline), night tint and light sources' look.
  Verify: screenshots at noon, dusk and night.
  - [x] 12v. Draw structures, floors, tilled soil, crops; placement ghost (view only).
  - [x] 7b. Light sources' look (campfire/torch/furnace glow cutting the night tint) from
    `WorldState.light_sources()`, plus structure rendering; after 12.

- [x] **8. Character animation and interpolation** · game-animation · after: 3, 6b
  Reusable `AnimatedCharacter` view: builds `SpriteFrames` from sheet + sidecar JSON,
  plays idle/walk/attack/hurt per direction from state, interpolates entity positions
  between 20 Hz ticks; smooth dusk/dawn transitions.
  Verify: player walks in 4 directions with correct frames; no jitter at 60 FPS.
  - [x] 8a. `AnimatedCharacter`, `InterpolatedBody`, anim preview, FPS bench.
  - [x] 8b. Integrate into the player view (replace the placeholder sprite; facing in step
    with the rendered position; walk/sprint/gather/use actions; faint fade).
  Dusk/dawn tint and light sources belong to task 7 (look) and 7b (lights, after 12).

## Phase 3: survival systems

- [x] **9. Items, inventory, gathering** · game-core · after: 6a
  `ItemDef` data for all MVP items, inventory ops, `GatherCommand` with tools and
  regrowth (SPEC 4.5), ground items and pickup.
  Verify: inventory and gather tests; manual gather of every node type.

- [x] **10. Inventory, hotbar and crafting panels** · game-design · after: 7, 9, 11
  Inventory + equipment panel, hotbar selection, crafting panel (SPEC 4.6), drag and drop.
  Verify: screenshots; manual move/split/craft.

- [x] **11. Crafting and stations** · game-core · after: 9
  `RecipeDef` data (~25 recipes), crafting system with station range (SPEC 4.6).
  Verify: crafting tests.

- [x] **12. Base building** · game-core · after: 11
  SPEC 4.7 rules plus a ghost preview view (green/red tint), doors, chests, bed sleep,
  campfire/torch lights.
  Verify: placement validation tests, sleep only at night; manual closed room.

- [x] **13. Farming** · game-core · after: 9
  SPEC 4.8 with `CropDef` data. Verify: crop growth tests over simulated days.

- [x] **14. World feedback animation** · game-animation · after: 8, 9, 12, 13
  Node shake and chips when gathering, item pickup pop and magnet, structure place puff,
  door open/close, crop growth pop, campfire flicker.
  Verify: short recorded or screenshot sequence of each.

## Phase 4: combat and progression

- [x] **15. Combat rules and enemies** · game-core · after: 6a, 9
  SPEC 4.9 in core: weapon swings with arcs, cooldowns and stamina, dodge with
  invulnerability, block, two skill slots, bow and arrow projectiles, damage and crits,
  knockback, enemy AI (wander, notice, chase, wind-up, attack, flee at low HP for some),
  spawn rules (biome, night, distance, never inside closed rooms), troll boss with two
  patterns, death, loot drops, `EnemyDef`/`SkillDef` data.
  Verify: tests for arc hit geometry, invulnerability windows, cooldowns, damage minimum,
  spawn rules, a scripted fight with fixed seed giving a fixed result.
  - [x] 15a. Player combat (attack/dodge/block/skills/bow), damage, enemies as damageable entities, loot/XP.
  - [x] 15b. Enemy AI (wander/notice/chase/wind-up/attack/flee), spawning rules, troll boss with two patterns.

- [x] **16. Combat feel** · game-animation · after: 8, 15
  Attack swing arcs and trails, enemy wind-up telegraphs, hit flash, knockback easing,
  floating damage numbers, screen shake, death poof, skill and dodge effects, arrows in flight.
  Verify: recorded sequence of a fight with each enemy kind.
  - [x] 16a. Player combat controls (aim, Shift tap/hold, block, skills, bow), prediction, enemy/projectile views, damage numbers, HP bars, shake.
  - [x] 16b. Enemy wind-up telegraphs, notice/flee markers, dawn crumble, boss bar and death, build preview (ghost/hammer) wired.

- [x] **17. Levels, stats, character panel, combat UI** · game-core then game-design · after: 15
  Core: XP curve to 20, stat points, skill unlocks, equipment stats (SPEC 4.10).
  Design: character panel, Q/R skill slots with cooldown overlay, enemy HP bars (section 8).
  Verify: level/stat tests; screenshots.
  - [x] 17a. Core: XP curve to 20, stat points, derived HP/stamina, skill unlock + auto-assign, equip/unequip, equipped weapon rule.
  - [x] 17b. Character panel (K), equip from the inventory, skill icons on Q/R, level-up toast and points hint.

## Phase 5: rare NPCs and quests

- [x] **18. NPCs, dialogue, quests, trading** · game-core · after: 5, 11, 15, 17
  SPEC 4.11: three NPC dwellings with NPCs, wandering trader schedule, map markers when
  found, data-driven dialogue, `QuestDef` objectives, quest tracking from events,
  rewards, trades. Content: Hermit chain (~6) and side quests.
  Verify: quest tests per objective type, trader appearance odds over 100 simulated days.

- [x] **19. Dialogue, quest log, map and trade UI; NPC idle animation** · game-design + game-animation · after: 18
  Dialogue box, quest log, world map panel with found-NPC markers, trade window (design);
  NPC idle and talk animation (animation).
  Verify: screenshots and manual talk/trade.

## Phase 6: persistence and finish

- [x] **20. Save/load** · game-core · after: 12, 13, 15, 17, 18
  SPEC 4.12. Verify: populated save round-trip test; manual save, quit, load.

- [x] **21. Main menu and pause menu** · game-design · after: 20
  SPEC 4.13 menus, new world with name and seed, settings (window mode, volume placeholder).

- [x] **22. Balance and integration pass** · savvy-medium · after: 21
  Playthrough against SPEC 7 with debug keys, tune numbers, list bugs.

## Phase 7: Pat World redesign (SPEC 9)

- [x] **23a. World art and palette** · game-design · after: 22
  New `PALETTE` (SPEC 9.1); terrain, nodes, structures, items, fx redrawn per SPEC 9.2.
  Verify: generator exit 0, contact sheet, worldgen/terrain tests, captures of
  hud_noon / npc_demo.
- [x] **23b. Big head characters and creatures** · game-design · after: 23a
  Every character and creature sheet redrawn (SPEC 9.2), same cells, rows, frames, anchors.
  Verify: generator, anim_preview capture, all tests.
- [x] **23c. Shadows, night colours, target brackets** · game-animation · after: 22 (parallel with 23a)
  View-drawn shadows, night tint and light colours, corner-bracket target (SPEC 9.2).
  Verify: tests, hud_night / light_night / combat_sandbox captures.
- [x] **23d. UI restyle, logo, rename to Pat World** · game-design · after: 23b
  UI art and theme, HUD, prompt, menus and logo per SPEC 9.3; project name "Pat World"
  with a one-time copy of saves and settings from the old user folder.
  Verify: tests, input checks, captures of HUD, panels and menus.

## Phase 8: update 2 (SPEC 10)

- [x] **24a. Art polish** · game-design · after: 23d
  Rocky ground without the honeycomb repeat, goblin side wind-up spear held in the hand,
  `UI_TRACK` readable against `UI_INK`.
  Verify: generator, forest_rocky / anim_preview / hud captures.
- [x] **24b. Light and ghost polish** · game-animation · after: 23d (parallel with 24a)
  Firelight edge no longer olive on grass; placement ghost readable at night.
  Verify: light_night, menu_main and a night build capture.
- [x] **25. Sound and music** · game-animation · after: 24b
  SPEC 10.1: generator, buses, AudioDirector, settings sliders.
  Verify: tests, automated signal checks on every file, soak run without errors.
- [x] **26a. Frozen North rules** · game-core · after: 23d (parallel with 24a, 24b)
  SPEC 10.2: worldgen version 2, snow, cold, nodes, enemies, lair list, items, recipes, crop.
  Verify: version 1 worlds hash unchanged, placement over 10 seeds, tests.
- [x] **26b. Frozen North art** · game-design · after: 24a, 26a
  SPEC 10.2 look: terrain, nodes, creatures, Ranger, cabin, cave, items, cold badge.
  Verify: generator, contact sheet, snow captures by day and night.
- [x] **26c. Ranger and quests** · game-core · after: 26a
  SPEC 10.2 story content, Hermit hint, Farmer pumpkin quest and seeds.
  Verify: story tests, bot run through the Ranger chain.
- [x] **27a. Co-op core and network** · savvy-heavy · after: 26c
  SPEC 10.3: session, snapshot, frames, hash and resync, host validation, multi-player rules.
  Verify: headless host + clients with latency and loss, malformed input tests.
- [x] **27b. Co-op views and menus** · game-design · after: 27a, 26b, 25
  Join / open screens, remote players, names, map markers, messages.
  Verify: two windowed instances on one machine, captures of both.
- [x] **28. Integration pass** · savvy-medium · after: all
  Full tests, soak, playthrough, old-world load check. Fix `story_preview.gd` staging (no open 5x5
  area near the Hermit on version 2 maps, so `story_input_check` fails since 26a). Make
  `test_enemy_ai_perf` robust against machine load (median instead of mean).

## Phase 9: update 3 (SPEC 11)

Tasks run in their own git worktrees and are merged by the orchestrator. Wave 1 tasks add
fields and files side by side; nobody reformats or reorders shared files.

- [x] **29. Friend codes** · savvy-heavy · SPEC 11.1: NetLink, SocketLink, tunnel, screens.
- [x] **30. Auto-update** · savvy-careful · SPEC 11.2.
- [x] **31. Animals, pets, riding, fishing** · game-core · SPEC 11.3 rules, 11.4 saplings and stumps.
- [x] **32. Building** · game-core · SPEC 11.5 rules: BuildCommand, health, traps, stations, roofs.
- [x] **33. Ember Wastes and status effects** · game-core · SPEC 11.6 rules, 11.7 status effects.
- [x] **34. NPC life** · game-core · SPEC 11.8 rules and content.
- [x] **35. Settings and controls** · game-design · SPEC 11.9, 11.10.
- [x] **36. Art, part 1** · game-design · every new item, structure, animal, portrait.
- [x] **37. Things that happen** · game-core · after 32, 33 · SPEC 11.7: weather, blood moon, meteors,
  elites, weapons, potions, skills, difficulty.
- [x] **38. Art, part 2** · game-design · after 36 · Ember Wastes, enemies, dragon, effects.
- [x] **39a. Animal views** · game-animation · after 31, 36 · animals, pets, riding, fishing, stumps, saplings.
- [x] **39b. Building views and menu** · game-design · after 32, 36 · build menu, build mode, roofs, damage, working pieces.
- [x] **40. New screens** · game-design · after 31, 34, 36 · talk window, hearts, gifts, jobs, remark bubbles, emotes, buffs, hints, ping.
- [x] **41a. Views: weapons, potions, skills** · game-animation · after 37, 38.
- [x] **41b. Views: wastes, dragon, status effects** · game-animation · after 38.
- [x] **41c. Views: weather, blood moon, meteors, elites, streak** · game-animation · after 37, 38.
- [x] **42. Sound, part 2** · game-animation · after 37.
- [x] **43. Integration** · savvy-heavy · after all (no extra work for worlds from before 2.0: the user does not need them): co-op, soak, balance bot, performance.
- [x] **44. The dragon comes back** · orchestrator · 5 days after it was beaten (`EnemyDef.returns_after_days`), wish of the user.
- [x] **45. Version 2.1** · orchestrator · program icon, new title scene and main screen, "What's New" (`data/whats_new.json`), soft lights.
- [x] **46. The map screen** · orchestrator · markers stay in place, woods and hills instead of dots, zoom and drag (`MapView`, `MapGlyphs`, `map_ground.gdshader`).

## Later

- Task 22 tuning: XP curve factor 5→10, hunger empties in 1 day (was 1.5), troll 800 HP / strength 30 / shorter cooldowns. Bot playthrough: troll and Hermit chain done day 3, harvest day 5.
- Art generator: a broken helper module (canvas, art_file, art_module, font) can still hang it.
- Loading takes ~300 ms, almost all regenerating the map from the seed; cache the map if it matters.

- (now task 27) Online co-op: host runs `GameServer`, clients send commands. Limit MoveCommands to one
  per player per tick and scale the step limit by ticks since the last accepted move.
- Real art and audio, more biomes, caves, enemies that break walls.

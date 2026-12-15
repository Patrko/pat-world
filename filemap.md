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
- `main.tscn` — main game scene: root `Node2D` with `src/game/main.gd` (views built in code)
- `*.gd.uid` — Godot UID sidecars next to every script; commit them, never hand-edit
- `.gdkeep` — empty placeholder keeping an otherwise empty folder in git; delete once
  the folder has real files

## Source

- `src/core/simulation.gd` — `Simulation`: owns GameState, queues commands, `step()` = commands → systems → tick++; register systems here
- `src/core/rng_service.gd` — `RngService`: named seeded RNG streams (FNV-1a 64), serializable
- `src/core/state/serial_util.gd` — `SerialUtil`: JSON-safe encode/decode (vectors, "x,y" keys, ints, 64-bit hex)
- `src/core/state/game_state.gd` — `GameState`: root aggregate (world, players, entities, clock, rng, tick), save `VERSION`
- `src/core/state/world_state.gd` — `WorldState`: seed, size, tile overrides, `node_state` (hits/depleted/regrow) + node helpers, structures (`make_structure_entry`, `structure_at`, `structures_near`, `structure_blocks`, `container_at`, `light_sources`), floors layer, `removed_nodes` (use `node_id_at`, not `map.node_at`), typed crops, `tilled_idle_days`, `farm_day`; cached `map` (not saved) + `regenerate_map()`
- `src/core/state/player_state.gd` — `PlayerState`: position, stats, inventory, hotbar, equipment
- `src/core/state/inventory.gd` — `Inventory`: SIZE (24) for players (first 8 = hotbar), any count for containers, null = empty; add/remove/count_of/has/move/split/take
- `src/core/state/item_stack.gd` — `ItemStack`: item_id + count + optional `data` (stacks with data never merge)
- `src/core/state/entity_state.gd` — `EntityState`: enemies, NPCs, ground items, projectiles
- `src/core/state/clock_state.gd` — `ClockState`: tick_in_day (0 = 05:00) + day; hour/minute/phase/daylight
- `src/core/commands/command.gd` — `Command` base: validate (→ reason string) / apply / optional on_rejected (extra events) / type_name / to_dict
- `src/core/commands/command_registry.gd` — `CommandRegistry`: type name → script; register new commands here
- `src/core/commands/game_event.gd` — `GameEvent`: type, data, player_id (0 = global)
- `src/core/commands/select_hotbar_command.gd` — `SelectHotbarCommand`: select hotbar slot 0..7
- `src/core/commands/gather_command.gd` — `GatherCommand(tile)`: reach, cooldown, stamina, tool tier; hits, drops (stream `gather`), overflow to ground, depletion
- `src/core/commands/use_item_command.gd` — `UseItemCommand(slot)`: eat/heal one item, capped
- `src/core/commands/move_item_command.gd` — `MoveItemCommand(from, to)`: move/merge/swap
- `src/core/commands/split_stack_command.gd` — `SplitStackCommand(slot, count)`: split into the first empty slot
- `src/core/commands/drop_item_command.gd` — `DropItemCommand(slot, count)`: ground item in front, 1 s pickup delay for the dropper
- `src/core/commands/{place_structure,remove_structure}_command.gd` — place held placeable (removes a fully depleted node for good) / pick up with hammer (object, else floor; chest contents drop)
- `src/core/commands/interact_command.gd` — `InteractCommand(tile)`: door toggle, chest open, bed sleep
- `src/core/commands/container_move_command.gd` — `ContainerMoveCommand`: move/merge/swap between player inventory and a chest in range
- `src/core/commands/craft_command.gd` — `CraftCommand(recipe_id, times)`: atomic craft; `item_crafted`
- `src/core/commands/{till,plant,water,harvest}_command.gd` — farming: hoe → tilled soil, seed → crop, watering can water/refill, harvest mature crop
- `src/core/commands/move_command.gd` — `MoveCommand`: client's per-tick feet position + facing + sprint; validates speed (`max_step`), cardinal facing, stamina, collision; on rejection emits `position_corrected`
- `src/core/systems/system.gd` — `System` base: `tick(state) -> Array[GameEvent]`
- `src/core/systems/clock_system.gd` — `ClockSystem`: advances clock, emits phase_changed / day_started
- `src/core/systems/survival_system.gd` — `SurvivalSystem`: hunger/starvation/HP regen/stamina, `spend_stamina()`, faint → drop ~half the stacks as ground items → respawn after 60 ticks; tuning constants at top
- `src/core/systems/gathering.gd` — `Gathering`: held tool, effective tier, hits needed, reach, drop rolls; tuning constants
- `src/core/systems/ground_items.gd` — `GroundItems`: ground item data keys, `spawn()`, pickup radius/delay/despawn constants
- `src/core/systems/cooldown_system.gd` — `CooldownSystem`: counts down `action_cooldown_ticks`
- `src/core/systems/regrow_system.gd` — `RegrowSystem`: regrows depleted nodes; postpones while a body stands on a blocking node's tile
- `src/core/systems/pickup_system.gd` — `PickupSystem`: ground item pickup (12 px, partial) and despawn (6000 ticks)
- `src/core/data/item_def.gd` — `ItemDef` Resource: item fields (category, tool kind/tier, weapon stats, food/heal, placeable, equip slot), `validate()`
- `src/core/data/node_def.gd` — `NodeDef` Resource: node rules (blocking, biomes, tool/min tier, base hits, drops with optional chance, depleted_to, regrow_days)
- `src/core/data/content_db.gd` — `ContentDB`: loads + validates data/items, nodes, recipes, crops, structures once; `item()`, `node()`, `recipe()`, `crop()`, `crop_for_seed()`, `structure()`; `load_from()` for fixtures
- `src/core/data/structure_def.gd` — `StructureDef`: id, item_id, blocks, layer (floor/object), connect_group, light_radius_tiles, container_slots, interact (door/chest/bed), station
- `src/core/data/recipe_def.gd` — `RecipeDef`: inputs {item_id: count}, output + count, station (hand/workbench/campfire/furnace), unlocked
- `src/core/data/crop_def.gd` — `CropDef`: seed item, stages, days_per_stage, harvest drops, reharvest_to_stage, seed_return_chance
- `src/core/systems/building.gd` — `Building`: placement rules (`place_check`, also for the ghost preview), hammer check, container range (48 px), `give_or_drop`
- `src/core/systems/sleep.gd` — `Sleep`: bed rules (dusk/night, no enemy within 10 tiles), spawn point next to the bed, clock skip to 06:00 with events once
- `src/core/systems/enclosure.gd` — `Enclosure.is_enclosed(state, tile)`: 4-neighbour flood fill over walkable tiles, gives up at 512 → false
- `src/core/systems/crafting.gd` — `Crafting`: station range (48 px), missing inputs, outputs-fit, `check()`, `available()` for the crafting panel
- `src/core/systems/farming.gd` — `Farming`: farming action checks, watering-can uses, water detection, `roll_harvest` (stream `farm`)
- `src/core/systems/farming_system.gd` — `FarmingSystem`: once per day (via `WorldState.farm_day`): watered crops grow, soil dries, idle tilled soil reverts after 3 days
- `src/core/systems/held_item_actions.gd` — `HeldItemActions.command_for(state, player_id, tile)`: command for held item + target (incl. place/remove); `interact_for()` for E; extension points for placing and attacking
- `src/core/systems/collision.gd` — `Collision`: pure tile-grid collision, `PLAYER_BOX` 10×6 feet box, `move_and_slide` (x then y), `is_tile_under_body`; shared by server and client prediction
- `src/core/systems/interaction.gd` — `Interaction`: `target(state, player_id)` → `{tile, kind: structure/crop (+stage)/node/dwelling/none, id}` in front of the feet
- `src/core/worldgen/terrain.gd` — `Terrain`: terrain ids (deep/shallow water, sand, grass, forest, dirt, rocky), is_water/is_land helpers; override-only `TILLED_DRY`/`TILLED_WET` (`COUNT` = generated ids, `ALL_COUNT` = all)
- `src/core/worldgen/node_types.gd` — `NodeTypes`: node id constants + blocks_movement/biomes read from ContentDB
- `src/core/worldgen/world_map.gd` — `WorldMap`: generated base layer (terrain bytes, nodes, dwellings, lair, spawn, rings), walkability, tile↔world; not serialized
- `src/core/worldgen/world_gen.gd` — `WorldGen.generate(seed, w, h)`: island → land mass → spawn → rings → nodes → dwellings → lair; retries; tuning constants at top
- `src/game/main.gd` — game scene root: WorldView + node visuals (node_depleted/regrown, node_state on load), PlayerController, PlayerView and GroundItemsView in entities_root, Camera2D (whole pixels, map limits, no smoothing), TargetOutline, DebugOverlay
- `src/game/world/world_view.tscn`, `world_view.gd` — `WorldView`: draws a WorldMap (ground, 6 dual-grid transition TileMapLayers: deep, sand, grass, dirt, forest, rocky; ground overrides; y-sorted `Entities` with nodes, dwellings, lair; add character views to `entities_root`); `set_node_visual`, `set_ground_tile`
- `src/game/world/terrain_tiles.gd` — `TerrainTiles`: terrain TileSet built in code from terrain.png/json (water and deep-edge animation, variants weighted by `variant_weights`, picked by stable hash)
- `src/game/world/dual_grid.gd` — `DualGrid`: pure dual-grid layout (material tree rooted at shallow water, tile codes, corner masks, display cells per layer, interior tiles)
- `src/game/world/world_viewer.tscn`, `world_viewer.gd` — dev viewer: `-- --seed=N`, WASD pan, Z zoom 1×/¼×, `--bench`, `--shots=...` (spawn, coast, deep_coast, dirt, forest_rocky, …)
- `src/game/anim/animated_character.tscn` + `.gd` — `AnimatedCharacter`: character sheet view (SpriteFrames from `chars/<id>.png` + sidecar, cached per id), origin = feet; `set_facing`/`set_moving(speed_scale)`/`play_action`/`hold_windup`/`flash`/`set_faded`/`stop_action`; signal `action_finished`
- `src/game/anim/flash.gdshader` — hit-flash shader (`flash_color`, alpha = strength), set only while flashing
- `src/game/anim/interpolated_body.gd` — `InterpolatedBody`: smooth whole-pixel motion between 20 Hz ticks (`push_position(p, tick)`, `snap(p)`)
- `src/game/anim/character_motion.gd` — `CharacterMotion`: pure view decisions (moving/walk rate from the drawn step, facing, facing toward a tile, faint fade)
- `src/game/anim/anim_preview.tscn` + `.gd` — dev preview of every sheet cycling idle/walk/wind-up/attack/hurt (screenshot target)
- `src/game/autoload/game_server.gd` — `GameServer` autoload: 20 Hz loop, `submit`, read-only `state`, event signals (hotbar, phase, day, rejected, position_corrected, fainted, respawned, starving, node_hit/depleted/regrown, items_gained, gather_failed, item_used, inventory_changed, item_crafted, farming events, structure_placed/removed, door_toggled, chest_opened, slept); `pre_step` signal + `tick_fraction()` for client prediction/interpolation; auto-starts seed 1 until the main menu exists
- `src/game/player/player_controller.gd` — `PlayerController`: input → one predicted MoveCommand per `GameServer.pre_step`, snap on position_corrected/player_respawned, `render_position()`/`render_position_at(f)` interpolated by `tick_fraction()` (InterpolatedBody rounding); temporary E gather, attack → UseItem, hotbar keys/wheel
- `src/game/player/player_view.gd` — `PlayerView`: Node2D at the interpolated feet (sort point) in entities_root; `Visual` = AnimatedCharacter `player`: walk/idle + facing from the drawn step, gather swing, item use (if the sheet has it), faint hurt + fade, `play_hurt()`
- `src/game/hud/hud.tscn`, `hud.gd` — `Hud` CanvasLayer (layer 5, `Hud.create()`): stats, clock, quest tracker (`set_quest()`), hotbar + Q/R, interaction prompt, fainted message
- `src/game/hud/hud_model.gd` — `HudModel`: pure HUD helpers (clock text in 10-minute steps, sun/moon, interaction verbs, hotbar binding, objective counts, prompt placement)
- `src/game/hud/{stats_panel,clock_panel,quest_tracker,hotbar,skill_slot,interaction_prompt,hud_message}.gd` — HUD components built in code (`SkillSlot.set_cooldown(fraction)` radial sweep)
- `src/game/lighting/night_tint.gd` — `NightTint` CanvasModulate: smooth clock-driven world tint (`color_at(tick)`); PointLight2D lights add on top (7b)
- `src/game/items/ground_items_view.gd` — `GroundItemsView`: y-sorted icons for ground_item entities, diffed once per tick, 1 px bob
- `src/game/debug/target_outline.gd` — `TargetOutline`: dashed gold outline of the interaction target tile (unshaded: ignores tint and lights)
- `src/game/debug/debug_overlay.gd` — `DebugOverlay`: F3 debug text (off by default)
- `src/game/dev/player_motion_check.tscn` + `.gd` — windowed check of the player's drawn motion (even steps, camera, facing/walk timing, gather swing) at any `--max-fps`; `-- --shots` saves `task8b_gather`
- `src/game/dev/player_walk_demo.tscn` + `.gd` — capture target: player walks a square in the game scene
- `src/game/dev/dev_paths.gd` — `DevPaths`: BFS paths, open-area test and steering for scripted dev walks
- `src/game/dev/hud_preview.gd` + `hud_{noon,dusk,night}.tscn` — dev scenes for the task 7 screenshots (stage clock/player/hotbar, then main.tscn)
- `src/game/dev/smoke_play.tscn` + `.gd` — scripted windowed play test (walk/sprint/chop), counts corrections/rejections, FPS, screenshots `docs/screenshots/task6b_*`
- `src/game/ui/theme.tres` — project Theme (`gui/theme/custom`): 5×7 font size 8, panel 9-slice, Button states, LabelMuted/LabelHighlight/LabelTitle/LabelOutlined, HealthBar/HungerBar/StaminaBar (set `show_percentage=false` on nodes), Tooltip, LineEdit, scrollbars, `InsetPanel` (wrap ItemList/ScrollContainer in it), `SmallPanel` (one-line text panels)
- `src/game/ui/ui_assets.gd` — `UiAssets`: static UI art loader; `item_icon(key)` → cached AtlasTexture from items.png/items.json
- `src/game/ui/item_slot.tscn`, `item_slot.gd` — `ItemSlot`: 18×18 slot (frame, icon, outlined count for 2+); `set_item(key, count)`, `clear()`, `selected`
- `src/game/ui/ui_gallery.tscn`, `ui_gallery.gd` — 480×270 gallery of every theme style and the HUD components (screenshot target)
- `data/items/` — `ItemDef` .tres, one per item (id = file name)
- `data/nodes/` — `NodeDef` .tres, one per resource node
- `data/structures/` — `StructureDef` .tres (wall, fence, floor, door, chest, workbench, campfire, furnace, bed, torch)
- `data/recipes/` — `RecipeDef` .tres (id = output item id)
- `data/crops/` — `CropDef` .tres (wheat, carrot, berry_bush)
- `assets/placeholder/` — generated placeholder art (never hand-edit; rerun the generator); `manifest.json` lists every file with size, frames and purpose; `_contact_sheet.png` previews everything
- `assets/placeholder/terrain/` — `terrain.png` atlas + `terrain.json`; row 0 base tiles, rows 1–5 dual-grid transition sets, rows 6–7 animated `deep_over_shallow` (one row per frame); lower-material areas transparent (mask TL=1 TR=2 BL=4 BR=8)
- `assets/placeholder/nodes/`, `crops/` — resource nodes (trees 16×32), crop growth strips (4 stages)
- `assets/placeholder/structures/` — walls/fences as 16-mask strips (N=1 E=2 S=4 W=8), placeables, troll lair, NPC dwellings (48×48, footprint in manifest)
- `assets/placeholder/items/` — `items.png` icon atlas + `items.json` (name → cell)
- `assets/placeholder/chars/` — character/enemy sheets + `<id>.json` sidecars (cell, rows, actions, anchor)
- `assets/placeholder/fx/` — projectiles (8 dirs: E, SE, S, SW, W, NW, N, NE), effect strips, 2×2 particle chips
- `assets/placeholder/ui/` — panel 9-slice + `button_hover`/`panel_inset`/`button_disabled`/`focus_ring` variants, slots, bars, 8×8 icons, cooldown overlay, `font_5x7.fnt` pixel FontFile (1 px outline in the red channel; `outline_size` ≥ 1 draws it)

## Tests and tools

- `tests/run_tests.gd` — headless runner (`extends SceneTree`): finds `tests/**/test_*.gd`,
  runs every `test_*` method on a fresh instance, `-- --filter=<substring>`, exit 1 on any
  failure, load/compile error or error logged during a test
- `tests/test_case.gd` — `TestCase` base class: assert helpers, `before_each`/`after_each`
- `tests/test_sanity.gd` — sample tests for the runner and asserts
- `tests/core/` — tests for state serialization, RNG, clock, commands, simulation determinism, collision, MoveCommand, survival/fainting, interaction target
- `tests/core/data/test_content_db.gd` — ContentDB loading/validation with broken fixtures
- `tests/core/test_{inventory,gathering,regrowth,ground_items,item_commands}.gd` — task 9 rules
- `tests/core/test_base_building.gd`, `test_sleep.gd` — task 12 rules
- `tests/core/test_{crafting,farming,held_item_actions}.gd` — tasks 11 and 13 rules
- `tests/core/worldgen/test_worldgen_unchanged.gd` — seeds 1 and 42 hash as before the data migration
- `tests/fixtures/content/` — broken ContentDB fixtures
- `tests/core/map_fixture.gd` — `MapFixture`: small hand-made maps for movement/survival/interaction tests
- `tests/core/worldgen/` — worldgen determinism, placement rules over 10 seeds, performance, map regenerated on restore
- `tools/worldgen_preview.gd` — `-s tools/worldgen_preview.gd -- --seed=N [--out=path.png]`: 1 px/tile PNG of a world + stats
- `tests/game/test_dual_grid.gd`, `test_terrain_tiles.gd` — dual-grid layout rules; terrain TileSet build
- `tests/game/test_interpolation.gd` / `test_animated_character.gd` / `test_character_motion.gd` / `test_player_view.gd` — InterpolatedBody, AnimatedCharacter, player view logic
- `tests/game/test_hud_model.gd`, `test_night_tint.gd` — HUD helpers and tint curve
- `tests/game/test_game_server_step.gd` — GameServer `pre_step`/`tick_fraction()`, PlayerController facing rule
- `tests/game/test_game_server.gd` — GameServer fixed step, catch-up cap, signal dispatch
- `tools/capture_scene.gd` — windowed screenshot tool: `tools/godot.sh --path . -s tools/capture_scene.gd -- --scene=res://… --out=docs/screenshots/x.png` (saves 480×270 + `_3x`); headless cannot render; optional `--delay=<s>`, `--frames=<n>` (saves `<out>_<i>.png`), `--interval=<s>`; add `--fixed-fps 60` for exact spacing
- `tools/anim_bench.gd` — windowed FPS benchmark: 100 AnimatedCharacters in InterpolatedBodies
- `tools/gen_placeholder_art.gd` — placeholder art generator (palette constant at top); deterministic; exit 1 on any save/script error
- `tools/art/canvas.gd` — `Canvas`: pixel drawing helpers (shapes, lit ball, bevel, outline, rotate/flip, hash noise, Bayer dither)
- `tools/art/art_module.gd`, `art_file.gd` — generator base class (palette, ramps, packing) and one output file
- `tools/art/font_5x7.gd` — glyph table and metrics of the 5×7 pixel font
- `tools/art/{terrain,nodes,structures,items,characters,creatures,fx,ui}.gd` — one generator module per asset group

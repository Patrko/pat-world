extends TestCase
## Task 20: save file format (SaveFormat, SaveMigrations, SaveSanitizer). The key test:
## a populated game saved, loaded into a fresh GameState and stepped 2000 ticks next
## to the original with the same command script gives identical states and event logs.

const CONTINUE_TICKS: int = 2000
const CHECK_EVERY: int = 250
const _DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]


func _info(world_name: String = "Test World") -> SaveInfo:
	var info: SaveInfo = SaveInfo.new()
	info.world_name = world_name
	info.created_unix = 1765000000
	info.saved_unix = 1765003600
	return info


## Canonical text of a state (sorted keys) for comparing two states.
static func _state_text(state: GameState) -> String:
	return JSON.stringify(state.to_dict(), "", true, true)


## The command script of tick `i`, computed from `sim`'s own state: a walk in a square
## (sprinting on some stretches, a too-long step now and then), swings at the nearest
## enemy, a gather swing, hotbar changes and eating.
static func _commands_for(sim: Simulation, i: int) -> Array[Command]:
	var out: Array[Command] = []
	var player: PlayerState = sim.state.players[1]
	@warning_ignore("integer_division")
	var facing: Vector2i = _DIRECTIONS[(i / 60) % _DIRECTIONS.size()]
	@warning_ignore("integer_division")
	var sprinting: bool = (i / 150) % 2 == 1 and player.stamina > 10.0
	var step: float = MoveCommand.speed(sprinting) / ClockState.TICKS_PER_SECOND
	if i % 113 == 0:
		step *= 4.0
	var target: Vector2 = Collision.move_and_slide(sim.state, player.position, Vector2(facing) * step,
			Collision.PLAYER_BOX)
	out.append(MoveCommand.new(target, facing, sprinting))
	if i % 15 == 7:
		var aim: Vector2 = Vector2(facing)
		var center: Vector2 = Interaction.feet_center(player.position)
		var best: float = INF
		for enemy: EntityState in Enemies.living(sim.state):
			var d: float = Enemies.body_center(enemy).distance_to(center)
			if d < best and d > 0.0:
				best = d
				aim = (Enemies.body_center(enemy) - center).normalized()
		out.append(AttackCommand.new(aim))
	if i % 50 == 21:
		out.append(GatherCommand.new(WorldMap.world_to_tile(Interaction.feet_center(player.position)) + facing))
	if i % 211 == 0:
		out.append(SelectHotbarCommand.new(i % Inventory.HOTBAR_SIZE))
	if i % 400 == 333:
		for slot: int in Inventory.SIZE:
			var stack: ItemStack = player.inventory.get_slot(slot)
			if stack != null and stack.item_id == &"berries":
				out.append(UseItemCommand.new(slot))
				break
	return out


## Steps `sim` `ticks` times with the script; returns [event log, state text every
## CHECK_EVERY ticks].
static func _run(sim: Simulation, ticks: int) -> Array:
	var events_log: Array[String] = []
	var checkpoints: Array[String] = []
	for i: int in ticks:
		for cmd: Command in _commands_for(sim, i):
			sim.submit(cmd)
		for e: GameEvent in sim.step():
			events_log.append("%d %s %d %s" % [sim.state.tick, e.type, e.player_id, var_to_str(e.data)])
		if (i + 1) % CHECK_EVERY == 0:
			checkpoints.append(_state_text(sim.state))
	return [events_log, checkpoints]


static func _count(events_log: Array[String], type: String) -> int:
	var n: int = 0
	for line: String in events_log:
		if line.split(" ")[1] == type:
			n += 1
	return n


func test_populated_game_continues_identically_after_load() -> void:
	var fixture: SaveFixture = SaveFixture.new()
	assert_eq(fixture.problems, [] as Array[String], "populated game set up")
	var a: Simulation = fixture.sim
	var original: GameState = a.state
	# What the save holds.
	assert_true(original.world.structures.size() >= 8, "structures placed")
	assert_true(original.world.floors.size() >= 1, "floor placed")
	assert_true(original.world.is_door_open(fixture.door_tile), "door open")
	assert_true(original.world.container_at(fixture.chest_tile).count_of(&"wood") == 12, "chest contents")
	assert_eq(original.world.crops.size(), 2, "two crops")
	assert_true(original.world.tile_overrides.size() >= 3, "tilled soil")
	assert_false(original.world.node_state.is_empty(), "a chopped tree")
	var kinds: Dictionary = {}
	var windup: bool = false
	for entity: EntityState in original.entities.values():
		kinds[entity.kind] = int(kinds.get(entity.kind, 0)) + 1
		if entity.kind == EntityState.KIND_ENEMY and EnemyAI.state_of(entity) == EnemyAI.STATE_WINDUP:
			windup = true
	assert_true(kinds.get(EntityState.KIND_GROUND_ITEM, 0) >= 1, "ground items")
	assert_true(kinds.get(EntityState.KIND_ENEMY, 0) >= 2, "enemies")
	assert_eq(kinds.get(EntityState.KIND_NPC, 0), 7, "six dwelling NPCs and the trader")
	assert_true(windup, "an enemy is winding up")
	var p: PlayerState = original.players[1]
	assert_false(p.quests.active.is_empty(), "quests active")
	assert_false(p.quests.completed.is_empty(), "quests done")
	assert_eq(p.found_npcs.size(), 2, "NPCs found")
	assert_true(p.xp > 0 or p.level > 1, "XP from kills")

	var text: String = SaveFormat.encode(original, _info())
	var result: SaveFormat.LoadResult = SaveFormat.decode(text)
	if not assert_true(result.ok(), "loads: %s" % result.error):
		return
	assert_eq(result.warnings.size(), 0, "no content dropped")
	assert_eq(result.info.world_name, "Test World")
	assert_eq(result.info.played_ticks, original.tick, "play time")
	assert_true(result.state != original, "a fresh state")
	assert_eq(_state_text(result.state), _state_text(original), "identical right after loading")
	var b: Simulation = Simulation.new(result.state)

	var run_a: Array = _run(a, CONTINUE_TICKS)
	var run_b: Array = _run(b, CONTINUE_TICKS)
	var log_a: Array[String] = run_a[0]
	var log_b: Array[String] = run_b[0]
	var checks_a: Array[String] = run_a[1]
	var checks_b: Array[String] = run_b[1]
	for i: int in checks_a.size():
		if not assert_eq(checks_b[i].md5_text(), checks_a[i].md5_text(),
				"state hash after %d ticks" % ((i + 1) * CHECK_EVERY)):
			break
	assert_eq(log_b.size(), log_a.size(), "event count")
	for i: int in mini(log_a.size(), log_b.size()):
		if not assert_eq(log_b[i], log_a[i], "event %d" % i):
			break
	print("    continuation: %d events; day_started %d, attack_swung %d, enemy_hit %d, enemy_killed %d, enemy_attacked %d, player_hit %d, enemy_spawned %d, enemy_despawned %d, crop_grew %d, trader_left %d, position_corrected %d"
			% [log_a.size(), _count(log_a, "day_started"), _count(log_a, "attack_swung"), _count(log_a, "enemy_hit"),
			_count(log_a, "enemy_killed"), _count(log_a, "enemy_attacked"), _count(log_a, "player_hit"),
			_count(log_a, "enemy_spawned"), _count(log_a, "enemy_despawned"), _count(log_a, "crop_grew"),
			_count(log_a, "trader_left"), _count(log_a, "position_corrected")])
	# The continuation exercised the interesting parts.
	assert_eq(original.clock.day, 2, "crossed dawn into day 2")
	assert_true(_count(log_a, "day_started") == 1, "day started once")
	assert_true(_count(log_a, "attack_swung") > 0, "the player fought")
	assert_true(_count(log_a, "enemy_attacked") > 0, "enemies attacked")
	assert_true(_count(log_a, "position_corrected") > 0, "some moves were rejected")


func test_v1_shaped_save_loads() -> void:
	var sim: Simulation = Simulation.new_game(7)
	sim.state.world.gen_version = WorldGen.VERSION_ORIGINAL
	for i: int in 30:
		sim.step()
	var error: Array[String] = []
	var v1: Dictionary = SaveFormat.parse(JSON.stringify(SerialUtil.json_safe(sim.state.to_dict()), "", false, true), error)
	v1["version"] = 1
	(v1["world"] as Dictionary).erase("gen_version")
	(v1["world"] as Dictionary).erase("defeated_bosses")
	for key: String in ["seed", "world_name", "created", "saved", "played_ticks"]:
		v1.erase(key)
	var migrated: Dictionary = SaveMigrations.migrate(v1)
	assert_eq(migrated["version"], GameState.VERSION, "migrated to the current version")
	assert_eq(migrated["seed"], SerialUtil.int64_to_hex(7), "seed from the world")
	assert_eq(migrated["played_ticks"], 30, "play time from the tick counter")
	assert_eq(v1["version"], 1, "input not changed")
	var result: SaveFormat.LoadResult = SaveFormat.from_dict(v1)
	if not assert_true(result.ok(), result.error):
		return
	assert_eq(result.info.world_name, "", "a v1 save has no name")
	assert_eq(result.info.played_ticks, 30)
	assert_eq(_state_text(result.state), _state_text(sim.state), "same state as saved")
	assert_not_null(GameState.from_dict(v1), "GameState.from_dict migrates too")
	var summary: Dictionary = SaveFormat.summary(v1)
	assert_eq([summary["seed"], summary["day"], summary["played_ticks"], summary["error"]], [7, 1, 30, ""])


## A real save file written by the last release before world generation had versions (save
## format 2).
func _load_v2(file_name: String) -> SaveFormat.LoadResult:
	var text: String = FileAccess.get_file_as_string("res://tests/fixtures/saves/%s.json" % file_name)
	var error: Array[String] = []
	assert_eq(SerialUtil.to_int(SaveFormat.parse(text, error).get("version"), 0), 2, "%s is a format 2 save" % file_name)
	return SaveFormat.decode(text)


## Lets player 1 of `state` walk up to the troll lair for `ticks` ticks.
func _visit_troll_lair(state: GameState, ticks: int = 5) -> void:
	var entrance: Vector2i = WorldMap.entrance_tile(state.world.map.lair_rect(WorldGen.LAIR_TROLL))
	state.world.enemy_spawning = false
	state.players[1].position = LairBoss.feet_on_tile(entrance + Vector2i(0, 5), Collision.PLAYER_BOX)
	var sim: Simulation = Simulation.new(state)
	for i: int in ticks:
		sim.step()


func test_real_v2_save_keeps_its_world_and_dead_troll() -> void:
	var result: SaveFormat.LoadResult = _load_v2("v2_seed42_troll_dead")
	if not assert_true(result.ok(), result.error):
		return
	var state: GameState = result.state
	assert_eq(result.info.world_name, "Old World")
	assert_eq(state.world.gen_version, WorldGen.VERSION_ORIGINAL)
	var old_map: WorldMap = WorldGen.generate(42, 256, 256, WorldGen.VERSION_ORIGINAL)
	assert_true(state.world.map.terrain == old_map.terrain and state.world.map.nodes == old_map.nodes, "the same map")
	assert_eq(state.world.map.dwellings, old_map.dwellings)
	assert_eq(state.world.map.lairs.keys(), [WorldGen.LAIR_TROLL], "only the troll's lair")
	assert_false(state.world.structures.is_empty() or state.world.crops.is_empty(), "the base is still there")
	assert_eq(state.world.defeated_bosses, {&"forest_troll": true} as Dictionary[StringName, bool])
	_visit_troll_lair(state)
	assert_null(LairBoss.living_boss(state, &"forest_troll"), "a killed troll stays killed")
	var again: SaveFormat.LoadResult = SaveFormat.decode(SaveFormat.encode(state, result.info))
	assert_true(again.ok(), again.error)
	assert_eq([again.state.world.gen_version, again.state.world.is_boss_defeated(&"forest_troll")],
			[WorldGen.VERSION_ORIGINAL, true], "still so after saving in the current format")


func test_real_v2_save_still_has_its_troll() -> void:
	var result: SaveFormat.LoadResult = _load_v2("v2_seed1_new")
	if not assert_true(result.ok(), result.error):
		return
	var state: GameState = result.state
	assert_true(state.world.defeated_bosses.is_empty())
	assert_eq(state.world.map.lair_rect(WorldGen.LAIR_TROLL), Rect2i(216, 189, 2, 2), "where it was")
	_visit_troll_lair(state)
	var troll: EntityState = LairBoss.living_boss(state, &"forest_troll")
	if not assert_not_null(troll, "the troll wakes up"):
		return
	Combat.kill_enemy(state, troll, 1)
	assert_true(state.world.is_boss_defeated(&"forest_troll"))
	_visit_troll_lair(state)
	assert_null(LairBoss.living_boss(state, &"forest_troll"), "once")


## A save in the shape of format 3 (one player, before co-op) loads unchanged.
func test_v3_shaped_save_loads() -> void:
	var sim: Simulation = Simulation.new_game(7)
	for i: int in 30:
		sim.step()
	var error: Array[String] = []
	var v3: Dictionary = SaveFormat.parse(SaveFormat.encode(sim.state, _info()), error)
	v3["version"] = 3
	for key: String in ["away_players", "player_keys"]:
		assert_true(v3.has(key), "%s is new" % key)
		v3.erase(key)
	for player: Dictionary in (v3["players"] as Dictionary).values():
		for key: String in ["name", "sleeping", "bed_tile"]:
			assert_true(player.has(key), "%s is new" % key)
			player.erase(key)
	var result: SaveFormat.LoadResult = SaveFormat.from_dict(v3)
	if not assert_true(result.ok(), result.error):
		return
	assert_eq(_state_text(result.state), _state_text(sim.state), "same state as saved")
	assert_eq(result.state.players.keys(), [GameState.OWNER_ID], "the owner of an old world is player 1")
	assert_true(result.state.away_players.is_empty() and result.info.player_keys.is_empty())
	assert_eq(result.info.world_name, "Test World")


func test_v4_shaped_save_gets_the_animal_fields() -> void:
	var sim: Simulation = Simulation.new_game(7)
	for entity: EntityState in Animals.all(sim.state):
		sim.state.entities.erase(entity.id)
	for i: int in 30:
		sim.step()
	var error: Array[String] = []
	var v4: Dictionary = SaveFormat.parse(SaveFormat.encode(sim.state, _info()), error)
	v4["version"] = 4
	for key: String in ["planted", "eggs", "animal_day"]:
		(v4["world"] as Dictionary).erase(key)
	for player: Dictionary in (v4["players"] as Dictionary).values():
		for key: String in ["buffs", "mount", "fishing", "fishing_tile", "fishing_wait_ticks", "fishing_bite_ticks"]:
			assert_true(player.has(key), "%s is new" % key)
			player.erase(key)
	var result: SaveFormat.LoadResult = SaveFormat.from_dict(v4)
	if not assert_true(result.ok(), result.error):
		return
	assert_eq(result.state.world.animal_day, -1, "days count from now on")
	result.state.world.animal_day = sim.state.world.animal_day
	assert_eq(_state_text(result.state), _state_text(sim.state), "same state as saved")


func test_unknown_animals_and_trees_are_dropped() -> void:
	var state: GameState = MapFixture.grass_state(10, 10)
	var player: PlayerState = MapFixture.add_player(state, Vector2(50, 50))
	var kept: EntityState = Animals.spawn(state, &"cow", Vector2(60, 60), 1)
	Animals.spawn(state, &"cow", Vector2(80, 60), 1).def_id = &"unicorn"
	state.world.plant_node(Vector2i(2, 2), &"oak_tree", 0, 9)
	state.world.plant_node(Vector2i(3, 2), &"money_tree", 0, 9)
	player.buffs = {&"luck": 5, &"wings": 5}
	assert_eq(SaveSanitizer.drop_unknown_content(state).size(), 2)
	assert_eq(Animals.all(state), [kept])
	assert_eq([state.world.planted.keys(), state.world.node_state.keys()], [[Vector2i(2, 2)], [Vector2i(2, 2)]])
	assert_eq(player.buffs.keys(), [&"luck"])


## A save in the shape of format 4 (version 1.0.0) keeps its world and everything in it.
func test_v4_shaped_save_loads() -> void:
	var state: GameState = GameState.new()
	state.world = WorldState.new(42)
	state.world.gen_version = WorldGen.VERSION_FROZEN_NORTH
	state.world.regenerate_map()
	state.rng = RngService.new(42)
	var player: PlayerState = PlayerState.new(1)
	player.position = WorldMap.tile_to_world(state.world.map.spawn_tile)
	player.spawn_point = player.position
	player.inventory.add(&"frost_bar", 7)
	state.players[1] = player
	state.world.defeated_bosses[&"yeti"] = true
	Npcs.create_all(state)
	var sim: Simulation = Simulation.new(state)
	for i: int in 30:
		sim.step()
	var error: Array[String] = []
	var v4: Dictionary = SaveFormat.parse(SaveFormat.encode(state, _info()), error)
	v4["version"] = 4
	assert_true((v4["world"] as Dictionary).erase("burning_ground"), "burning_ground is new")
	for key: String in ["players", "entities"]:
		for entry: Dictionary in (v4[key] as Dictionary).values():
			assert_true(entry.erase("effects"), "effects are new")
	var result: SaveFormat.LoadResult = SaveFormat.from_dict(v4)
	if not assert_true(result.ok(), result.error):
		return
	assert_eq(_state_text(result.state), _state_text(state), "same state as saved")
	assert_eq(result.state.world.map.gen_version, WorldGen.VERSION_FROZEN_NORTH, "still the old map")
	assert_true(result.state.world.map.lair_rect(WorldGen.LAIR_DRAGON_NEST).size == Vector2i.ZERO, "no wastes in it")


func test_unknown_gen_version_is_refused() -> void:
	var d: Dictionary = GameState.create(1).to_dict()
	for version: int in [0, WorldGen.CURRENT_VERSION + 1]:
		(d["world"] as Dictionary)["gen_version"] = version
		assert_eq(SaveFormat.from_dict(d).error, SaveFormat.ERROR_GEN_VERSION, "gen_version %d" % version)


func test_newer_version_is_refused() -> void:
	var d: Dictionary = SaveFormat.to_dict(GameState.create(3), _info())
	d["version"] = GameState.VERSION + 1
	var result: SaveFormat.LoadResult = SaveFormat.from_dict(d)
	assert_false(result.ok())
	assert_null(result.state)
	assert_true(result.error.contains("newer version"), result.error)
	assert_true(str(SaveFormat.summary(d)["error"]).contains("newer version"), "the menu shows why")
	assert_true(SaveFormat.decode(JSON.stringify(d)).error.contains("newer version"))
	d["version"] = 0
	assert_true(SaveFormat.from_dict(d).error.contains("unknown save format"), "version 0")


func test_corrupt_text_gives_an_error() -> void:
	for text: String in ["", "   ", "{\"version\": 2, \"world\": ", "not json at all", "[1, 2]", "42", "\"save\"",
			"{\"version\": 2}", "{\"version\": 2, \"world\": 5}"]:
		var result: SaveFormat.LoadResult = SaveFormat.decode(text)
		assert_false(result.ok(), "refused: %s" % text)
		assert_null(result.state, "no state: %s" % text)
		assert_false(result.error.is_empty(), "a reason: %s" % text)
	assert_true(SaveFormat.decode("{oops").error.contains("corrupt"), "names the problem")
	var bytes: PackedByteArray = SaveFormat.encode(GameState.create(3), _info()).to_utf8_buffer()
	@warning_ignore("integer_division")
	var truncated: String = bytes.slice(0, bytes.size() / 2).get_string_from_utf8()
	assert_true(SaveFormat.decode(truncated).error.contains("corrupt"), "a truncated file")


func test_missing_optional_keys_get_defaults() -> void:
	var result: SaveFormat.LoadResult = SaveFormat.from_dict({"version": GameState.VERSION,
			"world": {"seed": SerialUtil.int64_to_hex(5)}})
	if not assert_true(result.ok(), result.error):
		return
	var state: GameState = result.state
	assert_eq(state.world.seed, 5)
	assert_not_null(state.world.map, "map generated")
	assert_eq([state.tick, state.clock.day, state.clock.hour()], [0, 1, 7], "new-game clock")
	if assert_true(state.players.has(1), "player 1 added"):
		assert_eq(state.players[1].position, WorldMap.tile_to_world(state.world.map.spawn_tile), "at the spawn")
	assert_eq(state.npcs.size(), state.world.map.dwellings.size() + 1, "NPCs of a new game: who has a home, and the trader")
	assert_eq([result.info.world_name, result.info.created_unix, result.info.saved_unix], ["", 0, 0])
	# A save that has NPC bookkeeping (even none) keeps it as it is.
	var empty_npcs: SaveFormat.LoadResult = SaveFormat.from_dict({"world": {"seed": SerialUtil.int64_to_hex(5)},
			"npcs": {}, "players": {"1": {"hp": 12}}})
	assert_true(empty_npcs.ok())
	assert_true(empty_npcs.state.npcs.is_empty(), "saved npcs kept as they are")
	assert_eq(empty_npcs.state.players[1].hp, 12, "saved player kept")


func test_unknown_content_is_dropped_with_warnings() -> void:
	var sim: Simulation = Simulation.new_game(3)
	var state: GameState = sim.state
	var player: PlayerState = state.players[1]
	player.inventory.set_slot(2, ItemStack.new(&"wood", 5))
	player.inventory.set_slot(3, ItemStack.new(&"mithril", 2))
	player.equipment[&"weapon"] = &"vorpal_blade"
	player.equipment[&"armor"] = &"leather_armor"
	player.skill_slots[0] = &"fireball"
	player.skill_cooldowns[&"fireball"] = 30
	player.quests.active[&"lost_quest"] = PackedInt32Array([1])
	player.quests.tracked = &"lost_quest"
	player.quests.completed[&"old_quest"] = true
	player.quests.completed[&"hermit_firewood"] = true
	player.unlocked_recipes[&"gone_recipe"] = true
	var chest: Dictionary = WorldState.make_structure_entry(&"chest")
	var contents: Inventory = chest[WorldState.KEY_INVENTORY]
	contents.set_slot(0, ItemStack.new(&"unobtainium", 1))
	contents.set_slot(1, ItemStack.new(&"stone", 4))
	state.world.structures[Vector2i(3, 3)] = chest
	state.world.structures[Vector2i(4, 3)] = {"id": &"statue"}
	state.world.floors[Vector2i(5, 3)] = &"marble_floor"
	state.world.crops[Vector2i(6, 3)] = WorldState.make_crop_entry(&"moon_melon", 1, 0, false)
	state.world.crops[Vector2i(7, 3)] = WorldState.make_crop_entry(&"wheat", 1, 0, false)
	var gone_pile: EntityState = GroundItems.spawn(state, &"stardust", 7, Vector2(50, 50))
	var pile: EntityState = GroundItems.spawn(state, &"wood", 2, Vector2(60, 50))
	var unicorn: EntityState = EntityState.new(state.next_entity_id, EntityState.KIND_ENEMY, &"unicorn")
	state.next_entity_id += 1
	state.entities[unicorn.id] = unicorn
	var ghost: EntityState = Npcs.spawn(state, &"ghost", Vector2i(20, 20))

	var result: SaveFormat.LoadResult = SaveFormat.decode(SaveFormat.encode(state, _info()))
	if not assert_true(result.ok(), result.error):
		return
	var loaded: GameState = result.state
	var lp: PlayerState = loaded.players[1]
	assert_null(lp.inventory.get_slot(3), "unknown item dropped")
	assert_eq(lp.inventory.get_slot(2).item_id, &"wood", "known item kept")
	assert_eq(lp.equipment, {&"armor": &"leather_armor"} as Dictionary[StringName, StringName], "equipment")
	assert_eq(lp.skill_slots[0], &"", "unknown skill unassigned")
	assert_false(lp.skill_cooldowns.has(&"fireball"))
	assert_false(lp.quests.active.has(&"lost_quest"))
	assert_eq(lp.quests.tracked, &"", "tracked quest gone")
	assert_eq(lp.quests.completed.keys(), [&"hermit_firewood"], "known completed quest kept")
	assert_true(lp.unlocked_recipes.is_empty())
	assert_null(loaded.world.container_at(Vector2i(3, 3)).get_slot(0), "unknown chest item dropped")
	assert_eq(loaded.world.container_at(Vector2i(3, 3)).get_slot(1).count, 4, "chest keeps known items")
	assert_false(loaded.world.structures.has(Vector2i(4, 3)), "unknown structure dropped")
	assert_false(loaded.world.floors.has(Vector2i(5, 3)), "unknown floor dropped")
	assert_false(loaded.world.crops.has(Vector2i(6, 3)), "unknown crop dropped")
	assert_true(loaded.world.crops.has(Vector2i(7, 3)), "known crop kept")
	assert_false(loaded.entities.has(gone_pile.id), "unknown ground item dropped")
	assert_true(loaded.entities.has(pile.id), "known ground item kept")
	assert_false(loaded.entities.has(unicorn.id), "unknown enemy dropped")
	assert_false(loaded.entities.has(ghost.id), "unknown NPC body dropped")
	assert_false(loaded.npcs.has(&"ghost"), "unknown NPC state dropped")
	assert_true(loaded.npcs.has(&"hermit"), "known NPCs kept")
	var dropped: Array[String] = []
	for e: GameEvent in result.warnings:
		assert_eq(e.type, SaveSanitizer.EVENT)
		dropped.append("%s:%s" % [e.data["kind"], e.data["id"]])
	dropped.sort()
	assert_eq(dropped, ["crop:moon_melon", "enemy:unicorn", "item:mithril", "item:stardust", "item:unobtainium",
			"item:vorpal_blade", "npc:ghost", "npc:ghost", "quest:lost_quest", "quest:old_quest", "recipe:gone_recipe",
			"skill:fireball", "structure:marble_floor", "structure:statue"] as Array[String], "one warning each")
	# The cleaned game runs.
	var after: Simulation = Simulation.new(loaded)
	for i: int in 40:
		after.step()
	assert_eq(loaded.tick, state.tick + 40)


func test_summary_for_the_menu() -> void:
	var state: GameState = GameState.create(-9007199254740993)
	state.clock.day = 12
	state.tick = 123456
	var error: Array[String] = []
	var d: Dictionary = SaveFormat.parse(SaveFormat.encode(state, _info("Island")), error)
	assert_eq(error, [] as Array[String])
	var summary: Dictionary = SaveFormat.summary(d)
	assert_eq(summary, {"world_name": "Island", "seed": -9007199254740993, "day": 12, "played_ticks": 123456,
			"created": 1765000000, "saved": 1765003600, "version": GameState.VERSION, "error": ""})
	assert_eq(SaveFormat.summary({"version": 2})["error"], SaveFormat.ERROR_NO_WORLD)


## Godot's JSON parser reads about 1 in 8 full-precision doubles back 1 ulp off: save
## text stores those as hex bits, and strings starting with "#" stay as they are.
func test_floats_and_tag_like_strings_survive_save_text() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	var values: Array = [0.0, -0.0, 1.5, 6101.0, 73.123456789012345, -990.0643310546875, 1e-300, 1.7976931348623157e308]
	for i: int in 500:
		var x: float = rng.randf_range(-5000.0, 5000.0) * rng.randf()
		values.append(x)
		values.append(Vector2(x, 0.0).x)
	var strings: Array = ["#f0000000000000000", "##x", "#", "plain", "f#", "#f12"]
	var data: Dictionary = {"values": values, "strings": strings, "#key": 1, "nested": {"#f": [2.5, "#"]}}
	var raw: Array = JSON.parse_string(JSON.stringify(values, "", false, true))
	var raw_mismatches: int = 0
	for i: int in values.size():
		if raw[i] != values[i]:
			raw_mismatches += 1
	assert_true(raw_mismatches > 0, "plain JSON text loses some floats (else this workaround can go)")
	var text: String = JSON.stringify(SerialUtil.json_safe(data), "", false, true)
	var back: Dictionary = SerialUtil.from_json_safe(JSON.parse_string(text))
	var back_values: Array = back["values"]
	for i: int in values.size():
		if not assert_eq(var_to_str(back_values[i]), var_to_str(values[i]), "value %d exact" % i):
			break
	assert_eq(back["strings"], strings, "tag-like strings unchanged")
	assert_eq(back["#key"], 1, "keys starting with # unchanged")
	assert_eq(back["nested"], {"#f": [2.5, "#"]})
	assert_true(text.contains("6101.0") and text.contains("1.5"), "simple floats stay readable")


## StateHash compares floats bit by bit: a loaded world must have the same -0.0 as the running one
## (a goblin that walks around something, "detour_dir").
func test_minus_zero_survives_the_save() -> void:
	var zero: float = Vector2.ZERO.x # worked out: GDScript makes one constant of -0.0 and 0.0
	var zeros: Array = [zero * -1.0, zero]
	assert_ne(var_to_bytes(zeros[0]), var_to_bytes(zeros[1]), "two different zeros")
	var text: String = JSON.stringify(SerialUtil.json_safe(zeros), "", false, true)
	assert_eq(var_to_bytes(SerialUtil.from_json_safe(JSON.parse_string(text))), var_to_bytes(zeros))
	assert_true(text.contains(",0.0"), "a plain zero stays readable")


func test_save_keeps_dictionary_order() -> void:
	var state: GameState = GameState.create(3)
	for id: int in [12, 3, 100, 7]:
		var e: EntityState = EntityState.new(id, EntityState.KIND_GROUND_ITEM, &"wood")
		e.data = {GroundItems.KEY_COUNT: 1.0}
		state.entities[id] = e
	state.next_entity_id = 101
	Npcs.create_all(state) # a world without them gets them on loading
	var saved: Array[int] = state.entities.keys()
	assert_eq(saved.slice(0, 4), [12, 3, 100, 7] as Array[int])
	var loaded: GameState = SaveFormat.decode(SaveFormat.encode(state, _info())).state
	assert_eq(loaded.entities.keys(), saved, "entities in the order they were saved")


func test_save_size_and_time() -> void:
	var fixture: SaveFixture = SaveFixture.new()
	var state: GameState = fixture.state
	var t0: int = Time.get_ticks_usec()
	var text: String = SaveFormat.encode(state, _info())
	var t1: int = Time.get_ticks_usec()
	var result: SaveFormat.LoadResult = SaveFormat.decode(text)
	var t2: int = Time.get_ticks_usec()
	WorldGen.generate(state.world.seed, state.world.width, state.world.height)
	var t3: int = Time.get_ticks_usec()
	assert_true(result.ok())
	var bytes: int = text.to_utf8_buffer().size()
	print("    save of the populated game: %d bytes, %d entities, %d structures; encode %.1f ms, decode %.1f ms (of which worldgen %.1f ms)"
			% [bytes, state.entities.size(), state.world.structures.size(), (t1 - t0) / 1000.0, (t2 - t1) / 1000.0,
			(t3 - t2) / 1000.0])
	assert_true(bytes < 1024 * 1024, "save under 1 MB")
	assert_true((t1 - t0) < 100000, "encode under 100 ms")

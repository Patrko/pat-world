extends TestCase
## Every state class survives to_dict -> JSON text -> from_dict unchanged.


## What a save does: full-precision JSON text and back.
func _json_round_trip(d: Dictionary) -> Dictionary:
	var parsed: Variant = JSON.parse_string(JSON.stringify(d, "", true, true))
	if not parsed is Dictionary:
		fail("JSON round trip did not give a Dictionary")
		return {}
	return parsed


func _make_inventory() -> Inventory:
	var inventory: Inventory = Inventory.new()
	inventory.set_slot(0, ItemStack.new(&"wood", 37))
	inventory.set_slot(7, ItemStack.new(&"stone_axe", 1))
	inventory.set_slot(8, ItemStack.new(&"berry", 12))
	inventory.set_slot(23, ItemStack.new(&"fiber", 99))
	inventory.set_slot(3, ItemStack.new(&"watering_can_full", 1, {"uses": 3.0, "note": "x"}))
	return inventory


func _make_player() -> PlayerState:
	var p: PlayerState = PlayerState.new(1)
	p.position = Vector2(2056.5, -77.25)
	p.facing = Vector2i.LEFT
	p.name = "Jörg"
	p.sleeping = true
	p.bed_tile = Vector2i(12, -4)
	p.effects = {&"burning": Vector2i(31, 2), &"wet": Vector2i(7, 0)}
	p.hp = 63
	p.max_hp = 115
	p.hunger = 73.123456789012345
	p.stamina = 41.7
	p.max_stamina = 120.0
	p.level = 4
	p.xp = 1234
	p.stat_points = 7
	p.stats[&"str"] = 8
	p.stats[&"agi"] = 11
	p.inventory = _make_inventory()
	p.hotbar_index = 6
	p.equipment[&"weapon"] = &"stone_sword"
	p.equipment[&"armor"] = &"leather_armor"
	p.spawn_point = Vector2(100.0, 200.0)
	p.is_sprinting = true
	p.last_move_tick = 98765
	p.fainted = true
	p.faint_ticks_left = 37
	p.stamina_regen_delay_ticks = 12
	p.starving = true
	p.starvation_ticks = 21
	p.hp_regen_ticks = 55
	p.action_cooldown_ticks = 6
	p.invulnerable_ticks = 4
	p.dodge_cooldown_ticks = 9
	p.forced_motion = Vector2(-2.5, 1.25)
	p.forced_ticks_left = 2
	p.forced_skill = &"lunge"
	p.blocking = true
	p.skill_slots[1] = &"spin_slash"
	p.skill_cooldowns[&"power_strike"] = 33
	p.skill_cooldowns[&"second_wind"] = 450
	p.quests.active[&"hermit_wolves"] = PackedInt32Array([3, 1])
	p.quests.active[&"smith_ore"] = PackedInt32Array([0])
	p.quests.completed[&"hermit_firewood"] = true
	p.quests.tracked = &"hermit_wolves"
	p.quests.flags[&"farmer_gift"] = true
	p.found_npcs[&"hermit"] = true
	p.found_npcs[&"trader"] = true
	p.unlocked_recipes[&"health_potion"] = true
	p.dialogue_npc = 42
	p.dialogue_node = &"wolves_offer"
	p.trading_npc = 7
	p.last_bark_tick = 1234
	p.last_ping_tick = 4321
	var bond: NpcBond = NpcBond.new()
	bond.friendship = 63
	bond.met = true
	bond.gift_day = 2
	bond.trade_day = 3
	bond.trade_points = 2
	bond.presents = 3
	bond.present_now = 3
	bond.job_id = &"smith_coal"
	bond.job_day = 3
	bond.job_progress = 4
	bond.job_done = &"smith_stone"
	bond.wave_tick = 1200
	bond.near = true
	bond.recent_barks = [&"ring", &"best"]
	p.bonds[&"smith"] = bond
	return p


func _make_entity(id: int) -> EntityState:
	var e: EntityState = EntityState.new(id, EntityState.KIND_ENEMY, &"slime")
	e.position = Vector2(-16.5, 3000.25)
	e.velocity = Vector2(0.75, -1.5)
	e.facing = Vector2i.UP
	e.hp = 17
	e.ai_state = &"chase"
	e.data = {"target": "player_1", "aggro": true, "timer": 2.5, "path": [1.0, 2.0]}
	e.radius = 6.0
	e.invulnerable_ticks = 3
	e.forced_motion = Vector2(2.0, -0.5)
	e.forced_ticks_left = 1
	e.ai = {"state": "chase", "target": 1.0, "windup_left": 4.0, "home": [3.5, 7.0]}
	return e


func _make_world() -> WorldState:
	var w: WorldState = WorldState.new(-9007199254740993) # not exactly representable as a double
	w.width = 300
	w.height = 200
	w.tile_overrides[Vector2i(3, 4)] = 7
	w.tile_overrides[Vector2i(-2, 0)] = 1
	w.tile_overrides[Vector2i(255, 255)] = 0
	w.tile_overrides[Vector2i(5, 6)] = Terrain.TILLED_WET
	w.tile_overrides[Vector2i(6, 6)] = Terrain.TILLED_DRY
	w.structures[Vector2i(10, 11)] = WorldState.make_structure_entry(&"wall")
	var door: Dictionary = WorldState.make_structure_entry(&"door")
	door[WorldState.KEY_OPEN] = true
	w.structures[Vector2i(11, 11)] = door
	w.structures[Vector2i(12, 11)] = WorldState.make_structure_entry(&"door")
	var chest: Dictionary = WorldState.make_structure_entry(&"chest")
	var contents: Inventory = chest[WorldState.KEY_INVENTORY]
	contents.set_slot(0, ItemStack.new(&"wood", 37))
	contents.set_slot(15, ItemStack.new(&"watering_can_full", 1, {"uses": 2.0}))
	w.structures[Vector2i(-1, -1)] = chest
	w.floors[Vector2i(10, 11)] = &"floor"
	w.floors[Vector2i(13, 11)] = &"floor"
	w.removed_nodes[Vector2i(4, 5)] = true
	w.removed_nodes[Vector2i(-3, 9)] = true
	w.crops[Vector2i(5, 6)] = WorldState.make_crop_entry(&"wheat", 2, 1, true)
	w.crops[Vector2i(7, 6)] = WorldState.make_crop_entry(&"berry_bush", 0, 0, false)
	w.tilled_idle_days[Vector2i(6, 6)] = 2
	w.farm_day = 17
	w.enemy_spawning = false
	w.gen_version = WorldGen.VERSION_ORIGINAL
	w.burning_ground[Vector2i(-3, 9)] = Vector2i(123456, 2)
	w.defeated_bosses[&"yeti"] = true
	w.defeated_bosses[&"forest_troll"] = true
	w.boss_returns[&"dragon"] = 987654
	w.node_state[Vector2i(12, 40)] = WorldState.make_node_entry(3, false, 0)
	w.node_state[Vector2i(-4, 2)] = WorldState.make_node_entry(8, true, 123456789)
	w.node_state[Vector2i(-5, 2)] = WorldState.make_node_entry(8, true, 123456789, 2)
	w.planted[Vector2i(8, 8)] = WorldState.make_planted_entry(&"oak_tree", 77, true)
	w.eggs[Vector2i(10, 11)] = Pets.make_egg(3, 4567)
	w.animal_day = 17
	w.events.difficulty = Difficulty.HARD
	w.events.weather = Weather.STORM
	w.events.weather_until = 123456
	w.events.lightning_tick = 77
	w.events.moon_day = 9
	w.events.moon_active = true
	w.events.wave = 3
	w.events.wave_tick = 1234
	w.events.wave_left = 4
	w.events.wave_tries = 11
	w.events.wave_angle = 1.2345678901234567
	w.events.fallen.assign([2, 5])
	w.events.meteor_rolled_day = 8
	w.events.meteors_left = 2
	w.events.meteor_tick = 999
	w.events.strikes.append(WorldEvents.make_strike(Strikes.METEOR, Vector2(12.25, 99.5), 36.0, 1000, 32, 1))
	w.structures[Vector2i(14, 11)] = WorldState.make_structure_entry(&"campfire")
	w.structures[Vector2i(14, 11)][WorldState.KEY_OUT] = 1
	return w


func _assert_inventory_eq(actual: Inventory, expected: Inventory, label: String) -> void:
	if not assert_eq(actual.slots.size(), Inventory.SIZE, label + " slot count"):
		return
	for i: int in Inventory.SIZE:
		var a: ItemStack = actual.get_slot(i)
		var b: ItemStack = expected.get_slot(i)
		if b == null:
			assert_null(a, "%s slot %d empty" % [label, i])
		elif assert_not_null(a, "%s slot %d filled" % [label, i]):
			assert_eq(typeof(a.item_id), TYPE_STRING_NAME, "%s slot %d item_id type" % [label, i])
			assert_eq(a.item_id, b.item_id, "%s slot %d item_id" % [label, i])
			assert_eq(typeof(a.count), TYPE_INT)
			assert_eq(a.count, b.count, "%s slot %d count" % [label, i])
			assert_eq(a.data, b.data, "%s slot %d data" % [label, i])


func _assert_player_eq(a: PlayerState, b: PlayerState) -> void:
	assert_eq(a.id, b.id, "id")
	assert_eq(a.name, b.name, "name")
	assert_eq([a.sleeping, a.bed_tile], [b.sleeping, b.bed_tile], "bed")
	assert_eq(a.effects, b.effects, "effects")
	assert_eq(a.position, b.position, "position")
	assert_eq(a.facing, b.facing, "facing")
	assert_eq(a.hp, b.hp, "hp")
	assert_eq(a.max_hp, b.max_hp, "max_hp")
	assert_eq(a.hunger, b.hunger, "hunger (exact)")
	assert_eq(a.stamina, b.stamina, "stamina")
	assert_eq(a.max_stamina, b.max_stamina, "max_stamina")
	assert_eq(a.level, b.level, "level")
	assert_eq(a.xp, b.xp, "xp")
	assert_eq(a.stat_points, b.stat_points, "stat_points")
	assert_eq(a.stats, b.stats, "stats")
	for key: StringName in a.stats:
		assert_eq(typeof(a.stats[key]), TYPE_INT, "stat %s is int" % key)
	_assert_inventory_eq(a.inventory, b.inventory, "inventory")
	assert_eq(a.hotbar_index, b.hotbar_index, "hotbar_index")
	assert_eq(a.equipment, b.equipment, "equipment")
	assert_eq(a.spawn_point, b.spawn_point, "spawn_point")
	assert_eq(a.is_sprinting, b.is_sprinting, "is_sprinting")
	assert_eq(a.last_move_tick, b.last_move_tick, "last_move_tick")
	assert_eq(a.fainted, b.fainted, "fainted")
	assert_eq(a.faint_ticks_left, b.faint_ticks_left, "faint_ticks_left")
	assert_eq(a.stamina_regen_delay_ticks, b.stamina_regen_delay_ticks, "stamina_regen_delay_ticks")
	assert_eq(a.starving, b.starving, "starving")
	assert_eq(a.starvation_ticks, b.starvation_ticks, "starvation_ticks")
	assert_eq(a.hp_regen_ticks, b.hp_regen_ticks, "hp_regen_ticks")
	assert_eq(a.action_cooldown_ticks, b.action_cooldown_ticks, "action_cooldown_ticks")
	assert_eq(a.invulnerable_ticks, b.invulnerable_ticks, "invulnerable_ticks")
	assert_eq(a.dodge_cooldown_ticks, b.dodge_cooldown_ticks, "dodge_cooldown_ticks")
	assert_eq(a.forced_motion, b.forced_motion, "forced_motion")
	assert_eq(a.forced_ticks_left, b.forced_ticks_left, "forced_ticks_left")
	assert_eq(a.forced_skill, b.forced_skill, "forced_skill")
	assert_eq(typeof(a.forced_skill), TYPE_STRING_NAME, "forced_skill type")
	assert_eq(a.blocking, b.blocking, "blocking")
	assert_eq(a.skill_slots, b.skill_slots, "skill_slots")
	assert_eq(a.skill_slots.size(), PlayerState.SKILL_SLOT_COUNT, "two skill slots")
	assert_eq(a.skill_cooldowns, b.skill_cooldowns, "skill_cooldowns")
	for skill_id: StringName in a.skill_cooldowns:
		assert_eq(typeof(a.skill_cooldowns[skill_id]), TYPE_INT, "skill cooldown is int")
	assert_eq(a.quests.active, b.quests.active, "active quests")
	for quest_id: StringName in a.quests.active:
		assert_eq(typeof(quest_id), TYPE_STRING_NAME, "quest id type")
		assert_eq(typeof(a.quests.active[quest_id]), TYPE_PACKED_INT32_ARRAY, "progress type")
	assert_eq(a.quests.completed, b.quests.completed, "completed quests")
	assert_eq(a.quests.tracked, b.quests.tracked, "tracked quest")
	assert_eq(typeof(a.quests.tracked), TYPE_STRING_NAME, "tracked type")
	assert_eq(a.quests.flags, b.quests.flags, "dialogue flags")
	assert_eq(a.found_npcs, b.found_npcs, "found_npcs")
	assert_eq(a.unlocked_recipes, b.unlocked_recipes, "unlocked_recipes")
	assert_eq(a.dialogue_npc, b.dialogue_npc, "dialogue_npc")
	assert_eq(a.dialogue_node, b.dialogue_node, "dialogue_node")
	assert_eq(typeof(a.dialogue_node), TYPE_STRING_NAME, "dialogue_node type")
	assert_eq([a.trading_npc, a.last_bark_tick], [b.trading_npc, b.last_bark_tick], "trading_npc, last_bark_tick")
	assert_eq(a.last_ping_tick, b.last_ping_tick, "last_ping_tick")
	assert_eq(a.bonds.keys(), b.bonds.keys(), "bonds")
	for npc_id: StringName in b.bonds:
		assert_eq(a.bonds[npc_id].to_dict(), b.bonds[npc_id].to_dict(), "bond with %s" % npc_id)
	for key: String in ["last_move_tick", "faint_ticks_left", "stamina_regen_delay_ticks", "starvation_ticks",
			"hp_regen_ticks", "action_cooldown_ticks", "invulnerable_ticks", "dodge_cooldown_ticks",
			"forced_ticks_left"]:
		assert_eq(typeof(a.get(key)), TYPE_INT, "%s is int" % key)


func _assert_entity_eq(a: EntityState, b: EntityState) -> void:
	assert_eq(a.id, b.id, "entity id")
	assert_eq(typeof(a.kind), TYPE_STRING_NAME, "kind type")
	assert_eq(a.kind, b.kind, "kind")
	assert_eq(a.def_id, b.def_id, "def_id")
	assert_eq(a.position, b.position, "entity position")
	assert_eq(a.velocity, b.velocity, "velocity")
	assert_eq(a.facing, b.facing, "entity facing")
	assert_eq(a.hp, b.hp, "entity hp")
	assert_eq(a.ai_state, b.ai_state, "ai_state")
	assert_eq(a.radius, b.radius, "radius")
	assert_eq(a.invulnerable_ticks, b.invulnerable_ticks, "entity invulnerable_ticks")
	assert_eq(typeof(a.invulnerable_ticks), TYPE_INT)
	assert_eq(a.forced_motion, b.forced_motion, "entity forced_motion")
	assert_eq(a.forced_ticks_left, b.forced_ticks_left, "entity forced_ticks_left")
	assert_eq(typeof(a.forced_ticks_left), TYPE_INT)
	assert_eq(a.ai, b.ai, "ai")
	assert_eq(a.data, b.data, "entity data")


func _assert_world_eq(a: WorldState, b: WorldState) -> void:
	assert_eq(a.seed, b.seed, "seed")
	assert_eq(a.width, b.width, "width")
	assert_eq(a.height, b.height, "height")
	assert_eq(a.tile_overrides.size(), b.tile_overrides.size(), "tile_overrides size")
	for tile: Vector2i in b.tile_overrides:
		if assert_true(a.tile_overrides.has(tile), "tile_overrides has %s" % tile):
			assert_eq(typeof(a.tile_overrides[tile]), TYPE_INT)
			assert_eq(a.tile_overrides[tile], b.tile_overrides[tile], "tile %s" % tile)
	assert_eq(a.to_dict()["structures"], b.to_dict()["structures"], "structures")
	assert_eq(a.structures.size(), b.structures.size(), "structure count")
	for tile: Vector2i in b.structures:
		if not assert_true(a.structures.has(tile), "structure at %s" % tile):
			continue
		var entry: Dictionary = a.structures[tile]
		assert_eq(typeof(entry["id"]), TYPE_STRING_NAME, "structure id is StringName")
		if entry.has(WorldState.KEY_OPEN):
			assert_eq(typeof(entry[WorldState.KEY_OPEN]), TYPE_BOOL, "door open is bool")
			assert_eq(a.is_door_open(tile), b.is_door_open(tile), "door %s open" % tile)
		var b_container: Inventory = b.container_at(tile)
		if b_container != null:
			var a_container: Inventory = a.container_at(tile)
			if assert_not_null(a_container, "container at %s" % tile):
				assert_eq(a_container.slot_count(), b_container.slot_count(), "container slot count")
				for i: int in b_container.slot_count():
					var x: ItemStack = a_container.get_slot(i)
					var y: ItemStack = b_container.get_slot(i)
					if y == null:
						assert_null(x, "container slot %d empty" % i)
					elif assert_not_null(x, "container slot %d filled" % i):
						assert_eq([x.item_id, x.count, x.data], [y.item_id, y.count, y.data], "container slot %d" % i)
	assert_eq(a.floors, b.floors, "floors")
	for tile: Vector2i in a.floors:
		assert_eq(typeof(a.floors[tile]), TYPE_STRING_NAME, "floor id is StringName")
	assert_eq(a.removed_nodes, b.removed_nodes, "removed_nodes")
	assert_eq(a.crops, b.crops, "crops")
	for tile: Vector2i in a.crops:
		var crop: Dictionary = a.crops[tile]
		assert_eq(typeof(crop["crop_id"]), TYPE_STRING_NAME, "crop_id is StringName")
		assert_eq(typeof(crop["stage"]), TYPE_INT, "stage is int")
		assert_eq(typeof(crop["progress_days"]), TYPE_INT, "progress_days is int")
		assert_eq(typeof(crop["watered"]), TYPE_BOOL, "watered is bool")
	assert_eq(a.tilled_idle_days, b.tilled_idle_days, "tilled_idle_days")
	assert_eq(a.farm_day, b.farm_day, "farm_day")
	assert_eq(a.animal_day, b.animal_day, "animal_day")
	assert_eq(a.events.to_dict(), b.events.to_dict(), "world events")
	assert_eq(a.events.strikes, b.events.strikes, "strikes, with the same types")
	assert_eq(a.planted, b.planted, "planted")
	assert_eq(a.eggs, b.eggs, "eggs")
	assert_eq(a.enemy_spawning, b.enemy_spawning, "enemy_spawning")
	assert_eq(a.gen_version, b.gen_version, "gen_version")
	assert_eq(a.burning_ground, b.burning_ground, "burning_ground")
	assert_eq(a.defeated_bosses, b.defeated_bosses, "defeated_bosses")
	assert_eq(a.boss_returns, b.boss_returns, "boss_returns")
	assert_eq(a.to_dict()["defeated_bosses"], b.to_dict()["defeated_bosses"], "saved in a stable order")
	assert_eq(a.node_state, b.node_state, "node_state")
	for tile: Vector2i in a.node_state:
		var entry: Dictionary = a.node_state[tile]
		assert_eq(typeof(entry["hits_taken"]), TYPE_INT, "hits_taken is int")
		assert_eq(typeof(entry["depleted"]), TYPE_BOOL, "depleted is bool")
		assert_eq(typeof(entry["regrow_tick"]), TYPE_INT, "regrow_tick is int")


func test_item_stack_round_trip() -> void:
	var stack: ItemStack = ItemStack.new(&"wood", 37)
	var restored: ItemStack = ItemStack.from_dict(_json_round_trip(stack.to_dict()))
	assert_eq(restored.item_id, &"wood")
	assert_eq(typeof(restored.item_id), TYPE_STRING_NAME)
	assert_eq(restored.count, 37)
	assert_true(restored.data.is_empty(), "no data")
	assert_false(stack.to_dict().has("data"), "empty data is not written")
	var can: ItemStack = ItemStack.new(&"watering_can_full", 1, {"uses": 4.0})
	var restored_can: ItemStack = ItemStack.from_dict(_json_round_trip(can.to_dict()))
	assert_eq(restored_can.data, {"uses": 4.0}, "data survives")
	assert_eq(restored_can.to_dict(), can.to_dict(), "second save identical")
	var bad: ItemStack = ItemStack.from_dict({"item_id": "wood", "count": 2, "data": "junk"})
	assert_true(bad.data.is_empty(), "malformed data falls back to empty")


func test_inventory_round_trip() -> void:
	var inventory: Inventory = _make_inventory()
	var restored: Inventory = Inventory.from_dict(_json_round_trip(inventory.to_dict()))
	_assert_inventory_eq(restored, inventory, "inventory")


func test_new_inventory_is_empty() -> void:
	var inventory: Inventory = Inventory.new()
	assert_eq(inventory.slots.size(), 24)
	assert_eq(Inventory.HOTBAR_SIZE, 8)
	for stack: ItemStack in inventory.slots:
		assert_null(stack)
	var restored: Inventory = Inventory.from_dict(_json_round_trip(inventory.to_dict()))
	_assert_inventory_eq(restored, inventory, "empty inventory")


func test_inventory_out_of_range_slots_are_ignored() -> void:
	var inventory: Inventory = Inventory.new()
	inventory.set_slot(-1, ItemStack.new(&"wood", 1))
	inventory.set_slot(24, ItemStack.new(&"wood", 1))
	assert_null(inventory.get_slot(-1))
	assert_null(inventory.get_slot(24))
	assert_eq(inventory.slots.size(), Inventory.SIZE)


func test_player_round_trip() -> void:
	var player: PlayerState = _make_player()
	var restored: PlayerState = PlayerState.from_dict(_json_round_trip(player.to_dict()))
	_assert_player_eq(restored, player)


func test_entity_round_trip() -> void:
	var entity: EntityState = _make_entity(42)
	var restored: EntityState = EntityState.from_dict(_json_round_trip(entity.to_dict()))
	_assert_entity_eq(restored, entity)


func test_world_round_trip() -> void:
	var world: WorldState = _make_world()
	var restored: WorldState = WorldState.from_dict(_json_round_trip(world.to_dict()))
	_assert_world_eq(restored, world)


func test_clock_round_trip() -> void:
	var clock: ClockState = ClockState.new()
	clock.day = 17
	clock.tick_in_day = 12345
	var restored: ClockState = ClockState.from_dict(_json_round_trip(clock.to_dict()))
	assert_eq(restored.day, 17)
	assert_eq(restored.tick_in_day, 12345)
	assert_eq(typeof(restored.tick_in_day), TYPE_INT)


func test_rng_service_round_trip_mid_sequence() -> void:
	var rng: RngService = RngService.new(-9007199254740993)
	for i: int in 7:
		rng.stream(&"loot").randi()
	rng.stream(&"spawning").randf()
	var restored: RngService = RngService.from_dict(_json_round_trip(rng.to_dict()))
	assert_eq(restored.world_seed, rng.world_seed, "world seed")
	assert_eq(restored.stream_names(), rng.stream_names(), "stream names")
	for i: int in 20:
		assert_eq(restored.stream(&"loot").randi(), rng.stream(&"loot").randi(), "loot draw %d" % i)
		assert_eq(restored.stream(&"spawning").randi(), rng.stream(&"spawning").randi(), "spawning draw %d" % i)


func test_game_state_round_trip() -> void:
	var state: GameState = GameState.create(-9007199254740993)
	state.world = _make_world()
	state.players[1] = _make_player()
	var second: PlayerState = PlayerState.new(2)
	second.position = Vector2(1.5, 2.5)
	state.players[2] = second
	var away: PlayerState = _make_player()
	away.id = 3
	away.name = "Cat"
	state.away_players[3] = away
	state.entities[42] = _make_entity(42)
	var hermit: NpcState = NpcState.new(&"hermit")
	hermit.entity_id = 7
	hermit.home_tile = Vector2i(160, 48)
	hermit.inside = true
	hermit.job_id = &"hermit_roof"
	hermit.job_day = 3
	state.npcs[&"hermit"] = hermit
	var trader: NpcState = NpcState.new(&"trader")
	trader.schedule_day = 3
	state.npcs[&"trader"] = trader
	state.entities[7] = _make_entity(7)
	state.next_entity_id = 43
	state.tick = 987654
	var pile: EntityState = GroundItems.spawn(state, &"wood", 17, Vector2(40.5, 60.25), 1)
	assert_eq(pile.id, 43)
	state.clock.day = 3
	state.clock.tick_in_day = 9601
	for i: int in 5:
		state.rng.stream(&"worldgen").randi()

	var saved: Dictionary = _json_round_trip(state.to_dict())
	assert_eq(saved.get("version"), GameState.VERSION, "version is saved")
	var restored: GameState = GameState.from_dict(saved)
	if not assert_not_null(restored):
		return

	assert_eq(restored.tick, 987654, "tick")
	assert_eq(restored.next_entity_id, 44, "next_entity_id")
	assert_eq(restored.clock.day, 3, "clock day")
	assert_eq(restored.clock.tick_in_day, 9601, "clock tick")
	_assert_world_eq(restored.world, state.world)
	assert_eq(restored.players.size(), 2, "player count")
	for key: Variant in restored.players:
		assert_eq(typeof(key), TYPE_INT, "player id key is int")
	for key: Variant in restored.entities:
		assert_eq(typeof(key), TYPE_INT, "entity id key is int")
	_assert_player_eq(restored.players[1], state.players[1])
	_assert_player_eq(restored.players[2], state.players[2])
	assert_eq(restored.away_players.keys(), [3], "players who are away")
	_assert_player_eq(restored.away_players[3], state.away_players[3])
	assert_eq(restored.entities.size(), 3, "entity count")
	var restored_pile: EntityState = restored.entities[43]
	assert_eq(GroundItems.count_of(restored_pile), 17, "ground item count")
	assert_false(GroundItems.can_pick_up(restored_pile, 1, state.tick + GroundItems.DROPPER_PICKUP_DELAY_TICKS - 1),
			"dropper delay survives a save")
	assert_true(GroundItems.can_pick_up(restored_pile, 1, state.tick + GroundItems.DROPPER_PICKUP_DELAY_TICKS))
	assert_true(GroundItems.can_pick_up(restored_pile, 2, state.tick), "other players unaffected")
	for entity_id: int in state.entities:
		if assert_true(restored.entities.has(entity_id), "entity %d restored" % entity_id):
			_assert_entity_eq(restored.entities[entity_id], state.entities[entity_id])
	assert_eq(restored.rng.stream(&"worldgen").randi(), state.rng.stream(&"worldgen").randi(), "rng continues")
	assert_eq(restored.npcs.keys(), state.npcs.keys(), "npc states")
	for npc_id: StringName in state.npcs:
		var a: NpcState = restored.npcs[npc_id]
		var b: NpcState = state.npcs[npc_id]
		assert_eq([a.def_id, a.entity_id, a.home_tile, a.schedule_day], [b.def_id, b.entity_id, b.home_tile,
				b.schedule_day], "npc state %s" % npc_id)
		assert_eq([a.inside, a.job_id, a.job_day], [b.inside, b.job_id, b.job_day], "npc life %s" % npc_id)
		assert_eq(typeof(a.def_id), TYPE_STRING_NAME, "npc def id type")
	# Whole-state check: a second save is identical to the first.
	assert_eq(restored.to_dict(), state.to_dict(), "to_dict identical after round trip")


func test_game_state_rejects_newer_version() -> void:
	var saved: Dictionary = GameState.create(1).to_dict()
	saved["version"] = GameState.VERSION + 1
	assert_null(GameState.from_dict(saved))


func test_from_empty_dict_gives_defaults() -> void:
	var state: GameState = GameState.from_dict({})
	if not assert_not_null(state):
		return
	assert_eq(state.tick, 0)
	assert_eq(state.next_entity_id, 1)
	assert_eq(state.clock.day, 1)
	assert_eq(state.clock.hour(), 7)
	assert_eq(state.world.width, WorldState.DEFAULT_WIDTH)
	assert_true(state.world.enemy_spawning, "enemy spawning on by default")
	assert_true(state.world.defeated_bosses.is_empty(), "no boss defeated by default")
	assert_eq(state.world.gen_version, WorldGen.VERSION_ORIGINAL, "no gen_version: an old world")
	assert_true(state.players.is_empty())
	var player: PlayerState = PlayerState.from_dict({})
	assert_eq(player.hp, 100)
	assert_eq([player.level, player.xp, player.stat_points], [1, 0, 0])
	assert_eq(player.inventory.slots.size(), Inventory.SIZE)
	assert_false(player.is_sprinting)
	assert_eq(player.last_move_tick, -1)
	assert_false(player.fainted)
	assert_eq(player.faint_ticks_left, 0)
	assert_eq(player.stamina_regen_delay_ticks, 0)
	assert_false(player.starving)
	assert_eq(player.skill_slots, [&"", &""] as Array[StringName], "empty skill slots")
	assert_true(player.skill_cooldowns.is_empty())
	assert_eq([player.invulnerable_ticks, player.forced_ticks_left, player.blocking], [0, 0, false])
	assert_true(player.quests.active.is_empty() and player.quests.completed.is_empty(), "no quests")
	assert_eq([player.quests.tracked, player.dialogue_npc, player.dialogue_node], [&"", 0, &""], "no dialogue")
	assert_true(player.found_npcs.is_empty() and player.unlocked_recipes.is_empty(), "nothing found or unlocked")
	assert_true(state.npcs.is_empty(), "no npc states")
	var entity: EntityState = EntityState.from_dict({})
	assert_eq([entity.radius, entity.invulnerable_ticks, entity.forced_ticks_left], [0.0, 0, 0])
	assert_true(entity.ai.is_empty())


func test_malformed_combat_values_fall_back() -> void:
	var player: PlayerState = PlayerState.from_dict({
		"skill_slots": ["lunge", 3, "x", "y"], "skill_cooldowns": {"lunge": -4, "spin_slash": "soon", "": 5, "ok": 7},
		"forced_motion": "fast", "forced_ticks_left": -3, "invulnerable_ticks": "a", "blocking": 1,
	})
	assert_eq(player.skill_slots, [&"lunge", &""] as Array[StringName], "two slots, malformed ids empty")
	assert_eq(player.skill_cooldowns, {&"ok": 7} as Dictionary[StringName, int], "only running cooldowns")
	assert_eq([player.forced_motion, player.forced_ticks_left, player.invulnerable_ticks, player.blocking],
			[Vector2.ZERO, 0, 0, false])
	var entity: EntityState = EntityState.from_dict({"radius": -3, "ai": "junk", "forced_motion": [1]})
	assert_eq([entity.radius, entity.ai, entity.forced_motion], [0.0, {}, Vector2.ZERO])


func test_malformed_progression_values_fall_back() -> void:
	var high: PlayerState = PlayerState.from_dict({"level": 99, "xp": -5, "stat_points": -3})
	assert_eq([high.level, high.xp, high.stat_points], [Progression.MAX_LEVEL, 0, 0])
	var low: PlayerState = PlayerState.from_dict({"level": 0, "xp": "lots", "stat_points": "many"})
	assert_eq([low.level, low.xp, low.stat_points], [1, 0, 0])


func test_malformed_values_fall_back() -> void:
	var player: PlayerState = PlayerState.from_dict({
		"id": "abc", "position": "nowhere", "facing": [1, 1], "hotbar_index": 99,
		"inventory": {"slots": [{"item_id": "wood", "count": 2}, "junk", 5]},
		"stats": [], "equipment": {"weapon": 3},
	})
	assert_eq(player.id, 0)
	assert_eq(player.position, Vector2.ZERO)
	assert_eq(player.facing, Vector2i.DOWN, "non-cardinal facing is rejected")
	assert_eq(player.hotbar_index, Inventory.HOTBAR_SIZE - 1, "hotbar index clamped")
	assert_eq(player.inventory.get_slot(0).count, 2)
	assert_null(player.inventory.get_slot(1))
	assert_null(player.inventory.get_slot(2))
	assert_true(player.equipment.is_empty())
	var world: WorldState = WorldState.from_dict({"tile_overrides": {"1,2": 3, "bad": 4, "1,2,3": 5},
			"crops": {"1,1": {"crop_id": "wheat", "stage": "x", "watered": 1}, "2,2": {"stage": 1}, "bad": {},
				"3,3": "junk"},
			"tilled_idle_days": {"1,1": 2.0, "nope": 1}, "farm_day": "soon"})
	assert_eq(world.tile_overrides.size(), 1)
	assert_eq(world.tile_overrides.get(Vector2i(1, 2), -1), 3)
	assert_eq(world.crops.size(), 1, "crops without an id or a valid key are skipped")
	assert_eq(world.crops.get(Vector2i(1, 1), {}), WorldState.make_crop_entry(&"wheat", 0, 0, false))
	assert_eq(world.tilled_idle_days.size(), 1)
	assert_eq(world.tilled_idle_days.get(Vector2i(1, 1), -1), 2)
	assert_eq(world.farm_day, -1, "malformed farm_day: not processed yet")


func test_malformed_structures_are_skipped() -> void:
	var world: WorldState = WorldState.from_dict({
		"structures": {
			"1,1": {"id": "door", "open": true, "inventory": {"slots": []}},
			"2,2": {"id": "chest", "inventory": {"slots": [{"item_id": "wood", "count": 3.0}, "junk"]}},
			"3,3": {"id": "chest", "inventory": "junk"},
			"4,4": {"id": "wall", "blocks": false, "open": true},
			"5,5": {"open": true}, "bad": {"id": "wall"}, "6,6": "junk",
		},
		"floors": {"1,1": "floor", "2,2": "", "nope": "floor", "3,3": 5},
		"removed_nodes": ["1,2", "bad", 7, "3,4"],
	})
	assert_eq(world.structures.size(), 4, "entries without an id or a valid key are skipped")
	assert_eq(world.structures[Vector2i(1, 1)], {"id": &"door", "open": true}, "door: no inventory kept")
	assert_eq(world.container_at(Vector2i(2, 2)).slot_count(), 16, "chest gets its def's slot count")
	assert_eq(world.container_at(Vector2i(2, 2)).get_slot(0).count, 3)
	assert_null(world.container_at(Vector2i(2, 2)).get_slot(1))
	assert_eq(world.container_at(Vector2i(3, 3)).slot_count(), 16, "malformed contents: an empty chest")
	assert_eq(world.structures[Vector2i(4, 4)], {"id": &"wall"}, "old keys are dropped")
	assert_true(world.structure_blocks(Vector2i(4, 4)), "blocking comes from the def, not a saved key")
	assert_eq(world.floors.keys(), [Vector2i(1, 1)], "floors without a valid key or id are skipped")
	assert_eq(world.floor_at(Vector2i(1, 1)), &"floor")
	assert_eq(world.removed_nodes.keys(), [Vector2i(1, 2), Vector2i(3, 4)])
	var empty: WorldState = WorldState.from_dict({})
	assert_true(empty.floors.is_empty() and empty.removed_nodes.is_empty() and empty.structures.is_empty(),
			"old saves have no floors or removed nodes")


func test_int64_hex_round_trip() -> void:
	var int64_min: int = -9223372036854775807 - 1
	for v: int in [0, 1, -1, 42, 9223372036854775807, int64_min, -9007199254740993, 0x123456789abcdef]:
		var hex: String = SerialUtil.int64_to_hex(v)
		assert_eq(hex.length(), 16, "hex length for %d" % v)
		assert_eq(SerialUtil.int64_from_hex(hex), v, "round trip of %d" % v)
	assert_eq(SerialUtil.int64_to_hex(-1), "ffffffffffffffff")
	assert_eq(SerialUtil.int64_from_hex("not hex at all!!", 5), 5, "malformed gives fallback")


func test_vector_key_round_trip() -> void:
	for v: Vector2i in [Vector2i(0, 0), Vector2i(-5, 12), Vector2i(255, -1)]:
		assert_eq(SerialUtil.vec2i_from_key(SerialUtil.vec2i_key(v)), v)


func test_malformed_node_state_is_skipped() -> void:
	var world: WorldState = WorldState.from_dict({"node_state": {
		"1,2": {"hits_taken": 2.0, "depleted": true, "regrow_tick": 500.0},
		"bad": {"hits_taken": 1}, "3,4": "junk", "5,6": {"hits_taken": -3},
	}})
	assert_eq(world.node_state.size(), 2)
	assert_eq(world.node_state[Vector2i(1, 2)], {"hits_taken": 2, "depleted": true, "regrow_tick": 500})
	assert_eq(world.node_state[Vector2i(5, 6)], {"hits_taken": 0, "depleted": false, "regrow_tick": 0})
	assert_true(WorldState.from_dict({}).node_state.is_empty(), "old saves have no node_state")
	assert_eq(PlayerState.from_dict({}).action_cooldown_ticks, 0)

extends TestCase
## GameServer autoload: fixed 20 Hz stepping, catch-up cap and signal dispatch.
## Uses a fresh instance (not the running autoload) driven by calling _process directly.

const GameServerScript: GDScript = preload("res://src/game/autoload/game_server.gd")

var _server: Node
var _signals: Array = []


func before_each() -> void:
	_server = GameServerScript.new()
	_server.call("new_game", "", 1)
	_signals = []
	_server.connect("event", func(e: GameEvent) -> void: _signals.append(["event", e.type]))
	_server.connect("hotbar_changed", func(player_id: int, index: int) -> void:
		_signals.append(["hotbar_changed", player_id, index]))
	_server.connect("phase_changed", func(phase: StringName) -> void: _signals.append(["phase_changed", phase]))
	_server.connect("day_started", func(day: int) -> void: _signals.append(["day_started", day]))
	_server.connect("command_rejected", func(player_id: int, command: StringName, reason: String) -> void:
		_signals.append(["command_rejected", player_id, command, reason.is_empty()]))
	_server.connect("position_corrected", func(player_id: int, position: Vector2) -> void:
		_signals.append(["position_corrected", player_id, position]))
	_server.connect("player_fainted", func(player_id: int) -> void: _signals.append(["player_fainted", player_id]))
	_server.connect("player_respawned", func(player_id: int, position: Vector2) -> void:
		_signals.append(["player_respawned", player_id, position]))
	_server.connect("starving_started", func(player_id: int) -> void: _signals.append(["starving_started", player_id]))


func after_each() -> void:
	_server.free()


func _state() -> GameState:
	return _server.get("state")


func test_steps_at_fixed_rate() -> void:
	_server.call("_process", 0.049)
	assert_eq(_state().tick, 0, "less than one step of time: no tick")
	_server.call("_process", 0.002)
	assert_eq(_state().tick, 1, "accumulated time gives one tick")
	_server.call("_process", 0.1)
	assert_eq(_state().tick, 3)


func test_catch_up_is_capped() -> void:
	_server.call("_process", 10.0)
	assert_eq(_state().tick, 5, "at most 5 steps per frame")
	_server.call("_process", 0.0)
	assert_eq(_state().tick, 5, "the rest of the backlog is dropped")


func test_command_signals() -> void:
	_server.call("submit", SelectHotbarCommand.new(4))
	_server.call("submit", SelectHotbarCommand.new(9))
	_server.call("_process", 0.05)
	assert_eq(_state().players[1].hotbar_index, 4)
	assert_eq(_signals, [
		["event", &"hotbar_changed"], ["hotbar_changed", 1, 4],
		["event", &"command_rejected"], ["command_rejected", 1, &"select_hotbar", false],
	])


func test_clock_signals() -> void:
	_state().clock.tick_in_day = ClockState.TICKS_PER_DAY - 1 # 04:59:59.95
	_server.call("_process", 0.05)
	assert_eq(_signals, [
		["event", &"day_started"], ["day_started", 2],
		["event", &"phase_changed"], ["phase_changed", ClockState.PHASE_DAWN],
	])


func test_move_rejection_signals() -> void:
	var player: PlayerState = _state().players[1]
	var start: Vector2 = player.position
	_server.call("submit", MoveCommand.new(start + Vector2(50, 0), Vector2i.RIGHT, false))
	_server.call("_process", 0.05)
	assert_eq(_signals, [
		["event", &"command_rejected"], ["command_rejected", 1, &"move", false],
		["event", &"position_corrected"], ["position_corrected", 1, start],
	])


func test_survival_signals() -> void:
	var player: PlayerState = _state().players[1]
	player.hunger = 0.0
	_server.call("_process", 0.05)
	assert_eq(_signals, [["event", &"starving_started"], ["starving_started", 1]])
	_signals.clear()
	player.hp = 0
	_server.call("_process", 0.05)
	assert_eq(_signals, [["event", &"player_fainted"], ["player_fainted", 1]])
	_signals.clear()
	player.faint_ticks_left = 1
	_server.call("_process", 0.05)
	assert_eq(_signals, [["event", &"player_respawned"], ["player_respawned", 1, player.spawn_point]])


func test_new_game_replaces_state() -> void:
	_server.call("_process", 0.05)
	_server.call("new_game", "", 77)
	assert_eq(_state().tick, 0)
	assert_eq(_state().world.seed, 77)


func test_item_and_gathering_signals() -> void:
	var got: Array = []
	_server.connect("node_hit", func(player_id: int, tile: Vector2i, node_id: StringName, hits: int, needed: int) -> void:
		got.append(["node_hit", player_id, tile, node_id, hits, needed]))
	_server.connect("node_depleted", func(tile: Vector2i, node_id: StringName, depleted_to: StringName) -> void:
		got.append(["node_depleted", tile, node_id, depleted_to]))
	_server.connect("node_regrown", func(tile: Vector2i, node_id: StringName) -> void:
		got.append(["node_regrown", tile, node_id]))
	_server.connect("items_gained", func(player_id: int, items: Dictionary) -> void:
		got.append(["items_gained", player_id, items]))
	_server.connect("gather_failed", func(player_id: int, tile: Vector2i, reason: String) -> void:
		got.append(["gather_failed", player_id, tile, reason]))
	_server.connect("item_used", func(player_id: int, item_id: StringName) -> void:
		got.append(["item_used", player_id, item_id]))
	_server.connect("inventory_changed", func(player_id: int) -> void: got.append(["inventory_changed", player_id]))
	var t: Vector2i = Vector2i(3, 4)
	var events: Array[GameEvent] = [
		GameEvent.new(&"node_hit", {"tile": t, "node_id": &"oak_tree", "hits_taken": 2, "hits_needed": 5}, 1),
		GameEvent.new(&"node_depleted", {"tile": t, "node_id": &"oak_tree", "depleted_to": &"stump"}, 1),
		GameEvent.new(&"node_regrown", {"tile": t, "node_id": &"oak_tree"}),
		GameEvent.new(&"items_gained", {"items": {"wood": 3}, "source": "gather"}, 1),
		GameEvent.new(&"gather_failed", {"tile": t, "node_id": &"rock", "reason": "needs pickaxe tier 1"}, 1),
		GameEvent.new(&"item_used", {"slot": 0, "item_id": &"berries", "hunger": 50.0, "hp": 100}, 1),
		GameEvent.new(&"inventory_changed", {}, 1),
	]
	_server.call("_dispatch", events)
	assert_eq(got, [
		["node_hit", 1, t, &"oak_tree", 2, 5],
		["node_depleted", t, &"oak_tree", &"stump"],
		["node_regrown", t, &"oak_tree"],
		["items_gained", 1, {"wood": 3}],
		["gather_failed", 1, t, "needs pickaxe tier 1"],
		["item_used", 1, &"berries"],
		["inventory_changed", 1],
	])


func test_drop_command_emits_inventory_changed() -> void:
	var player: PlayerState = _state().players[1]
	player.inventory.set_slot(0, ItemStack.new(&"wood", 2))
	_server.call("submit", DropItemCommand.new(0, 1))
	_server.call("_process", 0.05)
	assert_eq(_signals, [["event", &"inventory_changed"]])
	assert_eq(player.inventory.get_slot(0).count, 1)


func test_crafting_and_farming_signals() -> void:
	var got: Array = []
	_server.connect("item_crafted", func(player_id: int, recipe_id: StringName, times: int) -> void:
		got.append(["item_crafted", player_id, recipe_id, times]))
	_server.connect("tile_tilled", func(player_id: int, tile: Vector2i) -> void:
		got.append(["tile_tilled", player_id, tile]))
	_server.connect("crop_planted", func(player_id: int, tile: Vector2i, crop_id: StringName) -> void:
		got.append(["crop_planted", player_id, tile, crop_id]))
	_server.connect("crop_watered", func(player_id: int, tile: Vector2i, crop_id: StringName, uses_left: int) -> void:
		got.append(["crop_watered", player_id, tile, crop_id, uses_left]))
	_server.connect("crop_grew", func(tile: Vector2i, crop_id: StringName, stage: int) -> void:
		got.append(["crop_grew", tile, crop_id, stage]))
	_server.connect("crop_harvested", func(player_id: int, tile: Vector2i, crop_id: StringName, removed: bool) -> void:
		got.append(["crop_harvested", player_id, tile, crop_id, removed]))
	_server.connect("can_refilled", func(player_id: int, tile: Vector2i) -> void:
		got.append(["can_refilled", player_id, tile]))
	var t: Vector2i = Vector2i(3, 4)
	var events: Array[GameEvent] = [
		GameEvent.new(&"item_crafted", {"recipe_id": &"torch", "times": 2}, 1),
		GameEvent.new(&"tile_tilled", {"tile": t}, 1),
		GameEvent.new(&"crop_planted", {"tile": t, "crop_id": &"wheat"}, 1),
		GameEvent.new(&"crop_watered", {"tile": t, "crop_id": &"wheat", "uses_left": 4}, 1),
		GameEvent.new(&"crop_grew", {"tile": t, "crop_id": &"wheat", "stage": 1}),
		GameEvent.new(&"crop_harvested", {"tile": t, "crop_id": &"wheat", "removed": true}, 1),
		GameEvent.new(&"can_refilled", {"tile": t, "uses": 5}, 1),
	]
	_server.call("_dispatch", events)
	assert_eq(got, [
		["item_crafted", 1, &"torch", 2],
		["tile_tilled", 1, t],
		["crop_planted", 1, t, &"wheat"],
		["crop_watered", 1, t, &"wheat", 4],
		["crop_grew", t, &"wheat", 1],
		["crop_harvested", 1, t, &"wheat", true],
		["can_refilled", 1, t],
	])


func test_craft_command_through_the_server() -> void:
	var player: PlayerState = _state().players[1]
	player.inventory.set_slot(0, ItemStack.new(&"fiber", 3))
	_server.call("submit", CraftCommand.new(&"bandage"))
	_server.call("_process", 0.05)
	assert_eq(_signals, [["event", &"item_crafted"], ["event", &"inventory_changed"], ["event", &"xp_gained"]],
			"crafting XP last")
	assert_eq(player.inventory.count_of(&"bandage"), 1)


func test_base_building_signals() -> void:
	var got: Array = []
	_server.connect("structure_placed", func(player_id: int, tile: Vector2i, id: StringName) -> void:
		got.append(["structure_placed", player_id, tile, id]))
	_server.connect("structure_removed", func(player_id: int, tile: Vector2i, id: StringName) -> void:
		got.append(["structure_removed", player_id, tile, id]))
	_server.connect("door_toggled", func(tile: Vector2i, open: bool) -> void:
		got.append(["door_toggled", tile, open]))
	_server.connect("chest_opened", func(player_id: int, tile: Vector2i) -> void:
		got.append(["chest_opened", player_id, tile]))
	_server.connect("slept", func(player_id: int, day: int) -> void:
		got.append(["slept", player_id, day]))
	var t: Vector2i = Vector2i(3, 4)
	var events: Array[GameEvent] = [
		GameEvent.new(&"structure_placed", {"tile": t, "id": &"wall"}, 1),
		GameEvent.new(&"structure_removed", {"tile": t, "id": &"floor"}, 1),
		GameEvent.new(&"door_toggled", {"tile": t, "open": true}),
		GameEvent.new(&"chest_opened", {"tile": t}, 1),
		GameEvent.new(&"slept", {"day": 5}, 1),
	]
	_server.call("_dispatch", events)
	assert_eq(got, [
		["structure_placed", 1, t, &"wall"],
		["structure_removed", 1, t, &"floor"],
		["door_toggled", t, true],
		["chest_opened", 1, t],
		["slept", 1, 5],
	])


func test_enemy_ai_signals() -> void:
	var got: Array = []
	_server.connect("enemy_spawned", func(entity_id: int, def_id: StringName) -> void:
		got.append(["enemy_spawned", entity_id, def_id]))
	_server.connect("enemy_despawned", func(entity_id: int, reason: String) -> void:
		got.append(["enemy_despawned", entity_id, reason]))
	_server.connect("enemy_windup", func(entity_id: int, attack_id: StringName, ticks: int) -> void:
		got.append(["enemy_windup", entity_id, attack_id, ticks]))
	_server.connect("enemy_attacked", func(entity_id: int, attack_id: StringName) -> void:
		got.append(["enemy_attacked", entity_id, attack_id]))
	_server.connect("enemy_state_changed", func(entity_id: int, state: StringName) -> void:
		got.append(["enemy_state_changed", entity_id, state]))
	_server.connect("boss_defeated", func(def_id: StringName) -> void:
		got.append(["boss_defeated", def_id]))
	var events: Array[GameEvent] = [
		GameEvent.new(&"enemy_spawned", {"entity_id": 5, "def_id": &"wolf", "position": Vector2(1, 2), "pack": 5}),
		GameEvent.new(&"enemy_state_changed", {"entity_id": 5, "state": &"chase"}),
		GameEvent.new(&"enemy_windup", {"entity_id": 5, "attack_id": &"bite", "ticks": 8}),
		GameEvent.new(&"enemy_attacked", {"entity_id": 5, "attack_id": &"bite"}),
		GameEvent.new(&"enemy_despawned", {"entity_id": 6, "def_id": &"skeleton", "reason": "dawn"}),
		GameEvent.new(&"boss_defeated", {"def_id": &"forest_troll", "entity_id": 9}),
	]
	_server.call("_dispatch", events)
	assert_eq(got, [
		["enemy_spawned", 5, &"wolf"],
		["enemy_state_changed", 5, &"chase"],
		["enemy_windup", 5, &"bite", 8],
		["enemy_attacked", 5, &"bite"],
		["enemy_despawned", 6, "dawn"],
		["boss_defeated", &"forest_troll"],
	])


func test_progression_signals() -> void:
	var got: Array = []
	_server.connect("level_up", func(player_id: int, level: int, points: int) -> void:
		got.append(["level_up", player_id, level, points]))
	_server.connect("skill_unlocked", func(player_id: int, skill_id: StringName) -> void:
		got.append(["skill_unlocked", player_id, skill_id]))
	_server.connect("stat_spent", func(player_id: int, stat: StringName, value: int) -> void:
		got.append(["stat_spent", player_id, stat, value]))
	_server.connect("equipment_changed", func(player_id: int, slot: StringName, item_id: StringName) -> void:
		got.append(["equipment_changed", player_id, slot, item_id]))
	var events: Array[GameEvent] = [
		GameEvent.new(&"level_up", {"level": 2, "points": 3}, 1),
		GameEvent.new(&"skill_unlocked", {"skill_id": &"power_strike"}, 1),
		GameEvent.new(&"stat_spent", {"stat": &"vit", "value": 6, "points": 2}, 1),
		GameEvent.new(&"equipment_changed", {"slot": &"weapon", "item_id": &"iron_sword"}, 1),
		GameEvent.new(&"equipment_changed", {"slot": &"armor", "item_id": &""}, 1),
	]
	_server.call("_dispatch", events)
	assert_eq(got, [
		["level_up", 1, 2, 3],
		["skill_unlocked", 1, &"power_strike"],
		["stat_spent", 1, &"vit", 6],
		["equipment_changed", 1, &"weapon", &"iron_sword"],
		["equipment_changed", 1, &"armor", &""],
	])

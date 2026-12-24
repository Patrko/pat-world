extends TestCase
## Whole blood moons on generated worlds with a simple player: the first one is survivable
## from a wooden house with four traps and an iron sword, and without any preparation it is
## hard but does not wipe out the base. Prints what happened.

const SEEDS: Array[int] = [11, 42, 2024]

var _state: GameState
var _sim: Simulation
var _player: PlayerState


## The night of day 6 on the world of `world_seed`, the player on the first good place.
func _start(world_seed: int) -> Vector2i:
	_sim = Simulation.new_game(world_seed)
	_state = _sim.state
	_state.clock.day = 6
	_state.clock.tick_in_day = ClockState.ticks_at(20, 50)
	_state.world.events.moon_day = 6
	_state.world.events.weather_until = 1000000
	_player = _state.players[1]
	_player.level = 5
	_player.stats[&"str"] = 8
	var home: Vector2i = _find_site()
	_player.spawn_point = WorldMap.tile_to_world(home)
	_player.position = _player.spawn_point
	return home


## The free 9 x 9 tiles nearest to the start of the world (their middle).
func _find_site() -> Vector2i:
	var spawn: Vector2i = _state.world.map.spawn_tile
	for ring: int in 60:
		for y: int in range(spawn.y - ring, spawn.y + ring + 1):
			for x: int in range(spawn.x - ring, spawn.x + ring + 1):
				if maxi(absi(x - spawn.x), absi(y - spawn.y)) == ring and _is_free(Vector2i(x, y)):
					return Vector2i(x, y)
	return spawn


func _is_free(middle: Vector2i) -> bool:
	for y: int in range(-4, 5):
		for x: int in range(-4, 5):
			if Collision.is_tile_blocked(_state, middle + Vector2i(x, y)):
				return false
	return true


func _put(id: StringName, tile: Vector2i) -> void:
	Structures.place(_state, ContentDB.structure(id), tile, 1)


## A 7 x 7 wooden house with a door and a chest, a workbench and a bed in it.
func _house(home: Vector2i) -> void:
	for y: int in range(-3, 4):
		for x: int in range(-3, 4):
			if maxi(absi(x), absi(y)) == 3:
				_put(&"door" if Vector2i(x, y) == Vector2i(0, 3) else &"wall", home + Vector2i(x, y))
	_put(&"bed", home + Vector2i(-2, -2))
	_put(&"chest", home + Vector2i(2, -2))
	_put(&"workbench", home + Vector2i(1, -2))


## Four spike traps, one in front of each side of the house.
func _traps(home: Vector2i) -> void:
	for tile: Vector2i in [Vector2i(0, 4), Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, -4)]:
		_put(&"spike_trap", home + tile)


## The player stands in the house and hits what comes near; eats when hurt.
func _defend(home: Vector2i) -> void:
	var feet: Vector2 = Interaction.feet_center(_player.position)
	var nearest: EntityState = null
	for enemy: EntityState in Enemies.living(_state):
		if nearest == null or Enemies.body_center(enemy).distance_to(feet) < Enemies.body_center(nearest).distance_to(feet):
			nearest = enemy
	var goal: Vector2 = WorldMap.tile_to_world(home)
	if nearest != null:
		var to: Vector2 = Enemies.body_center(nearest) - feet
		if to.length() <= 30.0 and EnemyAI.has_line_of_sight(_state, feet, feet + to):
			if _player.action_cooldown_ticks <= 0 and _player.stamina > 8.0:
				_sim.submit(_by_player(AttackCommand.new(to)))
			goal = _player.position
	if _player.hp < 45 and _player.inventory.has(&"bandage"):
		for slot: int in _player.inventory.slot_count():
			var stack: ItemStack = _player.inventory.get_slot(slot)
			if stack != null and stack.item_id == &"bandage":
				_sim.submit(_by_player(UseItemCommand.new(slot)))
				break
	var motion: Vector2 = (goal - _player.position).limit_length(
			MoveCommand.speed(false, false, StatusEffects.speed_factor(_player)) / float(ClockState.TICKS_PER_SECOND))
	if goal.distance_to(_player.position) > 4.0:
		_sim.submit(_by_player(MoveCommand.new(
				Collision.move_and_slide(_state, _player.position, motion, Collision.PLAYER_BOX), Vector2i.DOWN)))


func _by_player(cmd: Command) -> Command:
	cmd.player_id = 1
	return cmd


## Runs the night; returns {faints, kills, broken, built (left), least_hp, chest, most}.
func _run_night(home: Vector2i) -> Dictionary:
	var out: Dictionary = {"faints": 0, "kills": 0, "broken": 0, "least_hp": _player.hp, "chest": false, "most": 0, "kinds": {}}
	var before: int = _state.world.structures.size()
	for i: int in 6000:
		if not _player.fainted:
			_defend(home)
		for e: GameEvent in _sim.step():
			match e.type:
				&"player_fainted":
					out["faints"] += 1
				&"enemy_killed":
					out["kills"] += 1
					var kind: StringName = e.data["def_id"]
					out["kinds"][kind] = out["kinds"].get(kind, 0) + 1
				&"structure_destroyed":
					out["broken"] += 1
				&"blood_moon_survived":
					out["chest"] = true
		out["least_hp"] = mini(out["least_hp"], _player.hp)
		out["most"] = maxi(out["most"], Enemies.living(_state).size())
		if _state.clock.day == 7:
			break
	out["built"] = float(before - out["broken"]) / float(before) if before > 0 else 1.0
	return out


func test_a_wooden_house_with_traps_and_an_iron_sword() -> void:
	for world_seed: int in SEEDS:
		var home: Vector2i = _start(world_seed)
		_house(home)
		_traps(home)
		_player.inventory.set_slot(0, ItemStack.new(&"iron_sword", 1))
		_player.inventory.set_slot(1, ItemStack.new(&"bandage", 6))
		var night: Dictionary = _run_night(home)
		print("    blood moon, prepared, seed %d: %s" % [world_seed, night])
		assert_eq(night["faints"], 0, "seed %d" % world_seed)
		assert_true(night["chest"], "seed %d: the reward" % world_seed)
		assert_true(night["kills"] >= 3, "seed %d: it was a real night" % world_seed)


func test_without_preparation() -> void:
	for world_seed: int in SEEDS:
		var home: Vector2i = _start(world_seed)
		_house(home)
		_player.level = 2
		_player.stats[&"str"] = 5
		_player.inventory.set_slot(0, ItemStack.new(&"wooden_sword", 1))
		var night: Dictionary = _run_night(home)
		print("    blood moon, unprepared, seed %d: %s" % [world_seed, night])
		assert_true(night["least_hp"] < 80, "seed %d: it hurts" % world_seed)
		assert_true(night["built"] >= 0.5, "seed %d: at least half of the base stands" % world_seed)


func test_hiding_with_traps_and_a_wooden_sword() -> void:
	for world_seed: int in SEEDS:
		var home: Vector2i = _start(world_seed)
		_house(home)
		_traps(home)
		_player.inventory.set_slot(0, ItemStack.new(&"wooden_sword", 1))
		_player.inventory.set_slot(1, ItemStack.new(&"bandage", 6))
		var night: Dictionary = _run_night(home)
		print("    blood moon, traps and a wooden sword, seed %d: %s" % [world_seed, night])
		assert_true(night["chest"], "seed %d" % world_seed)


func test_fighting_outside_with_iron_gear() -> void:
	for world_seed: int in SEEDS:
		var home: Vector2i = _start(world_seed)
		_player.inventory.set_slot(0, ItemStack.new(&"iron_sword", 1))
		_player.inventory.set_slot(1, ItemStack.new(&"bandage", 6))
		_player.equipment[&"armor"] = &"iron_armor"
		_player.equipment[&"shield"] = &"iron_shield"
		var night: Dictionary = _run_night(home)
		print("    blood moon, iron gear in the open, seed %d: %s" % [world_seed, night])
		assert_true(night["chest"], "seed %d" % world_seed)

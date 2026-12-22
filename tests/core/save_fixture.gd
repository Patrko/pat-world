class_name SaveFixture
extends RefCounted
## A populated game for the save/load tests (task 20): world seed 42 with placed
## structures (walls, door opened, chest with contents, campfire, torch, floor,
## workbench, bed), tilled/planted/watered soil, a chopped tree, dropped ground items,
## killed enemies (loot, XP), quests active and done, NPCs found, enemies in the middle
## of their AI (one winding up) at about 04:00, so the continuation crosses dawn, and
## the trader on the map. Built with commands where the rules allow it; the
## quest/NPC/trader/enemy bookkeeping is written directly.
##
## `problems` lists every setup step that did not happen (a test asserts it is empty).

const WORLD_SEED: int = 42

var sim: Simulation
var state: GameState
var player: PlayerState
var problems: Array[String] = []
var chest_tile: Vector2i = Vector2i.ZERO
var door_tile: Vector2i = Vector2i.ZERO
var crop_tiles: Array[Vector2i] = []
var setup_ticks: int = 0


func _init() -> void:
	sim = Simulation.new_game(WORLD_SEED)
	state = sim.state
	player = state.players[1]
	# Sturdy enough to survive the night spawns while the base goes up.
	player.stats[&"vit"] = 40
	player.stats[&"def"] = 20
	player.max_hp = Progression.max_hp_for(40)
	player.hp = player.max_hp
	for item: Array in [[&"wood", 40], [&"stone", 25], [&"berries", 6], [&"fiber", 9], [&"arrow", 14]]:
		player.inventory.add(item[0], item[1])
	player.equipment[&"weapon"] = &"stone_sword"
	_build()
	_farm()
	_chop()
	_drop_and_kill()
	_story()
	_night_fight()
	_trader()
	setup_ticks = state.tick


## Puts `item_id` in hotbar slot 0 and selects it.
func hold(item_id: StringName, count: int = 1, data: Dictionary = {}) -> void:
	player.inventory.set_slot(0, ItemStack.new(item_id, count, data))
	player.hotbar_index = 0


func steps(n: int) -> void:
	for i: int in n:
		sim.step()


func _wait_cooldown() -> void:
	var guard: int = 0
	while player.action_cooldown_ticks > 0 and guard < 100:
		sim.step()
		guard += 1


## Submits `cmd`, steps once and records a problem when it was rejected.
func apply(cmd: Command, label: String) -> Array[GameEvent]:
	sim.submit(cmd)
	var events: Array[GameEvent] = sim.step()
	for e: GameEvent in events:
		if e.type == &"command_rejected" and e.player_id == player.id:
			problems.append("%s rejected: %s" % [label, e.data.get("reason", "")])
	return events


## Teleports the player next to the first tile (spiral around the spawn) for which
## `make_cmd.call(tile)` validates, facing it, and applies the command. Returns the
## tile, or a far-away tile when none was found (recorded in problems).
func act_somewhere(make_cmd: Callable, label: String, exclude: Array[Vector2i] = []) -> Vector2i:
	_wait_cooldown()
	var spawn: Vector2i = state.world.map.spawn_tile
	for radius: int in range(2, 30):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var tile: Vector2i = spawn + Vector2i(dx, dy)
				if exclude.has(tile):
					continue
				var stand: Vector2 = LairBoss.feet_on_tile(tile + Vector2i.LEFT, Collision.PLAYER_BOX)
				if Collision.is_box_blocked(state, stand, Collision.PLAYER_BOX):
					continue
				var before: Vector2 = player.position
				player.position = stand
				player.facing = Vector2i.RIGHT
				var cmd: Command = make_cmd.call(tile)
				if cmd.validate(state).is_empty():
					apply(cmd, label)
					return tile
				player.position = before
	problems.append("%s: no tile found" % label)
	return Vector2i(-999, -999)


func _place(item_id: StringName, exclude: Array[Vector2i] = []) -> Vector2i:
	hold(item_id)
	return act_somewhere(func(t: Vector2i) -> Command: return PlaceStructureCommand.new(t), "place %s" % item_id,
			exclude)


func _build() -> void:
	var a: Vector2i = _place(&"wall")
	_place(&"wall", [a + Vector2i.RIGHT])
	door_tile = _place(&"door")
	_wait_cooldown()
	player.position = LairBoss.feet_on_tile(door_tile + Vector2i.LEFT, Collision.PLAYER_BOX)
	apply(InteractCommand.new(door_tile), "open door")
	chest_tile = _place(&"chest")
	_place(&"campfire")
	_place(&"torch")
	_place(&"floor")
	_place(&"workbench")
	_place(&"bed")
	var contents: Inventory = state.world.container_at(chest_tile)
	if contents == null:
		problems.append("no chest")
		return
	contents.set_slot(0, ItemStack.new(&"wood", 12))
	contents.set_slot(5, ItemStack.new(&"iron_ore", 3))
	contents.set_slot(9, ItemStack.new(&"watering_can_full", 1, {"uses": 2.0}))


func _farm() -> void:
	hold(&"hoe")
	var tilled: Array[Vector2i] = []
	for i: int in 3:
		tilled.append(act_somewhere(func(t: Vector2i) -> Command: return TillCommand.new(t), "till", tilled))
	hold(&"wheat_seeds", 4)
	for i: int in 2:
		crop_tiles.append(act_somewhere(func(t: Vector2i) -> Command: return PlantCommand.new(t), "plant", crop_tiles))
	hold(&"watering_can_full", 1, {"uses": 5.0})
	act_somewhere(func(t: Vector2i) -> Command:
		if state.world.crops.has(t):
			return WaterCommand.new(t)
		return SelectHotbarCommand.new(99), "water")


func _chop() -> void:
	hold(&"stone_axe")
	var tree: Vector2i = act_somewhere(func(t: Vector2i) -> Command:
		if String(state.world.live_node_at(t)).contains("tree"):
			return GatherCommand.new(t)
		return SelectHotbarCommand.new(99), "chop")
	for i: int in 30:
		if state.world.is_node_depleted(tree):
			break
		_wait_cooldown()
		apply(GatherCommand.new(tree), "chop again")
	if not state.world.is_node_depleted(tree):
		problems.append("tree not felled")


func _drop_and_kill() -> void:
	_wait_cooldown()
	var berries: int = -1
	for i: int in Inventory.SIZE:
		var stack: ItemStack = player.inventory.get_slot(i)
		if stack != null and stack.item_id == &"berries":
			berries = i
	apply(DropItemCommand.new(berries, 2), "drop berries")
	hold(&"stone_sword")
	var kills: int = 0
	for def_id: StringName in [&"slime", &"wolf"]:
		_wait_cooldown()
		var center: Vector2 = Interaction.feet_center(player.position)
		var radius: float = ContentDB.enemy(def_id).body_radius_px
		var enemy: EntityState = Enemies.spawn(state, def_id,
				center + Vector2(14.0, Enemies.box_for_radius(radius).y * 0.5))
		enemy.hp = 1
		for e: GameEvent in apply(AttackCommand.new(Vector2.RIGHT), "attack %s" % def_id):
			if e.type == &"enemy_killed":
				kills += 1
	if kills != 2:
		problems.append("killed %d of 2 enemies" % kills)


func _story() -> void:
	player.quests.completed[&"hermit_firewood"] = true
	var started: int = 0
	for quest_id: StringName in ContentDB.quest_ids():
		if started < 3 and Quests.start_check(state, player.id, quest_id).is_empty():
			Quests.start(state, player.id, quest_id)
			started += 1
	if started == 0:
		problems.append("no quest started")
	for npc_id: StringName in [&"hermit", &"smith"]:
		var npc: EntityState = Npcs.entity_of(state, npc_id)
		if npc == null:
			problems.append("no %s" % npc_id)
		else:
			Npcs.mark_found(state, player, npc)


## The wandering trader stands near the base (it leaves on the next tick: it is past
## dusk; both games must agree on that too).
func _trader() -> void:
	var anchor: Vector2i = TraderSystem.anchor_tile(state)
	var tile: Vector2i = TraderSystem.pick_tile(state, anchor, state.rng.stream(&"test_setup"))
	if tile == TraderSystem.NO_TILE:
		problems.append("no trader tile")
		return
	Npcs.spawn(state, Npcs.TRADER, tile)
	state.npcs[Npcs.TRADER].schedule_day = state.clock.day


## Night falls (04:00 is the night's end): enemies around the player engage; the save
## is taken while one of them winds up.
func _night_fight() -> void:
	state.clock.tick_in_day = ClockState.ticks_at(3, 50)
	var center: Vector2 = Interaction.feet_center(player.position)
	for spawn: Array in [[&"slime", Vector2(60, 10)], [&"wolf", Vector2(-50, 40)], [&"goblin", Vector2(30, -70)],
			[&"skeleton", Vector2(-70, -30)]]:
		# The first free spot around the player at that distance.
		var offset: Vector2 = spawn[1]
		for turn: int in 8:
			var pos: Vector2 = (center + offset.rotated(turn * PI / 4.0)).round()
			if not Collision.is_box_blocked(state, pos, Enemies.box_for_radius(ContentDB.enemy(spawn[0]).body_radius_px)):
				Enemies.spawn(state, spawn[0], pos)
				break
	for i: int in 400:
		sim.step()
		for enemy: EntityState in Enemies.living(state):
			if EnemyAI.state_of(enemy) == EnemyAI.STATE_WINDUP:
				return
	problems.append("no enemy winding up")

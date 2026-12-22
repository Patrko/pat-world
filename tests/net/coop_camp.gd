class_name CoopCamp
extends RefCounted
## Worlds for the co-op tests (task 27a): a camp around the spawn point with everything the
## bots (CoopBot) use, and a well-developed big world. Changes the state directly, so
## only before the world is opened.

const CHEST_ITEMS: Array[Array] = [
	[&"stone_axe", 1], [&"stone_axe", 1], [&"stone_pickaxe", 1], [&"stone_pickaxe", 1], [&"iron_sword", 1],
	[&"stone_sword", 1], [&"bow", 1], [&"arrow", 40], [&"hammer", 1], [&"hammer", 1], [&"wall", 60], [&"torch", 20],
	[&"fence", 40], [&"floor", 60], [&"hoe", 1], [&"wheat_seeds", 30], [&"iron_shield", 1], [&"wooden_shield", 1],
	[&"bread", 20], [&"bandage", 10], [&"coin", 90], [&"wood", 80], [&"stone", 80], [&"leather_armor", 1],
]


## Camp near the spawn tile: two chests, stations, beds, a field, NPCs with a shop, ground
## items, and enemies around it. `fight`: with enemies (and their spawning).
static func prepare(state: GameState, fight: bool) -> void:
	var c: Vector2i = state.world.map.spawn_tile
	var world: WorldState = state.world
	for dy: int in range(-7, 8):
		for dx: int in range(-10, 11):
			if world.map.nodes.has(c + Vector2i(dx, dy)):
				world.removed_nodes[c + Vector2i(dx, dy)] = true
	for i: int in 2:
		var tile: Vector2i = c + Vector2i(-2 + i * 4, -3)
		world.structures[tile] = WorldState.make_structure_entry(&"chest")
		var chest: Inventory = world.container_at(tile)
		for k: int in mini(CHEST_ITEMS.size(), chest.slot_count()):
			var item: StringName = CHEST_ITEMS[k][0]
			chest.set_slot(k, ItemStack.new(item, CHEST_ITEMS[k][1]))
	for i: int in 4:
		world.structures[c + Vector2i(-6 + i * 4, 5)] = WorldState.make_structure_entry(&"bed")
	world.structures[c + Vector2i(-6, -3)] = WorldState.make_structure_entry(&"workbench")
	world.structures[c + Vector2i(-8, -3)] = WorldState.make_structure_entry(&"furnace")
	world.structures[c + Vector2i(7, -3)] = WorldState.make_structure_entry(&"campfire")
	world.structures[c + Vector2i(7, 0)] = WorldState.make_structure_entry(&"door")
	for i: int in 6:
		var tile: Vector2i = c + Vector2i(-9, -2 + i)
		world.tile_overrides[tile] = Terrain.TILLED_DRY
		world.crops[tile] = WorldState.make_crop_entry(&"wheat", 1, 0, true)
	for i: int in 24:
		var item: StringName = [&"wood", &"stone", &"berries", &"fiber"][i % 4]
		GroundItems.spawn(state, item, 3, WorldMap.tile_to_world(c + Vector2i(-6 + i % 12, 1 + i / 12)))
	# Money for everybody, where they stand when they trade.
	for i: int in 12:
		GroundItems.spawn(state, &"coin", 25, WorldMap.tile_to_world(c + Vector2i(2 + i % 6, 3 + i / 6)))
	var npcs: Array[EntityState] = Npcs.all(state)
	var at: int = 0
	for npc: EntityState in npcs:
		var def: NpcDef = Npcs.def_of(npc)
		if def != null and at < 3 and not def.shop.is_empty():
			npc.position = WorldMap.tile_to_world(c + Vector2i(3 + at * 2, 3))
			at += 1
	state.players[1].inventory.set_slot(0, ItemStack.new(&"stone_sword", 1))
	world.enemy_spawning = fight
	if fight:
		for i: int in 8:
			var kind: StringName = [&"slime", &"wolf", &"goblin", &"slime"][i % 4]
			var pos: Vector2 = Presence.free_spot(state, WorldMap.tile_to_world(c)
					+ Vector2.from_angle(TAU * float(i) / 8.0) * 16.0 * 24.0)
			var enemy: EntityState = Enemies.spawn(state, kind, pos)
			EnemyAI.init_ai(enemy, pos, 0, _rng(i), 0)


## About what 50 hours of play leave behind, spread over the map.
static func develop(state: GameState) -> void:
	var rng: RandomNumberGenerator = _rng(1)
	var world: WorldState = state.world
	var kinds: Array[StringName] = [&"wall", &"wall", &"wall", &"door", &"torch", &"campfire", &"workbench", &"fence"]
	var placed: int = 0
	while placed < 2000:
		var tile: Vector2i = _tile(state, rng)
		var id: StringName = kinds[rng.randi_range(0, kinds.size() - 1)] if placed >= 60 else &"chest"
		world.structures[tile] = WorldState.make_structure_entry(id)
		if id == &"chest":
			var chest: Inventory = world.container_at(tile)
			for i: int in chest.slot_count():
				chest.set_slot(i, ItemStack.new(&"wood", 10 + i))
		placed += 1
	for i: int in 1500:
		world.floors[_tile(state, rng)] = &"floor"
	for i: int in 600:
		world.node_state[_tile(state, rng)] = WorldState.make_node_entry(3, true, 100000)
		var tile: Vector2i = _tile(state, rng)
		if not world.structures.has(tile):
			world.tile_overrides[tile] = Terrain.TILLED_DRY
			world.crops[tile] = WorldState.make_crop_entry(&"wheat", 1, 0, false)
	for i: int in 60:
		GroundItems.spawn(state, &"wood", 3, WorldMap.tile_to_world(_tile(state, rng)))


static func _tile(state: GameState, rng: RandomNumberGenerator) -> Vector2i:
	var spawn: Vector2i = state.world.map.spawn_tile
	while true:
		var tile: Vector2i = Vector2i(rng.randi_range(5, state.world.map.width - 6),
				rng.randi_range(5, state.world.map.height - 6))
		if maxi(absi(tile.x - spawn.x), absi(tile.y - spawn.y)) > 12:
			return tile
	return spawn


static func _rng(rng_seed: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = rng_seed
	return rng

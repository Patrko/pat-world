class_name CoopLand
extends RefCounted
## Worlds for the co-op tests of version 2.0 (CoopBrain plays in them): a camp with every
## item, every kind of structure, tamed animals, NPCs next door and four strong characters,
## at one of the places where something happens. Changes the state directly, so only before
## the world is opened.
##
##   village  by the farmer's house: animals, NPCs, trees, a pond to fish in
##   beach    by the fisher's hut: water and sand
##   moon     the village on the evening of a blood moon
##   wastes   by the dragon's nest
##   snow     in the north, before a night with meteors
##   dawn     the village just before a new day, on which everything that takes days is done:
##            crops, an egg, honey, quests, friendships, levels, soil nobody used

const PLACES: Array[StringName] = [&"village", &"beach", &"moon", &"wastes", &"snow", &"dawn"]
const PLAYERS: int = 4
## Tamed animals of the camp: [id, count].
const FARM: Array[Array] = [[&"chicken", 2], [&"cow", 2], [&"sheep", 2], [&"pig", 2], [&"horse", 5]]
const WILD: Array[StringName] = [&"chicken", &"chicken", &"pig", &"cow", &"sheep", &"rabbit", &"deer", &"penguin", &"horse", &"rabbit"]
## What everybody carries from the start.
const KIT: Array[Array] = [
	[&"iron_sword", 1], [&"iron_axe", 1], [&"iron_pickaxe", 1], [&"hammer", 1], [&"hoe", 1], [&"fishing_rod", 1],
	[&"crossbow", 1], [&"grapple_hook", 1], [&"bomb", 20], [&"feather_arrow", 40], [&"arrow", 40], [&"mana_crystal", 20], [&"sapling", 10],
	[&"carrot", 20], [&"wheat", 20], [&"bread", 20], [&"bandage", 10], [&"wood", 50], [&"stone", 50], [&"coin", 90],
]
const TOOL_SPOTS: Array[StringName] = [&"workbench", &"furnace", &"campfire", &"cauldron"]


## Everything above. The players 2 to 4 wait as friends who were there before.
static func prepare(state: GameState, place: StringName) -> Vector2i:
	var world: WorldState = state.world
	var center: Vector2i = _center(state, place)
	_clear(state, center)
	_build(state, center)
	_live(state, center)
	for player_id: int in range(1, PLAYERS + 1):
		var player: PlayerState = _player(state, player_id, center)
		if player_id == GameState.OWNER_ID:
			state.players[player_id] = player
		else:
			player.name = "Friend %d" % player_id
			state.away_players[player_id] = player
	_neighbours(state, center)
	var events: WorldEvents = world.events
	match place:
		&"moon":
			state.clock.tick_in_day = ClockState.ticks_at(19, 30)
			events.moon_day = state.clock.day
		&"wastes":
			events.difficulty = Difficulty.HARD
			# Hurt already, so that a test sees the end of the fight.
			LairBoss.check_spawn(state)
			var dragon: EntityState = LairBoss.living_boss(state, &"dragon")
			if dragon != null:
				dragon.hp = ceili(float(dragon.hp) / 6.0)
		&"snow":
			state.clock.day = maxi(state.clock.day, Meteors.FIRST_DAY)
			state.clock.tick_in_day = ClockState.ticks_at(ClockState.NIGHT_HOUR) - 400
			events.meteor_rolled_day = state.clock.day
			Meteors.announce(state, state.rng.stream(Meteors.RNG_STREAM))
		&"beach":
			events.weather = &"storm"
			events.weather_until = state.clock.total_ticks() + ClockState.TICKS_PER_DAY / 2
		&"dawn":
			_almost_done(state, center)
	return center


## One minute before dawn of day 4, and what takes days takes only that long any more.
static func _almost_done(state: GameState, center: Vector2i) -> void:
	var world: WorldState = state.world
	state.clock.day = 3
	state.clock.tick_in_day = ClockState.TICKS_PER_DAY - 1200
	world.farm_day = 3
	for tile: Vector2i in world.crops.keys():
		var def: CropDef = ContentDB.crop(world.crops[tile]["crop_id"])
		world.crops[tile] = WorldState.make_crop_entry(def.id, def.final_stage() - 1, def.days_per_stage - 1, tile.x % 4 != 0)
	for i: int in 5:
		var tile: Vector2i = center + Vector2i(i, -6)
		if Farming.is_tillable_terrain(world.terrain_at(tile)) and not world.structures.has(tile):
			world.tile_overrides[tile] = Terrain.TILLED_DRY
			world.tilled_idle_days[tile] = Farming.TILLED_REVERT_DAYS - 1
	# One egg that is warm for almost a day already, and one that gets warm now.
	for i: int in 2:
		var tile: Vector2i = _free(state, center + Vector2i(4 + i * 3, -4))
		world.put_structure(tile, WorldState.make_structure_entry(&"dragon_egg"))
		world.eggs[tile] = Pets.make_egg(1 + i, state.clock.total_ticks() - Pets.HATCH_TICKS + 1500 if i == 0 else -1)
		world.put_structure(_free(state, tile + Vector2i(1, 0)), WorldState.make_structure_entry(&"campfire"))
	for tile: Vector2i in world.structures.keys():
		var def: StructureDef = world.structure_def_at(tile)
		if def != null and def.interact == StructureDef.INTERACT_COLLECT:
			world.structures[tile][WorldState.KEY_STOCK] = 2
	var rained_on: Dictionary = WorldState.make_structure_entry(&"campfire")
	rained_on[WorldState.KEY_OUT] = 1
	world.put_structure(_free(state, center + Vector2i(6, -3)), rained_on)
	for enemy: EntityState in Enemies.living(state):
		enemy.data[Elites.KEY_ELITE] = Elites.VAMPIRE
		enemy.hp = ceili(float(enemy.hp) / 2.0)
	for player: PlayerState in state.players.values() + state.away_players.values():
		var skills: Array[StringName] = ContentDB.skill_ids()
		player.level = maxi(ContentDB.skill(skills[player.id % skills.size()]).unlock_level - 1, 1)
		player.xp = Progression.xp_to_next(player.level) - 5
		for npc_id: StringName in ContentDB.npc_ids():
			player.bonds[npc_id] = NpcBond.new()
			player.bonds[npc_id].friendship = Friendship.POINTS_PER_HEART * (1 + player.id) - 2
		for quest_id: StringName in ContentDB.quest_ids():
			if state.players.has(player.id) and Quests.start_check(state, player.id, quest_id).is_empty():
				Quests.start(state, player.id, quest_id)
				var objectives: Array[Dictionary] = ContentDB.quest(quest_id).objectives
				for i: int in objectives.size():
					Quests.set_progress(player, quest_id, i, QuestDef.objective_count(objectives[i]))


static func _center(state: GameState, place: StringName) -> Vector2i:
	var map: WorldMap = state.world.map
	match place:
		&"beach":
			return map.dwellings[&"fisher"].get_center() + Vector2i(0, 9)
		&"wastes":
			return _open_ground(map, WorldMap.world_to_tile(LairBoss.home_center(state, WorldGen.LAIR_DRAGON_NEST)), 20)
		&"snow":
			var best: Vector2i = map.spawn_tile
			for y: int in range(20, map.height / 2, 4):
				for x: int in range(30, map.width - 30, 4):
					var tile: Vector2i = Vector2i(x, y)
					if map.terrain_at(tile) == Terrain.SNOW and map.terrain_at(tile + Vector2i(10, 6)) == Terrain.SNOW \
							and map.terrain_at(tile - Vector2i(10, 6)) == Terrain.SNOW \
							and (best == map.spawn_tile or tile.distance_squared_to(map.spawn_tile) < best.distance_squared_to(map.spawn_tile)):
						best = tile
			return best
	return map.dwellings[&"farmer"].get_center() + Vector2i(0, 10)


## The middle of the nearest place with room for the camp at least `away` tiles from `from`.
static func _open_ground(map: WorldMap, from: Vector2i, away: int) -> Vector2i:
	var reachable: PackedByteArray = Treasure.reachable_tiles(map)
	for ring: int in range(away, 60):
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1, 1 if absi(dy) == ring else 2 * ring):
				var center: Vector2i = from + Vector2i(dx, dy)
				var good: bool = true
				for y: int in range(-7, 9, 3):
					for x: int in range(-11, 12, 3):
						var tile: Vector2i = center + Vector2i(x, y)
						good = good and map.in_bounds(tile) and Terrain.is_land(map.terrain_at(tile)) \
								and not map.is_footprint(tile)
				if good and reachable[map.index_of(center)] != 0:
					return center
	return from


## Flat free ground around the camp, whatever was there: soil is not in the list of what can
## change, so water stays (the camp works around it).
static func _clear(state: GameState, center: Vector2i) -> void:
	for dy: int in range(-7, 9):
		for dx: int in range(-11, 12):
			var tile: Vector2i = center + Vector2i(dx, dy)
			if state.world.map.nodes.has(tile):
				state.world.removed_nodes[tile] = true


static func _build(state: GameState, center: Vector2i) -> void:
	var world: WorldState = state.world
	var stacks: Array[ItemStack] = _everything()
	var chests: int = ceili(float(stacks.size()) / 32.0)
	for i: int in chests:
		var tile: Vector2i = _free(state, center + Vector2i(-9 + i * 2, -5))
		world.put_structure(tile, WorldState.make_structure_entry(&"big_chest"))
		var chest: Inventory = world.container_at(tile)
		for k: int in chest.slot_count():
			if i * 32 + k < stacks.size():
				chest.set_slot(k, stacks[i * 32 + k])
	for i: int in TOOL_SPOTS.size():
		world.put_structure(_free(state, center + Vector2i(-9 + i * 2, -2)), WorldState.make_structure_entry(TOOL_SPOTS[i]))
	for i: int in PLAYERS:
		world.put_structure(_free(state, center + Vector2i(2 + i * 2, 5)), WorldState.make_structure_entry(&"bed"))
	# One of everything that does something.
	var at: int = 0
	for id: StringName in ContentDB.structure_ids():
		var def: StructureDef = ContentDB.structure(id)
		if def.layer != StructureDef.LAYER_OBJECT or def.needs_wall or TOOL_SPOTS.has(id) or id == &"bed" or id == &"moon_chest" \
				or (def.work.is_empty() and def.interact == StructureDef.INTERACT_NONE and def.container_slots == 0):
			continue
		for copy: int in 2 if [&"teleporter", &"ballista", &"cannon"].has(id) else 1:
			var tile: Vector2i = _free(state, center + Vector2i(-10 + at % 11 * 2, 0 + at / 11 * 2))
			at += 1
			var entry: Dictionary = WorldState.make_structure_entry(id)
			if def.has_owner():
				entry[WorldState.KEY_OWNER] = 1 + copy
			if id == &"teleporter":
				entry[WorldState.KEY_LINK] = 0
			world.put_structure(tile, entry)
			var box: Inventory = world.container_at(tile)
			if box != null and not def.container_accepts.is_empty():
				box.add(def.container_accepts[0], 20)
			if id == &"dragon_egg":
				world.eggs[tile] = Pets.make_egg(2, -1)
				world.put_structure(_free(state, tile + Vector2i(1, 0)), WorldState.make_structure_entry(&"campfire"))
	world.put_structure(_free(state, center + Vector2i(-7, 8)), WorldState.make_structure_entry(&"sprinkler"))
	for i: int in 8:
		var tile: Vector2i = center + Vector2i(-10 + i, 7)
		if Farming.is_tillable_terrain(world.terrain_at(tile)) and not world.structures.has(tile):
			world.tile_overrides[tile] = Terrain.TILLED_DRY
			world.crops[tile] = WorldState.make_crop_entry(&"wheat", 1 + i % 2, 0, i % 2 == 0)


## 1 to 3 stacks of every item there is.
static func _everything() -> Array[ItemStack]:
	var out: Array[ItemStack] = []
	for id: StringName in ContentDB.item_ids():
		if id == Treasure.MAP_ITEM or id == &"moon_chest":
			continue
		var def: ItemDef = ContentDB.item(id)
		for i: int in 3 if def.max_stack > 1 and (not def.placeable.is_empty() or def.is_usable()) else 1:
			out.append(ItemStack.new(id, def.max_stack))
	return out


static func _live(state: GameState, center: Vector2i) -> void:
	var at: int = 0
	for entry: Array in FARM:
		for i: int in int(entry[1]):
			var pos: Vector2 = Presence.free_spot(state, WorldMap.tile_to_world(center + Vector2i(-8 + at, 9)))
			var animal: EntityState = Animals.spawn(state, entry[0], pos, 1 + i % PLAYERS)
			animal.data[Animals.KEY_SADDLED] = animal.def_id == &"horse" and i < 4
			animal.data[Animals.KEY_PRODUCT_DAYS] = 1.0
			at += 1
	for i: int in WILD.size():
		Animals.spawn(state, WILD[i], Presence.free_spot(state, WorldMap.tile_to_world(center)
				+ Vector2.from_angle(TAU * float(i) / float(WILD.size())) * 16.0 * 14.0))
	for i: int in 2:
		var wolf: EntityState = Animals.spawn(state, &"wolf", Presence.free_spot(state, WorldMap.tile_to_world(center)), 1 + i)
		wolf.data[Animals.KEY_STAY] = false
	for i: int in 6:
		var pos: Vector2 = Presence.free_spot(state, WorldMap.tile_to_world(center) + Vector2.from_angle(TAU * float(i) / 6.0) * 16.0 * 20.0)
		var enemy: EntityState = Enemies.spawn(state, [&"wolf", &"goblin", &"slime"][i % 3], pos)
		EnemyAI.init_ai(enemy, pos, 0, state.rng.stream(SpawnSystem.RNG_STREAM), state.tick)


## Level 24, everything learned, a good armor and the kit; two treasure maps near by.
static func _player(state: GameState, player_id: int, center: Vector2i) -> PlayerState:
	var player: PlayerState = state.players.get(player_id, null)
	if player == null:
		player = PlayerState.new(player_id)
	player.position = Presence.free_spot(state, WorldMap.tile_to_world(center + Vector2i(player_id, 2)))
	player.spawn_point = player.position
	player.level = 24
	player.xp = Progression.xp_to_next(24) - 150
	player.stat_points = 2
	player.stats = {&"str": 20, &"def": 25, &"vit": 40, &"agi": 20}
	player.max_hp = Progression.max_hp_for(player.stats[&"vit"])
	player.hp = player.max_hp
	player.max_stamina = Progression.max_stamina_for(player.stats[&"agi"])
	player.stamina = player.max_stamina
	player.equipment = {&"armor": &"dragon_armor", &"shield": &"iron_shield"}
	player.skill_slots.assign([&"whirlwind", &"meteor_strike"] if player_id % 2 == 1 else [&"shadow_step", &"lunge"])
	for i: int in KIT.size():
		player.inventory.set_slot(i, ItemStack.new(KIT[i][0], KIT[i][1]))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = player_id * 77 + state.world.seed
	for i: int in 2:
		for attempt: int in 60:
			var tile: Vector2i = center + Vector2i(rng.randi_range(-18, 18), rng.randi_range(-18, 18))
			if Treasure.is_good_tile(state, tile) and NpcPaths.is_free(state, tile):
				player.inventory.set_slot(22 + i, ItemStack.new(Treasure.MAP_ITEM, 1, {Treasure.KEY_TILE: [float(tile.x), float(tile.y)]}))
				break
	return player


## The NPCs who live far away spend their days in the camp.
static func _neighbours(state: GameState, center: Vector2i) -> void:
	var at: int = 0
	for npc_id: StringName in ContentDB.npc_ids():
		var entity: EntityState = Npcs.entity_of(state, npc_id)
		if entity == null or not state.npcs.has(npc_id) or state.npcs[npc_id].home_tile.distance_to(center) < 14.0:
			continue
		var tile: Vector2i = _free(state, center + Vector2i(-8 + at * 4, 11))
		at += 1
		state.npcs[npc_id].home_tile = tile
		entity.position = WorldMap.tile_to_world(tile)


## The free tile nearest to `tile`.
static func _free(state: GameState, tile: Vector2i) -> Vector2i:
	for ring: int in 12:
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				var at: Vector2i = tile + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == ring and NpcPaths.is_free(state, at) and not state.world.structures.has(at) \
						and not Terrain.is_water(state.world.terrain_at(at)) and state.world.node_id_at(at).is_empty():
					return at
	return tile

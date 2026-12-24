class_name HintRules
extends RefCounted
## The tutorial hints (SPEC 11.9): their texts, when each one fits the moment, and what the
## player does that makes it needless. Static and pure.
##
## wanted() asks about one hint; first_wanted() gives the first of TEXTS that fits and was
## not seen yet. DONE_BY says which events of the player settle a hint, shown or not. Texts
## name keys as KeyNames.fill() wants them.

const TREE: StringName = &"tree"
const NPC: StringName = &"npc"
const ANIMAL: StringName = &"animal"
const STUMP: StringName = &"stump"
const BUILD: StringName = &"build"
const NIGHT: StringName = &"night"
const COOKING: StringName = &"cooking"
const SAPLING: StringName = &"sapling"
const JOBS: StringName = &"jobs"
const GIFTS: StringName = &"gifts"
const FISHING: StringName = &"fishing"
const FRIENDS: StringName = &"friends"
const BLOOD_MOON: StringName = &"blood_moon"
const FIRE_OUT: StringName = &"fire_out"
const HEAT: StringName = &"heat"

## In the order they go when more than one fits.
const TEXTS: Dictionary[StringName, String] = {
	BLOOD_MOON: "Blood moon tonight! No bed helps. Be home by dusk, near walls and light.",
	FIRE_OUT: "Rain put this fire out. {interact} lights it again once it is dry. A roof helps.",
	NIGHT: "Night brings enemies. Stay near light and walls, or sleep in a bed until morning.",
	HEAT: "The hot ground makes you hungry fast. Wear something cool, or come at night.",
	TREE: "Stand at a tree and hold {interact} to chop wood.",
	ANIMAL: "An animal! Hunt it for meat or feed it to make a friend.",
	NPC: "Somebody lives here. Press {interact} to talk.",
	STUMP: "Dig out the stump with an axe ({interact}), or leave it: the tree grows back.",
	BUILD: "You have wood! {build_menu} shows what you can build.",
	COOKING: "Raw food? Stand at a campfire and press {crafting} to cook it.",
	SAPLING: "Hold the sapling and use {attack} on free grass to plant a tree.",
	JOBS: "Ask people for a small job. It pays coins and makes friends.",
	GIFTS: "Give people one gift a day. Friends sell for less.",
	FISHING: "Fish live here! Hold a rod and use {attack} on the water, and again when one bites.",
	FRIENDS: "Friends can play in your world: press {pause} and choose Open to friends.",
}
## Event type -> hints it settles when it is the player's own.
const DONE_BY: Dictionary[StringName, Array] = {
	&"node_depleted": [TREE],
	&"dialogue_opened": [NPC],
	&"animal_fed": [ANIMAL],
	&"animal_tamed": [ANIMAL],
	&"animal_killed": [ANIMAL],
	&"stump_removed": [STUMP],
	&"structure_placed": [BUILD],
	&"slept": [NIGHT],
	&"sapling_planted": [SAPLING],
	&"job_taken": [JOBS],
	&"gift_given": [GIFTS],
	&"fishing_started": [FISHING],
	&"blood_moon_survived": [BLOOD_MOON],
	&"campfire_lit": [FIRE_OUT],
}
## What somebody who comes back to a world after START_DAYS knows already.
const BASICS: Array[StringName] = [TREE, NPC, ANIMAL, BUILD, NIGHT]
const START_DAYS: int = 4

const TREE_TILES: int = 3
const NEAR_TILES: float = 4.0
const FIGHT_TILES: float = 7.0
const BUILD_WOOD: int = 10
const FRIENDS_DAY: int = 2


## The first hint that fits now and is not in `seen`; &"" = none.
static func first_wanted(state: GameState, player: PlayerState, seen: Dictionary[StringName, bool]) -> StringName:
	for id: StringName in TEXTS:
		if not seen.has(id) and wanted(state, player, id):
			return id
	return &""


static func wanted(state: GameState, player: PlayerState, id: StringName) -> bool:
	var phase: StringName = state.clock.phase()
	match id:
		NIGHT:
			return (phase == ClockState.PHASE_DUSK or phase == ClockState.PHASE_NIGHT) and not BloodMoon.keeps_awake(state)
		BLOOD_MOON:
			return BloodMoon.nights_until(state) == 0 and not BloodMoon.is_active(state)
		FIRE_OUT:
			for tile: Vector2i in state.world.working_structures(StructureDef.WORK_FIRE):
				if Campfires.is_out(state.world, tile) and _tiles_to(player, WorldState.tile_center(tile)) <= NEAR_TILES:
					return true
			return false
		HEAT:
			return Heat.is_hot(state, player.id)
		TREE:
			return _node_near(state, player, false)
		STUMP:
			return _node_near(state, player, true)
		ANIMAL:
			for animal: EntityState in Animals.all(state):
				if not Animals.is_tamed(animal) and Animals.def_of(animal) != null and Animals.def_of(animal).is_tameable() \
						and _tiles_to(player, animal.position) <= NEAR_TILES:
					return true
			return false
		NPC:
			var stranger: EntityState = _npc_near(state, player)
			return stranger != null and not _has_met(player, stranger)
		JOBS:
			var giver: EntityState = _npc_near(state, player)
			return giver != null and _has_met(player, giver) and not Jobs.has_any(player) \
					and Jobs.status(state, player, giver.def_id) == Jobs.STATUS_AVAILABLE
		GIFTS:
			var friend: EntityState = _npc_near(state, player)
			return friend != null and _has_met(player, friend) and Friendship.can_gift_today(state, player, friend.def_id) \
					and not GiftModel.slots(player).is_empty()
		BUILD:
			return player.inventory.count_of(&"wood") >= BUILD_WOOD
		COOKING:
			return _has_raw_food(player)
		SAPLING:
			return player.inventory.has(&"sapling")
		FISHING:
			return _water_near(state, player)
		FRIENDS:
			return state.clock.day >= FRIENDS_DAY and phase == ClockState.PHASE_DAY and state.players.size() == 1 \
					and state.away_players.is_empty()
	return false


## The hints that event `e` of the player settles (DONE_BY); an emptied bush is no tree.
static func settled_by(e: GameEvent) -> Array:
	if e.type == &"node_depleted" and SerialUtil.to_string_name(e.data.get("depleted_to")) != NodeDef.DEPLETED_STUMP:
		return []
	return DONE_BY.get(e.type, [])


## No hint now: the player fights, sleeps, talks, trades, fishes or lies on the ground.
static func is_busy(state: GameState, player: PlayerState) -> bool:
	return player.fainted or player.hp <= 0 or player.sleeping or player.dialogue_npc != 0 or player.trading_npc != 0 \
			or player.fishing or NpcLife.enemy_near(state, player.position, FIGHT_TILES) != null


static func _tiles_to(player: PlayerState, position: Vector2) -> float:
	return player.position.distance_to(position) / float(WorldMap.TILE_SIZE)


static func _npc_near(state: GameState, player: PlayerState) -> EntityState:
	for npc: EntityState in Npcs.all(state):
		if _tiles_to(player, npc.position) <= NEAR_TILES:
			return npc
	return null


static func _has_met(player: PlayerState, npc: EntityState) -> bool:
	return player.bonds.has(npc.def_id) and player.bonds[npc.def_id].met


## A standing tree, or (`stump`) what is left of one, within TREE_TILES.
static func _node_near(state: GameState, player: PlayerState, stump: bool) -> bool:
	var at: Vector2i = WorldMap.world_to_tile(player.position)
	for y: int in range(at.y - TREE_TILES, at.y + TREE_TILES + 1):
		for x: int in range(at.x - TREE_TILES, at.x + TREE_TILES + 1):
			var tile: Vector2i = Vector2i(x, y)
			var def: NodeDef = ContentDB.node(state.world.node_id_at(tile))
			if def == null or def.tool_kind != &"axe" or def.stump_hits <= 0:
				continue
			if state.world.is_node_depleted(tile) == stump:
				return true
	return false


static func _water_near(state: GameState, player: PlayerState) -> bool:
	var at: Vector2i = WorldMap.world_to_tile(player.position)
	for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		for steps: int in [1, 2]:
			var tile: Vector2i = at + offset * steps
			if state.world.map.in_bounds(tile) and Terrain.is_water(state.world.map.terrain_at(tile)):
				return true
	return false


## True when the player carries something that a campfire recipe takes and that is raw.
static func _has_raw_food(player: PlayerState) -> bool:
	for i: int in player.inventory.slot_count():
		var stack: ItemStack = player.inventory.get_slot(i)
		if stack != null and String(stack.item_id).begins_with("raw_"):
			return true
	return false

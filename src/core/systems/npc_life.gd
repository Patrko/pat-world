class_name NpcLife
extends RefCounted
## The day of the dwelling NPCs (SPEC 11.8), used by NpcSystem. Static; the functions that
## change state say so. Randomness only from the stream NpcSystem hands in.
##
## live(), once per tick and NPC on the map, does the first that applies:
## 1. Busy (a player talks to it or has its shop open): it stands still and faces the
##    player with the lowest id, and lingers LINGER_TICKS after.
## 2. Called to the door by a knock: it stands in the doorway. After lingering it goes
##    back in, or, when its day has begun, steps outside.
## 3. An enemy within FLEE_TILES: `npc_emote` "alarm", then it runs to its door and goes
##    inside, whatever happens to the enemy. (A visitor has no door: flee() runs away.)
## 4. Looking at a player it waves to (look_at).
## 5. Its schedule (NpcDef.schedule): `work` walks from work spot to work spot and stays
##    WORK_MIN..WORK_MAX ticks at each; `door` stands in front of its door, as does work in
##    bad weather (Npcs.is_bad_weather); `inside` goes to the door and in.
##
## Inside (NpcState.inside) it has no body: `npc_went_inside` {npc_id, entity_id, position}.
## Every COME_OUT_EVERY ticks tick_inside() lets out who has somewhere to be and no enemy
## within SAFE_TILES of the door: `npc_came_out` {npc_id, entity_id, position}; a new entity.
##
## A knock on the door of somebody inside (KnockCommand): it comes to the doorway,
## `npc_knocked` {npc_id, entity_id, tile} and a normal talk opens (Dialogue.open). When
## its schedule says inside it was asleep: `npc_emote` "sleepy", is_woken() until it goes
## back in.
##
## Walking follows NpcPaths (searched at most once every PLAN_EVERY ticks per NPC, no two
## NPCs in the same tick). A goal out of reach means the nearest tile to it; after
## STUCK_LIMIT blocked steps an NPC is happy where it is, and goes in from there.
##
## EntityState.ai_state is one of the STATE_* ids and data["act"] is what it does at a work
## spot (NpcDef.spot_act), for views. Memory in EntityState.ai (JSON-native): KEY_*.

const FLEE_TILES: float = 5.0
## Nobody comes out while an enemy is within this many tiles of the door.
const SAFE_TILES: float = 9.0
const FLEE_CHECK_EVERY: int = 10
const COME_OUT_EVERY: int = 40
const LINGER_TICKS: int = 60
const WORK_MIN_TICKS: int = 400
const WORK_MAX_TICKS: int = 1000
const PLAN_EVERY: int = 8
const STUCK_LIMIT: int = 4
## How far a visitor runs.
const RUN_TILES: int = 6

const STATE_TALK: StringName = &"talk"
const STATE_WALK: StringName = &"walk"
const STATE_WORK: StringName = &"work"
const STATE_REST: StringName = &"rest"
const STATE_FLEE: StringName = &"flee"
const STATE_AWAKE: StringName = &"awake"
const DATA_ACT: String = "act"

const KEY_WAIT: String = "wait"
## Goal tile [x, y] of the walk, the tiles left [x, y, x, y...], blocked steps so far, and
## whether the walk is over.
const KEY_TO: String = "to"
const KEY_PATH: String = "path"
const KEY_STUCK: String = "stuck"
const KEY_ARRIVED: String = "arrived"
## Hour of the schedule entry it follows and the index in the entry's spots.
const KEY_ENTRY: String = "entry"
const KEY_SPOT: String = "spot"
const KEY_FLEE: String = "flee"
const KEY_LOOK: String = "look"
const KEY_LOOK_AT: String = "look_at"
## In the doorway after a knock / it was asleep.
const KEY_AT_DOOR: String = "at_door"
const KEY_WOKEN: String = "woken"


static func is_fleeing(npc: EntityState) -> bool:
	return npc != null and npc.ai.has(KEY_FLEE)


static func is_at_door(npc: EntityState) -> bool:
	return npc != null and npc.ai.has(KEY_AT_DOOR)


## True while the NPC is out of bed because of a knock.
static func is_woken(npc: EntityState) -> bool:
	return npc != null and npc.ai.has(KEY_WOKEN)


## Makes the NPC stop and look at player `player_id` for `ticks`. Changes state.
static func look_at(npc: EntityState, player_id: int, ticks: int) -> void:
	npc.ai[KEY_LOOK] = float(ticks)
	npc.ai[KEY_LOOK_AT] = float(player_id)


## The schedule entry of `def` for hour `hour` (NpcDef.schedule); empty without a schedule.
static func entry_at(def: NpcDef, hour: int) -> Dictionary:
	if def.schedule.is_empty():
		return {}
	var current: Dictionary = def.schedule[def.schedule.size() - 1]
	for entry: Dictionary in def.schedule:
		if NpcDef.entry_hour(entry) <= hour:
			current = entry
	return current


## What NPC `def` does now: NpcDef.DO_*; work in bad weather is DO_DOOR.
static func activity(state: GameState, def: NpcDef) -> StringName:
	var now: StringName = NpcDef.entry_do(entry_at(def, state.clock.hour()))
	return NpcDef.DO_DOOR if now == NpcDef.DO_WORK and Npcs.is_bad_weather(state) else now


## One tick of `npc`, number `index` of the NPCs on the map (class comment). Changes state.
static func live(state: GameState, npc: EntityState, def: NpcDef, index: int, rng: RandomNumberGenerator) -> Array[GameEvent]:
	npc.velocity = Vector2.ZERO
	npc.data.erase(DATA_ACT)
	if attend(state, npc):
		return []
	if is_at_door(npc):
		return _wait_at_door(state, npc, def)
	var events: Array[GameEvent] = watch(state, npc, index)
	if not is_fleeing(npc) and look(state, npc):
		return events
	var home: Vector2i = Npcs.home_tile_of(state, npc)
	var now: StringName = activity(state, def)
	if is_fleeing(npc) or now == NpcDef.DO_INSIDE:
		if walk(state, npc, def, home, index):
			events.append_array(go_inside(state, npc))
	elif now == NpcDef.DO_WORK:
		_work(state, npc, def, home, index, rng)
	elif walk(state, npc, def, home, index):
		npc.facing = Vector2i.DOWN
		npc.ai_state = STATE_REST
	return events


## Rule 1. True while the NPC is busy with a player. Changes state.
static func attend(state: GameState, npc: EntityState) -> bool:
	var players: Array[int] = Npcs.engaged_with(state, npc.id)
	if players.is_empty():
		return false
	npc.facing = NpcSystem.facing_toward(state.players[players[0]].position - npc.position, npc.facing)
	npc.ai_state = STATE_AWAKE if is_at_door(npc) else STATE_TALK
	look_at(npc, players[0], LINGER_TICKS)
	return true


## Rule 4. True while the NPC looks at somebody. Changes state.
static func look(state: GameState, npc: EntityState) -> bool:
	var left: int = SerialUtil.to_int(npc.ai.get(KEY_LOOK), 0)
	if left <= 0:
		return false
	npc.ai[KEY_LOOK] = float(left - 1)
	var player: PlayerState = state.players.get(SerialUtil.to_int(npc.ai.get(KEY_LOOK_AT), 0), null)
	if player != null:
		npc.facing = NpcSystem.facing_toward(player.position - npc.position, npc.facing)
	npc.ai_state = STATE_AWAKE if is_at_door(npc) else STATE_REST
	return true


## Rule 3: notices an enemy, now and then. Changes state.
static func watch(state: GameState, npc: EntityState, index: int) -> Array[GameEvent]:
	if is_fleeing(npc) or (state.tick + index) % FLEE_CHECK_EVERY != 0 or enemy_near(state, npc.position) == null:
		return []
	npc.ai[KEY_FLEE] = true
	npc.ai.erase(KEY_LOOK)
	npc.ai.erase(KEY_TO)
	return [Npcs.emote_event(npc, &"alarm")]


## The nearest living enemy within `tiles` of `position` (ties: lowest id), or null.
static func enemy_near(state: GameState, position: Vector2, tiles: float = FLEE_TILES) -> EntityState:
	var best: EntityState = null
	var best_distance: float = tiles * float(WorldMap.TILE_SIZE)
	for enemy: EntityState in Enemies.living(state):
		var distance: float = enemy.position.distance_to(position)
		if distance <= best_distance and (best == null or distance < best_distance):
			best = enemy
			best_distance = distance
	return best


## One tick of a visitor that runs from an enemy: away from it, until it got there. True
## while it runs. Changes state.
static func flee(state: GameState, npc: EntityState, def: NpcDef, index: int) -> bool:
	if not is_fleeing(npc):
		return false
	var home: Vector2i = Npcs.home_tile_of(state, npc)
	var goal: Vector2i = home
	if npc.ai.has(KEY_TO):
		goal = _tile_of(npc.ai[KEY_TO])
	else:
		var enemy: EntityState = enemy_near(state, npc.position)
		if enemy == null:
			npc.ai.erase(KEY_FLEE)
			return false
		var here: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(npc.position))
		goal = NpcPaths.away_from(state, here, WorldMap.world_to_tile(enemy.position), home, def.life_radius_tiles, RUN_TILES)
	if walk(state, npc, def, goal, index):
		npc.ai.erase(KEY_FLEE)
		npc.ai.erase(KEY_TO)
	return true


## Walks towards the middle of `goal` (class comment); True when the walk is over. Changes
## state.
static func walk(state: GameState, npc: EntityState, def: NpcDef, goal: Vector2i, index: int) -> bool:
	if not npc.ai.has(KEY_TO) or _tile_of(npc.ai[KEY_TO]) != goal:
		npc.ai[KEY_TO] = [float(goal.x), float(goal.y)]
		npc.ai.erase(KEY_PATH)
		npc.ai.erase(KEY_ARRIVED)
		npc.ai[KEY_STUCK] = 0.0
	if npc.ai.has(KEY_ARRIVED):
		return true
	npc.ai_state = STATE_FLEE if is_fleeing(npc) else STATE_WALK
	if not npc.ai.has(KEY_PATH):
		if (state.tick + index) % PLAN_EVERY != 0:
			return false
		var from: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(npc.position))
		var steps: Array = []
		for tile: Vector2i in NpcPaths.find(state, from, goal, Npcs.home_tile_of(state, npc), def.life_radius_tiles):
			steps.append_array([float(tile.x), float(tile.y)])
		npc.ai[KEY_PATH] = steps
	var path: Array = SerialUtil.to_array(npc.ai.get(KEY_PATH))
	if path.size() < 2:
		npc.ai[KEY_ARRIVED] = true
		return true
	var next: Vector2 = LairBoss.feet_on_tile(_tile_of(path), Collision.PLAYER_BOX)
	var speed: float = def.flee_speed_px if is_fleeing(npc) else def.wander_speed_px
	var moved: Vector2 = Collision.move_and_slide(state, npc.position, (next - npc.position).limit_length(speed),
			Collision.PLAYER_BOX)
	npc.velocity = moved - npc.position
	npc.facing = NpcSystem.facing_toward(npc.velocity, npc.facing)
	npc.position = moved
	if moved.is_equal_approx(next):
		npc.ai[KEY_PATH] = path.slice(2)
	elif npc.velocity.length_squared() < 0.0001:
		var stuck: int = SerialUtil.to_int(npc.ai.get(KEY_STUCK), 0) + 1
		npc.ai[KEY_STUCK] = float(stuck)
		npc.ai.erase(KEY_PATH)
		if stuck >= STUCK_LIMIT:
			npc.ai[KEY_ARRIVED] = true
			return true
	return false


static func _work(state: GameState, npc: EntityState, def: NpcDef, home: Vector2i, index: int,
		rng: RandomNumberGenerator) -> void:
	var entry: Dictionary = entry_at(def, state.clock.hour())
	var hour: int = NpcDef.entry_hour(entry)
	if SerialUtil.to_int(npc.ai.get(KEY_ENTRY), -1) != hour:
		npc.ai[KEY_ENTRY] = float(hour)
		npc.ai[KEY_SPOT] = 0.0
		npc.ai[KEY_WAIT] = float(rng.randi_range(WORK_MIN_TICKS, WORK_MAX_TICKS))
	var spots: Array = SerialUtil.to_array(entry.get("spots"))
	var at: int = SerialUtil.to_int(npc.ai.get(KEY_SPOT), 0) % spots.size()
	var spot: Dictionary = def.work_spots[SerialUtil.to_int(spots[at], -1)]
	if not walk(state, npc, def, home + NpcDef.spot_offset(spot), index):
		return
	npc.facing = NpcDef.spot_facing(spot)
	npc.ai_state = STATE_WORK
	npc.data[DATA_ACT] = String(NpcDef.spot_act(spot))
	var wait: int = SerialUtil.to_int(npc.ai.get(KEY_WAIT), 0)
	if wait > 0:
		npc.ai[KEY_WAIT] = float(wait - 1)
		return
	npc.ai[KEY_SPOT] = float((at + 1) % spots.size())
	npc.ai[KEY_WAIT] = float(rng.randi_range(WORK_MIN_TICKS, WORK_MAX_TICKS))


## Rule 2. Changes state.
static func _wait_at_door(state: GameState, npc: EntityState, def: NpcDef) -> Array[GameEvent]:
	if look(state, npc):
		return []
	if activity(state, def) == NpcDef.DO_INSIDE or enemy_near(state, npc.position) != null:
		return go_inside(state, npc)
	npc.ai.erase(KEY_AT_DOOR)
	npc.ai.erase(KEY_WOKEN)
	npc.position = LairBoss.feet_on_tile(Npcs.home_tile_of(state, npc), Collision.PLAYER_BOX)
	return []


## Takes `npc` off the map and into its house. Changes state.
static func go_inside(state: GameState, npc: EntityState) -> Array[GameEvent]:
	var events: Array[GameEvent] = Npcs.despawn(state, npc.def_id)
	state.npcs[npc.def_id].inside = true
	events.append(GameEvent.new(&"npc_went_inside", {"npc_id": npc.def_id, "entity_id": npc.id,
			"position": npc.position}))
	return events


## Lets NPCs out of their houses (class comment), in id order. Changes state.
static func tick_inside(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if state.tick % COME_OUT_EVERY != 0:
		return events
	for npc_id: StringName in ContentDB.npc_ids():
		var npc: NpcState = state.npcs.get(npc_id, null)
		if npc == null or not npc.inside or activity(state, ContentDB.npc(npc_id)) == NpcDef.DO_INSIDE:
			continue
		var home: Vector2i = npc.home_tile
		if enemy_near(state, LairBoss.feet_on_tile(home, Collision.PLAYER_BOX), SAFE_TILES) != null:
			continue
		var tile: Vector2i = _free_tile(state, home)
		if not NpcPaths.is_free(state, tile):
			continue
		var entity: EntityState = _bring_out(state, npc, LairBoss.feet_on_tile(tile, Collision.PLAYER_BOX))
		events.append(GameEvent.new(&"npc_came_out", {"npc_id": npc_id, "entity_id": entity.id,
				"position": entity.position}))
	return events


## The tile nearest to `home` (up to 2 away) where an NPC can stand; `home` when none is.
static func _free_tile(state: GameState, home: Vector2i) -> Vector2i:
	var best: Vector2i = home
	var best_distance: int = 0 if NpcPaths.is_free(state, home) else 1000
	for y: int in range(-2, 3):
		for x: int in range(-2, 3):
			var offset: Vector2i = Vector2i(x, y)
			if offset.length_squared() < best_distance and NpcPaths.is_free(state, home + offset):
				best = home + offset
				best_distance = offset.length_squared()
	return best


static func _bring_out(state: GameState, npc: NpcState, position: Vector2) -> EntityState:
	var home: Vector2i = npc.home_tile
	var entity: EntityState = Npcs.spawn(state, npc.def_id, home)
	entity.position = position
	npc.inside = false
	return entity


## The door tile of the house with `footprint`: the middle of its bottom row.
static func door_of(footprint: Rect2i) -> Vector2i:
	return WorldMap.entrance_tile(footprint) + Vector2i.UP


## The NPC inside the house whose door is on `tile`; &"" = no such door or nobody inside.
static func inside_at(state: GameState, tile: Vector2i) -> StringName:
	var map: WorldMap = state.world.map
	if map == null:
		return &""
	for npc_id: StringName in ContentDB.npc_ids():
		var home: StringName = ContentDB.npc(npc_id).home_dwelling
		if map.dwellings.has(home) and door_of(map.dwellings[home]) == tile:
			return npc_id if state.npcs.has(npc_id) and state.npcs[npc_id].inside else &""
	return &""


## "" when player `player_id` can knock on `tile`, else the reason. Pure.
static func knock_check(state: GameState, player_id: int, tile: Vector2i) -> String:
	var reason: String = Building.check_actor(state, player_id)
	if not reason.is_empty():
		return reason
	var player: PlayerState = state.players[player_id]
	if not Gathering.in_reach(player.position, tile):
		return "out of reach"
	var npc_id: StringName = inside_at(state, tile)
	if npc_id.is_empty():
		return "nobody is home"
	if ContentDB.dialogue(ContentDB.npc(npc_id).dialogue) == null:
		return "nothing to say"
	var feet: Vector2 = Interaction.feet_center(player.position)
	if feet.distance_to(Interaction.feet_center(doorway(state.npcs[npc_id]))) > Npcs.DIALOGUE_RANGE_PX:
		return "out of reach"
	return ""


## Position of an NPC that answers the door: in the doorway, its feet on the threshold.
static func doorway(npc: NpcState) -> Vector2:
	return WorldMap.tile_to_world(npc.home_tile) + Vector2(0.0, 1.0 - float(WorldMap.TILE_SIZE) * 0.5)


## Brings the NPC to the door and opens the talk (class comment). Call only when
## knock_check() returned "". Changes state.
static func knock(state: GameState, player_id: int, tile: Vector2i) -> Array[GameEvent]:
	var npc_id: StringName = inside_at(state, tile)
	var npc: NpcState = state.npcs[npc_id]
	var entity: EntityState = _bring_out(state, npc, doorway(npc))
	entity.ai[KEY_AT_DOOR] = true
	entity.ai_state = STATE_AWAKE
	var events: Array[GameEvent] = [GameEvent.new(&"npc_knocked", {"npc_id": npc_id, "entity_id": entity.id,
			"tile": tile}, player_id)]
	if activity(state, ContentDB.npc(npc_id)) == NpcDef.DO_INSIDE:
		entity.ai[KEY_WOKEN] = true
		events.append(Npcs.emote_event(entity, &"sleepy"))
	events.append_array(Dialogue.open(state, state.players[player_id], entity))
	return events


static func _tile_of(value: Variant) -> Vector2i:
	var pair: Array = SerialUtil.to_array(value)
	if pair.size() < 2:
		return Vector2i.ZERO
	return Vector2i(SerialUtil.to_int(pair[0], 0), SerialUtil.to_int(pair[1], 0))

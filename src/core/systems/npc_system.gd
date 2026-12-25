class_name NpcSystem
extends System
## NPCs on the map, every tick (SPEC 4.11). Randomness only from the RNG stream
## RNG_STREAM (`npc`).
##
## 1. Dialogues and shops: a player whose dialogue NPC is gone or farther than
##    Npcs.DIALOGUE_RANGE_PX, or who fainted, leaves it: `dialogue_closed` {npc}. The
##    same for an open shop: `shop_closed` {npc}.
## 2. Every NPC, in ascending entity id: a dwelling NPC lives its day (NpcLife). One
##    without a schedule (the trader) runs from enemies (NpcLife.flee) and wanders:
##    while a player talks to it or trades with it, it stands still facing the (lowest
##    id) player. Otherwise it waits (KEY_WAIT ticks), then
##    picks a goal: a random tile within NpcDef.wander_radius_tiles of its home tile
##    (each axis) whose box is free (one draw for x, one for y; a blocked pick waits
##    RETRY_TICKS); then walks there at NpcDef.wander_speed_px per tick with
##    Collision.move_and_slide. Reaching the goal or getting stuck ends the walk and
##    starts a wait of WAIT_MIN..WAIT_MAX ticks. Each axis only ever moves between the
##    current position and the goal, so it never leaves the box of home +- radius.
##    EntityState.velocity holds the last step, facing its main direction.
## 3. Found: every player within Npcs.FOUND_RADIUS_TILES of an NPC finds it
##    (Npcs.mark_found: `npc_found` once), or of the door of one who is inside.
## 4. Remarks and waves for players who come near (Barks), the jobs of a new day
##    (Jobs.draw_daily), and NPCs coming out of their houses (NpcLife.tick_inside).
##
## Wander memory lives in EntityState.ai (JSON-native values): KEY_WAIT (ticks),
## KEY_GOAL ([x, y] pixels; absent = no goal).

const RNG_STREAM: StringName = &"npc"
const KEY_WAIT: String = "wait"
const KEY_GOAL: String = "goal"
const WAIT_MIN_TICKS: int = 60
const WAIT_MAX_TICKS: int = 200
const RETRY_TICKS: int = 20


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player_ids: Array[int] = []
	player_ids.assign(state.players.keys())
	player_ids.sort()
	for player_id: int in player_ids:
		var player: PlayerState = state.players[player_id]
		if player.dialogue_npc != 0 and _is_away(state, player, player.dialogue_npc):
			events.append(Npcs.close_dialogue(player))
		if player.trading_npc != 0 and _is_away(state, player, player.trading_npc):
			events.append(Trading.close(player))
	Jobs.draw_daily(state)
	events.append_array(NpcLife.tick_inside(state))
	events.append_array(_find_inside(state, player_ids))
	var npcs: Array[EntityState] = Npcs.all(state)
	if npcs.is_empty():
		return events
	var rng: RandomNumberGenerator = state.rng.stream(RNG_STREAM)
	var radius: float = Npcs.FOUND_RADIUS_TILES * float(WorldMap.TILE_SIZE)
	for i: int in npcs.size():
		var npc: EntityState = npcs[i]
		var def: NpcDef = Npcs.def_of(npc)
		if def != null and not def.schedule.is_empty():
			events.append_array(NpcLife.live(state, npc, def, i, rng))
		else:
			if def != null and Npcs.engaged_with(state, npc.id).is_empty():
				events.append_array(NpcLife.watch(state, npc, i))
			wander(state, npc, rng, i)
		for player_id: int in player_ids:
			var player: PlayerState = state.players[player_id]
			if not player.found_npcs.has(npc.def_id) and Npcs.distance(player.position, npc) <= radius:
				events.append_array(Npcs.mark_found(state, player, npc))
	events.append_array(Barks.tick(state, Npcs.all(state), player_ids))
	return events


## True when `player` cannot go on talking to or trading with entity `npc_entity_id`.
static func _is_away(state: GameState, player: PlayerState, npc_entity_id: int) -> bool:
	var npc: EntityState = Npcs.npc_entity(state, npc_entity_id)
	return npc == null or player.fainted or not Npcs.in_dialogue_range(player, npc)


## Rule 3 for the NPCs inside their houses.
static func _find_inside(state: GameState, player_ids: Array[int]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var radius: float = Npcs.FOUND_RADIUS_TILES * float(WorldMap.TILE_SIZE)
	for npc_id: StringName in ContentDB.npc_ids():
		var npc: NpcState = state.npcs.get(npc_id, null)
		if npc == null or not npc.inside:
			continue
		var door: Vector2 = WorldMap.tile_to_world(npc.home_tile)
		for player_id: int in player_ids:
			var player: PlayerState = state.players[player_id]
			if not player.found_npcs.has(npc_id) and Interaction.feet_center(player.position).distance_to(door) <= radius:
				events.append_array(Npcs.mark_found_inside(player, npc))
	return events


## Rule 2 for one NPC without a schedule, number `index` on the map. Changes state.
static func wander(state: GameState, npc: EntityState, rng: RandomNumberGenerator, index: int = 0) -> void:
	npc.velocity = Vector2.ZERO
	if NpcLife.attend(state, npc):
		npc.ai.erase(KEY_GOAL)
		return
	var def: NpcDef = Npcs.def_of(npc)
	if def == null or NpcLife.flee(state, npc, def, index) or NpcLife.look(state, npc) or def.wander_radius_tiles <= 0:
		return
	npc.ai_state = NpcLife.STATE_REST
	var wait: int = SerialUtil.to_int(npc.ai.get(KEY_WAIT), 0)
	if wait > 0:
		npc.ai[KEY_WAIT] = float(wait - 1)
		return
	if not npc.ai.has(KEY_GOAL):
		var home: Vector2i = Npcs.home_tile_of(state, npc)
		var r: int = def.wander_radius_tiles
		var tile: Vector2i = home + Vector2i(rng.randi_range(-r, r), rng.randi_range(-r, r))
		var goal: Vector2 = LairBoss.feet_on_tile(tile, Collision.PLAYER_BOX)
		if Collision.is_box_blocked(state, goal, Collision.PLAYER_BOX):
			npc.ai[KEY_WAIT] = float(RETRY_TICKS)
			return
		npc.ai[KEY_GOAL] = SerialUtil.vec2_to(goal)
	var target: Vector2 = SerialUtil.vec2_from(npc.ai.get(KEY_GOAL), npc.position)
	var to_goal: Vector2 = target - npc.position
	var step: Vector2 = to_goal.limit_length(def.wander_speed_px)
	var moved: Vector2 = Collision.move_and_slide(state, npc.position, step, Collision.PLAYER_BOX)
	npc.velocity = moved - npc.position
	npc.position = moved
	if npc.velocity != Vector2.ZERO:
		npc.ai_state = NpcLife.STATE_WALK
		npc.facing = facing_toward(npc.velocity, npc.facing)
	if moved.is_equal_approx(target) or npc.velocity == Vector2.ZERO:
		npc.ai.erase(KEY_GOAL)
		npc.ai[KEY_WAIT] = float(rng.randi_range(WAIT_MIN_TICKS, WAIT_MAX_TICKS))


## Cardinal facing for direction `d` (the larger axis; `fallback` for zero).
static func facing_toward(d: Vector2, fallback: Vector2i) -> Vector2i:
	if d == Vector2.ZERO:
		return fallback
	if absf(d.x) >= absf(d.y):
		return Vector2i.RIGHT if d.x > 0.0 else Vector2i.LEFT
	return Vector2i.DOWN if d.y > 0.0 else Vector2i.UP

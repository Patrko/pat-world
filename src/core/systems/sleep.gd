class_name Sleep
extends RefCounted
## Sleeping in a bed (SPEC 4.3, 4.4), used by InteractCommand on a bed. check() is pure;
## apply() changes state.
##
## Allowed at dusk or night only, and only when no hostile entity (EntityState kind
## enemy) is within ENEMY_RADIUS_TILES tiles of the sleeper. Sleeping:
## 1. sets the spawn point to the walkable tile next to the bed (8 neighbours) nearest
##    to the sleeper (ties: NEIGHBOURS order); the sleeper's own position when none is
##    walkable;
## 2. advances the clock to the next WAKE_HOUR:00, emitting the events ClockSystem would
##    have emitted on the way, each once: `phase_changed` for each phase entered, and
##    `day_started` when the day counter increments (05:00). The day processing that
##    depends on the day counter (FarmingSystem, via WorldState.farm_day) runs on its
##    own in the same step, once; regrowth timers use ClockState.total_ticks(), so they
##    count the skipped time;
## 3. restores stamina to max;
## 4. emits `slept` {day} (the new day) for the sleeper.
##
## Multiplayer (later): skipping the night must wait until every player is sleeping;
## then the clock jumps once for all of them. For now one player sleeping is enough.

## Hostile entities within this many tiles prevent sleeping.
const ENEMY_RADIUS_TILES: float = 10.0
## The clock hour sleeping wakes up at.
const WAKE_HOUR: int = 6

const NEIGHBOURS: Array[Vector2i] = [
	Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT,
	Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1),
]


## "" when the player can sleep now (the bed itself is checked by InteractCommand),
## else the reason.
static func check(state: GameState, player_id: int) -> String:
	var phase: StringName = state.clock.phase()
	if phase != ClockState.PHASE_DUSK and phase != ClockState.PHASE_NIGHT:
		return "can only sleep at night"
	if enemy_nearby(state, state.players[player_id].position):
		return "enemies nearby"
	return ""


## True when an enemy entity is within ENEMY_RADIUS_TILES tiles of `pos`.
static func enemy_nearby(state: GameState, pos: Vector2) -> bool:
	var radius: float = ENEMY_RADIUS_TILES * float(WorldMap.TILE_SIZE)
	for entity_id: int in state.entities:
		var e: EntityState = state.entities[entity_id]
		if e.kind == EntityState.KIND_ENEMY and e.position.distance_to(pos) <= radius:
			return true
	return false


## Spawn point for a player at `player_position` sleeping in the bed on `bed_tile`
## (rule 1 of the class comment).
static func spawn_point_for(state: GameState, bed_tile: Vector2i, player_position: Vector2) -> Vector2:
	var best: Vector2 = player_position
	var best_distance: float = INF
	for offset: Vector2i in NEIGHBOURS:
		var tile: Vector2i = bed_tile + offset
		if Collision.is_tile_blocked(state, tile):
			continue
		var pos: Vector2 = WorldMap.tile_to_world(tile)
		var distance: float = pos.distance_to(player_position)
		if distance < best_distance:
			best = pos
			best_distance = distance
	return best


## Sleeps player `player_id` in the bed on `bed_tile` (rules 1-4). Call only when
## check() returned "".
static func apply(state: GameState, player_id: int, bed_tile: Vector2i) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	player.spawn_point = spawn_point_for(state, bed_tile, player.position)
	var events: Array[GameEvent] = advance_clock_to(state.clock, ClockState.ticks_at(WAKE_HOUR))
	player.stamina = player.max_stamina
	player.stamina_regen_delay_ticks = 0
	events.append(GameEvent.new(&"slept", {"day": state.clock.day}, player_id))
	return events


## Moves `clock` forward to the next time its tick_in_day equals `target_tick` (a full
## day when it already does) and returns the ClockSystem events for the way, in order:
## `phase_changed` {phase} for each phase entered and `day_started` {day} at the wrap.
## Changes `clock`.
static func advance_clock_to(clock: ClockState, target_tick: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var start: int = clock.tick_in_day
	var ticks: int = posmod(target_tick - start, ClockState.TICKS_PER_DAY)
	if ticks == 0:
		ticks = ClockState.TICKS_PER_DAY
	# Phase starts and the day wrap, as offsets from `start`; walk them in order.
	var marks: Array[int] = []
	for boundary: int in [ClockState.ticks_at(ClockState.DAWN_HOUR), ClockState.ticks_at(ClockState.DAY_HOUR),
			ClockState.ticks_at(ClockState.DUSK_HOUR), ClockState.ticks_at(ClockState.NIGHT_HOUR)]:
		var offset: int = posmod(boundary - start, ClockState.TICKS_PER_DAY)
		if offset == 0:
			offset = ClockState.TICKS_PER_DAY
		if offset <= ticks:
			marks.append(offset)
	marks.sort()
	for offset: int in marks:
		var t: int = posmod(start + offset, ClockState.TICKS_PER_DAY)
		if t == 0:
			clock.day += 1
			events.append(GameEvent.new(&"day_started", {"day": clock.day}))
		events.append(GameEvent.new(&"phase_changed", {"phase": ClockState.phase_at(t)}))
	clock.tick_in_day = posmod(start + ticks, ClockState.TICKS_PER_DAY)
	return events

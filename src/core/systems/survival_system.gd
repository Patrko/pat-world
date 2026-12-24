class_name SurvivalSystem
extends System
## SPEC 4.4: hunger, health and stamina per tick, plus fainting and respawn.
## Runs after ClockSystem; players are processed in ascending id order.
##
## For each player that is not fainted:
## - Hunger drains from 100 to 0 in HUNGER_EMPTY_TICKS; twice as fast on ticks the
##   player sprints (is_sprinting and moved this tick, see MoveCommand).
## - Hunger 0: 1 HP lost every STARVE_HP_INTERVAL_TICKS; `starving_started` once when
##   hunger reaches 0 (again only after it rose above 0).
## - Hunger > REGEN_MIN_HUNGER: 1 HP regained every REGEN_HP_INTERVAL_TICKS, up to max.
## - Sprinting costs SPRINT_STAMINA_PER_SECOND; at 0 stamina sprint stops. Stamina
##   regenerates STAMINA_REGEN_PER_SECOND once STAMINA_REGEN_DELAY_TICKS passed since
##   the last spend, at half rate while hunger < LOW_HUNGER.
## - Cold (Warmth.is_cold: on snow without warm clothing or a campfire): hunger drains and
##   stamina regenerates by the Warmth.COLD_* factors, on top of the ones above.
## - Hot (Heat.is_hot: in the Ember Wastes by day without cooling): hunger drains
##   Heat.HOT_HUNGER_MULTIPLIER times as fast.
## - HP <= 0 (from any source): the player faints (`player_fainted`).
## A fainted player ignores moves; after FAINT_TICKS it drops part of its inventory
## around the faint spot as ground items and respawns at its spawn point
## (`player_respawned` {position, dropped: entity ids}). Only inventory stacks drop:
## equipped items (PlayerState.equipment) always stay equipped.

const HUNGER_MAX: float = 100.0
## 1 in-game day (sleeping skips the night without draining it).
const HUNGER_EMPTY_TICKS: int = 14400
const HUNGER_PER_TICK: float = HUNGER_MAX / HUNGER_EMPTY_TICKS
const SPRINT_HUNGER_MULTIPLIER: float = 2.0
## Hunger below this snaps to 0, so float error cannot add a tick to the drain.
const HUNGER_EPSILON: float = 0.000001

## 2 s.
const STARVE_HP_INTERVAL_TICKS: int = 40
const REGEN_MIN_HUNGER: float = 50.0
## 4 s.
const REGEN_HP_INTERVAL_TICKS: int = 80

const SPRINT_STAMINA_PER_SECOND: float = 10.0
const STAMINA_REGEN_PER_SECOND: float = 15.0
## 1 s without spending before stamina regenerates.
const STAMINA_REGEN_DELAY_TICKS: int = 20
const LOW_HUNGER: float = 25.0
const LOW_HUNGER_REGEN_FACTOR: float = 0.5

## 3 s.
const FAINT_TICKS: int = 60
const RESPAWN_HP_FRACTION: float = 0.5
const RESPAWN_HUNGER: float = 50.0
## Share of the non-empty inventory stacks dropped on fainting (rounded up).
const DROP_FRACTION: float = 0.5
## Dropped stacks land on free tiles 1..2 tiles (Chebyshev) from the faint spot.
const DROP_RADIUS_MIN: int = 1
const DROP_RADIUS_MAX: int = 2
const RNG_STREAM: StringName = &"faint"

const _TPS: float = float(ClockState.TICKS_PER_SECOND)


## Spends `amount` stamina for an action (sprint, gathering swing, attack, dodge...).
## Returns false and spends nothing when the player is fainted, `amount` is negative
## or not finite, or the player has less than `amount`. A spend restarts the regen
## delay. Call from Commands or from Systems that run before SurvivalSystem, so the
## delay is the same whichever spends.
static func spend_stamina(player: PlayerState, amount: float) -> bool:
	if player.fainted or not is_finite(amount) or amount < 0.0:
		return false
	if amount == 0.0:
		return true
	if player.stamina < amount:
		return false
	player.stamina -= amount
	player.stamina_regen_delay_ticks = STAMINA_REGEN_DELAY_TICKS
	return true


## True when the player sprints this tick: sprint flag set and it moved this tick.
static func is_sprinting_now(state: GameState, player: PlayerState) -> bool:
	return player.is_sprinting and player.last_move_tick == state.tick


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var ids: Array[int] = []
	ids.assign(state.players.keys())
	ids.sort()
	for player_id: int in ids:
		var player: PlayerState = state.players[player_id]
		if player.fainted:
			player.faint_ticks_left -= 1
			if player.faint_ticks_left <= 0:
				events.append(respawn(state, player))
			continue
		if player.hp <= 0:
			events.append(faint(player))
			continue
		var sprinting: bool = is_sprinting_now(state, player)
		var cold: bool = Warmth.is_cold(state, player_id)
		_tick_hunger_and_health(player, sprinting, cold, Heat.is_hot(state, player_id), events)
		_tick_stamina(player, sprinting, cold)
		if player.hp <= 0:
			events.append(faint(player))
	return events


func _tick_hunger_and_health(player: PlayerState, sprinting: bool, cold: bool, hot: bool,
		events: Array[GameEvent]) -> void:
	var drain: float = HUNGER_PER_TICK * (SPRINT_HUNGER_MULTIPLIER if sprinting else 1.0)
	if cold:
		drain *= Warmth.COLD_HUNGER_MULTIPLIER
	if hot:
		drain *= Heat.HOT_HUNGER_MULTIPLIER
	player.hunger -= drain
	if player.hunger < HUNGER_EPSILON:
		player.hunger = 0.0
	if player.hunger <= 0.0:
		player.hp_regen_ticks = 0
		if not player.starving:
			player.starving = true
			player.starvation_ticks = 0
			events.append(GameEvent.new(&"starving_started", {}, player.id))
		player.starvation_ticks += 1
		if player.starvation_ticks >= STARVE_HP_INTERVAL_TICKS:
			player.starvation_ticks = 0
			player.hp -= 1
		return
	player.starving = false
	player.starvation_ticks = 0
	if player.hunger > REGEN_MIN_HUNGER and player.hp < player.max_hp:
		player.hp_regen_ticks += 1
		if player.hp_regen_ticks >= REGEN_HP_INTERVAL_TICKS:
			player.hp_regen_ticks = 0
			player.hp = mini(player.hp + 1, player.max_hp)
	else:
		player.hp_regen_ticks = 0


func _tick_stamina(player: PlayerState, sprinting: bool, cold: bool) -> void:
	if sprinting:
		var cost: float = SPRINT_STAMINA_PER_SECOND / _TPS
		if not spend_stamina(player, cost):
			# Not enough for a full tick of sprint: spend what is left.
			spend_stamina(player, player.stamina)
		if player.stamina <= 0.0:
			player.stamina = 0.0
			player.is_sprinting = false
	if player.stamina_regen_delay_ticks == 0:
		var rate: float = STAMINA_REGEN_PER_SECOND / _TPS
		if player.hunger < LOW_HUNGER:
			rate *= LOW_HUNGER_REGEN_FACTOR
		if cold:
			rate *= Warmth.COLD_STAMINA_REGEN_FACTOR
		player.stamina = minf(player.stamina + rate, player.max_stamina)
	player.stamina_regen_delay_ticks = maxi(player.stamina_regen_delay_ticks - 1, 0)


## Makes `player` faint now: HP 0, survival paused, respawn after FAINT_TICKS; any
## forced motion stops, the block drops and status effects end (without events). Returns `player_fainted` {position}. The
## one faint path: the tick above and Combat.damage_player() use it. Changes state.
static func faint(player: PlayerState) -> GameEvent:
	player.hp = 0
	Motion.stop(player)
	player.blocking = false
	player.effects.clear()
	player.fainted = true
	player.faint_ticks_left = FAINT_TICKS
	player.is_sprinting = false
	player.starving = false
	player.starvation_ticks = 0
	player.hp_regen_ticks = 0
	return GameEvent.new(&"player_fainted", {"position": player.position}, player.id)


## Ends `player`'s fainting now: drops part of the inventory (class comment) and puts it at
## its spawn point. The tick above does it after FAINT_TICKS, Presence.leave() for a player
## who leaves while fainted. Changes state.
static func respawn(state: GameState, player: PlayerState) -> GameEvent:
	var dropped: Array[int] = _drop_items(state, player)
	player.fainted = false
	player.faint_ticks_left = 0
	player.position = player.spawn_point
	player.hp = maxi(ceili(player.max_hp * RESPAWN_HP_FRACTION), 1)
	player.hunger = RESPAWN_HUNGER
	player.stamina = player.max_stamina
	player.stamina_regen_delay_ticks = 0
	player.is_sprinting = false
	player.starving = false
	player.starvation_ticks = 0
	player.hp_regen_ticks = 0
	return GameEvent.new(&"player_respawned",
			{"position": player.position, "dropped": dropped}, player.id)


## Moves about DROP_FRACTION of the player's non-empty inventory stacks to ground_item
## entities around the player's position. Equipment is never dropped. Returns the new
## entity ids.
static func _drop_items(state: GameState, player: PlayerState) -> Array[int]:
	var created: Array[int] = []
	var filled: Array[int] = []
	for i: int in Inventory.SIZE:
		var stack: ItemStack = player.inventory.get_slot(i)
		if stack != null and stack.count > 0 and not stack.item_id.is_empty():
			filled.append(i)
	if filled.is_empty():
		return created
	var rng: RandomNumberGenerator = state.rng.stream(RNG_STREAM)
	var drop_count: int = mini(ceili(filled.size() * DROP_FRACTION), filled.size())
	_shuffle(filled, rng)
	var chosen: Array[int] = filled.slice(0, drop_count)
	chosen.sort()
	var spot: Vector2i = WorldMap.world_to_tile(player.position - Vector2(0.0, Collision.PLAYER_BOX.y * 0.5))
	var tiles: Array[Vector2i] = _drop_tiles(state, spot)
	_shuffle(tiles, rng)
	for n: int in chosen.size():
		var slot: int = chosen[n]
		var stack: ItemStack = player.inventory.get_slot(slot)
		var tile: Vector2i = tiles[n % tiles.size()] if not tiles.is_empty() else spot
		var entity: EntityState = GroundItems.spawn(state, stack.item_id, stack.count, WorldMap.tile_to_world(tile), 0,
				stack.data)
		player.inventory.set_slot(slot, null)
		created.append(entity.id)
	return created


## Free tiles DROP_RADIUS_MIN..DROP_RADIUS_MAX tiles (Chebyshev) from `spot`, row by row.
static func _drop_tiles(state: GameState, spot: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dy: int in range(-DROP_RADIUS_MAX, DROP_RADIUS_MAX + 1):
		for dx: int in range(-DROP_RADIUS_MAX, DROP_RADIUS_MAX + 1):
			if maxi(absi(dx), absi(dy)) < DROP_RADIUS_MIN:
				continue
			var tile: Vector2i = spot + Vector2i(dx, dy)
			if not Collision.is_tile_blocked(state, tile):
				out.append(tile)
	return out


## Fisher-Yates shuffle in place with `rng`.
static func _shuffle(values: Array, rng: RandomNumberGenerator) -> void:
	for i: int in range(values.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = values[i]
		values[i] = values[j]
		values[j] = tmp

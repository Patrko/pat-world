class_name Pets
extends RefCounted
## Companions (SPEC 11.3): tamed animals whose AnimalDef.companion is set (wolf, baby
## dragon, penguin). Static; the functions that change state say so.
##
## - A companion follows its owner (one at a time; the others stay) and comes next to it when
##   it is more than TELEPORT_TILES away, or could not get closer than FAR_TILES for
##   FAR_TICKS. Told to stay (E), it stays around that place.
## - A fighter (AnimalDef.fight_power) attacks the enemies that are after its owner within
##   FIGHT_RADIUS_TILES of the owner. The owner gets the kill. `pet_attacked` {entity_id,
##   target, aim}. The raiders of a blood moon (RaidSystem) count as after the owner, and a
##   fighter that stays goes for those that come near its place.
## - Enemies' melee strikes also hit companions that stand in them (strike()): `pet_hit`
##   {entity_id, damage, hp_left}. Without health it lies down (`pet_fell` {entity_id}, state
##   AnimalSystem.STATE_DOWN) and gets up after DOWN_TICKS with half its health (`pet_got_up`
##   {entity_id}). It heals slowly by itself, and from its food.
## - An enemy whose kind is an AnimalDef.tamed_from_enemy (the wolf) can be tamed with that
##   def's food while it has less than WEAK_FRACTION of its health.
## - A `dragon_egg` structure that stands near a campfire (Warmth.is_near_campfire) for a
##   whole day without a break hatches into a `baby_dragon` of the player who placed it.
##   WorldState.eggs: tile -> {"owner": int, "warm_since": int}; warm_since is
##   ClockState.total_ticks(), -1 while it is cold.

const WEAK_FRACTION: float = 0.4
const TELEPORT_TILES: float = 20.0
const FAR_TILES: float = 8.0
## 8 s.
const FAR_TICKS: int = 160
const FOLLOW_STOP_PX: float = 26.0
const FIGHT_RADIUS_TILES: float = 9.0
const DEFEND_RADIUS_TILES: float = 7.0
## 45 s.
const DOWN_TICKS: int = 900
const HEAL_TICKS: int = 60
const HIT_INVULNERABLE_TICKS: int = 10

const EGG: StringName = &"dragon_egg"
const EGG_ANIMAL: StringName = &"baby_dragon"
const HATCH_TICKS: int = ClockState.TICKS_PER_DAY

const KEY_READY_TICK: String = "ready_tick"
const KEY_DOWN_UNTIL: String = "down_until"
const KEY_FAR_SINCE: String = "far_since"
const KEY_EGG_OWNER: String = "owner"
const KEY_EGG_WARM_SINCE: String = "warm_since"

const _TILE: float = float(WorldMap.TILE_SIZE)
const _TPS: float = float(ClockState.TICKS_PER_SECOND)
## Enemies in these states leave the owner alone.
const _PEACEFUL: Array[StringName] = [EnemyAI.STATE_IDLE, EnemyAI.STATE_WANDER, EnemyAI.STATE_RETURN]


static func is_down(pet: EntityState) -> bool:
	return pet.ai_state == AnimalSystem.STATE_DOWN


## The companion that follows player `player_id` now, or null (it may be down).
static func following(state: GameState, player_id: int) -> EntityState:
	for animal: EntityState in Animals.all(state):
		if Animals.owner_of(animal) == player_id and not Animals.is_staying(animal) \
				and Animals.def_of(animal) != null and Animals.def_of(animal).companion:
			return animal
	return null


## Tells companion `pet` to follow its owner (its other companions stay then) or to stay
## here: `pet_following` {entity_id, following}. Changes state.
static func set_following(state: GameState, pet: EntityState, follow: bool) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var owner: int = Animals.owner_of(pet)
	if follow:
		for other: EntityState in Animals.all(state):
			var def: AnimalDef = Animals.def_of(other)
			if other != pet and Animals.owner_of(other) == owner and not Animals.is_staying(other) \
					and def != null and def.companion:
				events.append_array(set_following(state, other, false))
	pet.data[Animals.KEY_STAY] = not follow
	if not follow:
		Animals.set_home(pet, pet.position)
	events.append(GameEvent.new(&"pet_following", {"entity_id": pet.id, "following": follow}, owner))
	return events


# --- Wild ones --------------------------------------------------------------------------

## The companion an enemy like `enemy` can become, or null.
static func def_for_enemy(enemy: EntityState) -> AnimalDef:
	for id: StringName in ContentDB.animal_ids():
		var def: AnimalDef = ContentDB.animal(id)
		if not def.tamed_from_enemy.is_empty() and def.tamed_from_enemy == enemy.def_id:
			return def
	return null


## True when `enemy` is weak enough to be tamed.
static func is_weak(enemy: EntityState) -> bool:
	var def: EnemyDef = Enemies.def_of(enemy)
	return def != null and enemy.hp > 0 and float(enemy.hp) < float(Enemies.max_hp(enemy)) * WEAK_FRACTION


## Turns weak `enemy` into `player`'s companion: `enemy_despawned` (reason "tamed"),
## `animal_spawned`, `animal_tamed`, `pet_following`. Changes state.
static func tame_enemy(state: GameState, player: PlayerState, enemy: EntityState) -> Array[GameEvent]:
	var def: AnimalDef = def_for_enemy(enemy)
	var events: Array[GameEvent] = [Enemies.despawn(state, enemy, "tamed")]
	var pet: EntityState = Animals.spawn(state, def.id, enemy.position)
	pet.hp = ceili(def.hp * 0.5)
	pet.facing = enemy.facing
	events.append(Animals.spawned_event(pet))
	events.append_array(Animals.tame(state, pet, player.id))
	return events


# --- Behaviour --------------------------------------------------------------------------

## One tick of companion `pet`. False when it only wanders around its place (AnimalSystem
## does that). Changes state.
static func act(state: GameState, pet: EntityState, def: AnimalDef, events: Array[GameEvent]) -> bool:
	if is_down(pet):
		pet.velocity = Vector2.ZERO
		if state.tick >= EnemyAI.get_int(pet, KEY_DOWN_UNTIL):
			pet.hp = ceili(def.hp * 0.5)
			pet.ai_state = AnimalSystem.STATE_IDLE
			events.append(GameEvent.new(&"pet_got_up", {"entity_id": pet.id}, Animals.owner_of(pet)))
		return true
	if (state.tick + pet.id) % HEAL_TICKS == 0:
		pet.hp = mini(pet.hp + 1, def.hp)
	var owner: PlayerState = state.players.get(Animals.owner_of(pet), null)
	if owner != null and Animals.is_staying(pet) and _defends(state, pet, def, owner, events):
		return true
	if owner == null or Animals.is_staying(pet) or Animals.is_baby(pet):
		return false
	if _is_lost(state, pet, owner):
		pet.position = Presence.free_spot(state, owner.position)
		pet.velocity = Vector2.ZERO
		pet.ai.erase(EnemyAI.KEY_PATH)
		EnemyAI.set_num(pet, KEY_FAR_SINCE, -1.0)
		events.append(GameEvent.new(&"pet_teleported", {"entity_id": pet.id, "position": pet.position}, owner.id))
	var step: float = maxf(def.follow_speed, def.flee_speed) / _TPS
	var enemy: EntityState = _enemy_for(state, pet, owner) if def.fight_power > 0 and not owner.fainted else null
	if enemy != null:
		_fight(state, pet, def, owner, enemy, step, events)
		return true
	if pet.ai_state == AnimalSystem.STATE_EAT and state.tick < EnemyAI.get_int(pet, AnimalSystem.KEY_UNTIL):
		return true
	AnimalSystem.walk_to(state, pet, owner.position, FOLLOW_STOP_PX, step, def.flying)
	pet.ai_state = AnimalSystem.STATE_FOLLOW if pet.velocity.length_squared() > 0.0001 else AnimalSystem.STATE_IDLE
	return true


## True when `pet` is too far from `owner`, or has been far for too long. Changes its
## memory.
static func _is_lost(state: GameState, pet: EntityState, owner: PlayerState) -> bool:
	var distance: float = pet.position.distance_to(owner.position)
	if distance > TELEPORT_TILES * _TILE:
		return true
	var since: int = EnemyAI.get_int(pet, KEY_FAR_SINCE, -1)
	if distance <= FAR_TILES * _TILE:
		if since >= 0:
			EnemyAI.set_num(pet, KEY_FAR_SINCE, -1.0)
		return false
	if since < 0:
		EnemyAI.set_num(pet, KEY_FAR_SINCE, float(state.tick))
		return false
	return state.tick - since >= FAR_TICKS


## A fighter told to stay fights the raiders of a blood moon that come near it. True when it
## does. Changes state.
static func _defends(state: GameState, pet: EntityState, def: AnimalDef, owner: PlayerState,
		events: Array[GameEvent]) -> bool:
	if not state.world.events.moon_active or def.fight_power <= 0 or Animals.is_baby(pet):
		return false
	var best: EntityState = null
	var best_distance: float = DEFEND_RADIUS_TILES * _TILE
	for enemy: EntityState in Enemies.living(state):
		var distance: float = enemy.position.distance_to(pet.position)
		if distance < best_distance and RaidSystem.is_raider(enemy) \
				and enemy.position.distance_to(Animals.home_of(pet)) <= FIGHT_RADIUS_TILES * _TILE:
			best = enemy
			best_distance = distance
	if best == null:
		return false
	_fight(state, pet, def, owner, best, maxf(def.follow_speed, def.flee_speed) / _TPS, events)
	return true


## The enemy nearest to `pet` that is after `owner` and near it, or null.
static func _enemy_for(state: GameState, pet: EntityState, owner: PlayerState) -> EntityState:
	var best: EntityState = null
	var best_distance: float = INF
	for enemy: EntityState in Enemies.living(state):
		if (EnemyAI.target_of(enemy) != owner.id or _PEACEFUL.has(enemy.ai_state)) and not RaidSystem.is_raider(enemy) \
				or enemy.position.distance_to(owner.position) > FIGHT_RADIUS_TILES * _TILE:
			continue
		var distance: float = enemy.position.distance_to(pet.position)
		if distance < best_distance:
			best = enemy
			best_distance = distance
	return best


static func _fight(state: GameState, pet: EntityState, def: AnimalDef, owner: PlayerState, enemy: EntityState,
		step: float, events: Array[GameEvent]) -> void:
	var from: Vector2 = Enemies.body_center(pet)
	var to: Vector2 = Enemies.body_center(enemy) - from
	if to.length() > def.fight_range_px + enemy.radius or not EnemyAI.has_line_of_sight(state, from, from + to):
		AnimalSystem.walk_to(state, pet, enemy.position, def.fight_range_px, step, def.flying)
		pet.ai_state = AnimalSystem.STATE_FIGHT
		return
	pet.velocity = Vector2.ZERO
	pet.ai_state = AnimalSystem.STATE_FIGHT
	var aim: Vector2 = to.normalized() if to.length_squared() > 0.0001 else Vector2(pet.facing)
	pet.facing = Combat.cardinal(aim)
	if state.tick < EnemyAI.get_int(pet, KEY_READY_TICK) or enemy.invulnerable_ticks > 0:
		return
	EnemyAI.set_num(pet, KEY_READY_TICK, float(state.tick + def.fight_cooldown_ticks))
	events.append(GameEvent.new(&"pet_attacked", {"entity_id": pet.id, "target": enemy.id, "aim": aim}, owner.id))
	events.append_array(Combat.hit_enemy(state, owner.id, enemy, power_of(def, owner), 0.0, aim))


## Attack power of a companion of `def`: it grows with its owner's level.
static func power_of(def: AnimalDef, owner: PlayerState) -> int:
	return def.fight_power + owner.level


## An enemy's melee strike (EnemyAISystem) hits the companions in the sector that are with
## their owner. Changes state.
static func strike(state: GameState, origin: Vector2, aim: Vector2, reach: float, arc: float,
		power: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for pet: EntityState in Animals.all(state):
		var def: AnimalDef = Animals.def_of(pet)
		if def == null or not def.companion or not Animals.is_tamed(pet) or Animals.is_staying(pet) or is_down(pet) \
				or pet.invulnerable_ticks > 0:
			continue
		if not Combat.sector_hits_circle(origin, aim, reach, arc, Enemies.body_center(pet), pet.radius):
			continue
		var roll: Dictionary = Combat.roll_damage(power, def.defense, 0.0, state.rng.stream(Combat.RNG_STREAM))
		var damage: int = roll["damage"]
		pet.hp = maxi(pet.hp - damage, 0)
		pet.invulnerable_ticks = HIT_INVULNERABLE_TICKS
		EnemyAI.set_num(pet, AnimalSystem.KEY_HIT_TICK, float(state.tick))
		events.append(GameEvent.new(&"pet_hit", {"entity_id": pet.id, "damage": damage, "hp_left": pet.hp},
				Animals.owner_of(pet)))
		if pet.hp <= 0:
			pet.ai_state = AnimalSystem.STATE_DOWN
			pet.velocity = Vector2.ZERO
			EnemyAI.set_num(pet, KEY_DOWN_UNTIL, float(state.tick + DOWN_TICKS))
			events.append(GameEvent.new(&"pet_fell", {"entity_id": pet.id}, Animals.owner_of(pet)))
	return events


# --- The egg ----------------------------------------------------------------------------

## Player `player_id` placed structure `structure_id` on `tile` (Structures.place):
## remembers an egg. Changes state.
static func on_placed(state: GameState, player_id: int, tile: Vector2i, structure_id: StringName) -> void:
	if structure_id == EGG:
		state.world.eggs[tile] = make_egg(player_id, -1)


static func make_egg(owner: int, warm_since: int) -> Dictionary:
	return {KEY_EGG_OWNER: owner, KEY_EGG_WARM_SINCE: warm_since}


## How far the egg on `tile` is, 0..1 (0 while it is cold). For views.
static func egg_progress(state: GameState, tile: Vector2i) -> float:
	var egg: Dictionary = state.world.eggs.get(tile, {})
	var since: int = SerialUtil.to_int(egg.get(KEY_EGG_WARM_SINCE), -1)
	if since < 0:
		return 0.0
	return clampf(float(state.clock.total_ticks() - since) / float(HATCH_TICKS), 0.0, 1.0)


## Looks after the eggs: `egg_warm` {tile, warm} when one gets warm or cold, and after a day
## `structure_removed` {tile, id} and `egg_hatched` {tile, entity_id, def_id} for the owner,
## with the events of a new companion. Changes state.
static func hatch(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var tiles: Array[Vector2i] = []
	tiles.assign(state.world.eggs.keys())
	tiles.sort()
	for tile: Vector2i in tiles:
		if state.world.structure_id_at(tile) != EGG:
			state.world.eggs.erase(tile)
			continue
		var egg: Dictionary = state.world.eggs[tile]
		var owner: int = SerialUtil.to_int(egg.get(KEY_EGG_OWNER), 0)
		var since: int = SerialUtil.to_int(egg.get(KEY_EGG_WARM_SINCE), -1)
		var warm: bool = Warmth.is_near_campfire(state, WorldState.tile_center(tile))
		if warm != (since >= 0):
			egg[KEY_EGG_WARM_SINCE] = state.clock.total_ticks() if warm else -1
			events.append(GameEvent.new(&"egg_warm", {"tile": tile, "warm": warm}, owner))
		elif warm and state.clock.total_ticks() - since >= HATCH_TICKS:
			state.world.eggs.erase(tile)
			state.world.structures.erase(tile)
			var def: AnimalDef = ContentDB.animal(EGG_ANIMAL)
			var pet: EntityState = Animals.spawn(state, EGG_ANIMAL,
					LairBoss.feet_on_tile(tile, Enemies.box_for_radius(def.body_radius_px)))
			events.append(GameEvent.new(&"structure_removed", {"tile": tile, "id": EGG}))
			events.append(GameEvent.new(&"egg_hatched",
					{"tile": tile, "entity_id": pet.id, "def_id": pet.def_id}, owner))
			events.append(Animals.spawned_event(pet))
			events.append_array(Animals.tame(state, pet, maxi(owner, GameState.OWNER_ID)))
	return events

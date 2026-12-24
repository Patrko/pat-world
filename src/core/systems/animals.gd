class_name Animals
extends RefCounted
## Animals (SPEC 11.3): EntityState of kind `animal`, def_id = AnimalDef id. Static rules
## for hunting, taming, feeding, products and babies, shared by AnimalCommand,
## AnimalSystem, combat and views; the functions that change state say so. Behaviour is in
## AnimalSystem, companions in Pets, horses in Riding.
##
## Body like an enemy's (Enemies.box_of, body_center). Wild ones can be hit by everything a
## player hits enemies with (Combat.melee_strike, ProjectileSystem); tamed ones never.
##
## `EntityState.data` (JSON-native, numbers as floats; read it with the helpers here):
##   "owner"         player id; 0 = wild
##   "home"          [x, y] it stays around
##   "feedings"      times a wild one was fed
##   "baby_days"     days until it is grown up; 0 = adult
##   "fed_days"      > 0: fed, will have a baby with another fed one
##   "rest_days"     days until it wants a baby again
##   "product"       true: something to collect
##   "product_days"  days until the next product
##   "saddled", "rider"   (horse) has a saddle; player id riding it, 0 = nobody
##   "stay"          (companion) stays where it is
##
## Taming: each feeding uses one AnimalDef.food and has a growing chance
## (AnimalDef.tame_chances). A tamed animal belongs to the player who fed it last, lives
## where it was tamed, never despawns. At most TAMED_CAP in a world.
## Every day start (AnimalSystem, near a player or not): products get ready, babies grow.
## Two fed adults of one kind within BREED_RADIUS_TILES have a baby.

const RNG_STREAM: StringName = &"animals"
const TAMED_CAP: int = 40
const BABY_DAYS: int = 2
const FED_DAYS: int = 2
const REST_DAYS: int = 1
const BREED_RADIUS_TILES: float = 5.0
## A baby's body compared to a grown one's.
const BABY_SIZE: float = 0.6
## Share of its health a tamed animal gets back from a feeding.
const FEED_HEAL: float = 0.5
## An animal can be used when its body edge is within this distance of the player's feet
## centre.
const REACH_PX: float = 22.0
## ... and lies within this angle of where the player looks (or right at its feet).
const FRONT_HALF_ANGLE_DEGREES: float = 80.0
const AT_FEET_PX: float = 6.0
## A hit animal and the others of its kind this close run away.
const HERD_RADIUS_TILES: float = 7.0

const KEY_OWNER: String = "owner"
const KEY_HOME: String = "home"
const KEY_FEEDINGS: String = "feedings"
const KEY_BABY_DAYS: String = "baby_days"
const KEY_FED_DAYS: String = "fed_days"
const KEY_REST_DAYS: String = "rest_days"
const KEY_PRODUCT: String = "product"
const KEY_PRODUCT_DAYS: String = "product_days"
const KEY_SADDLED: String = "saddled"
const KEY_RIDER: String = "rider"
const KEY_STAY: String = "stay"

const SADDLE_ITEM: StringName = &"saddle"

# What E does with an animal (AnimalCommand).
const ACTION_NONE: StringName = &""
const ACTION_FEED: StringName = &"feed"
const ACTION_COLLECT: StringName = &"collect"
const ACTION_SADDLE: StringName = &"saddle"
const ACTION_RIDE: StringName = &"ride"
const ACTION_STAY: StringName = &"stay"
const ACTION_FOLLOW: StringName = &"follow"
const ACTION_PET: StringName = &"pet"
## A wild one that can be tamed, without its food at hand: says what it likes.
const ACTION_LOOK: StringName = &"look"
const ACTIONS: Array[StringName] = [ACTION_FEED, ACTION_COLLECT, ACTION_SADDLE, ACTION_RIDE, ACTION_STAY,
		ACTION_FOLLOW, ACTION_PET, ACTION_LOOK]

# Which actions in_front() looks for: the ones that get something done; also the ones that
# always work; also looking.
const USEFUL: int = 0
const SOCIAL: int = 1
const LOOKING: int = 2
const _RANKS: Dictionary[StringName, int] = {
	ACTION_FEED: USEFUL, ACTION_COLLECT: USEFUL, ACTION_SADDLE: USEFUL, ACTION_RIDE: USEFUL,
	ACTION_STAY: SOCIAL, ACTION_FOLLOW: SOCIAL, ACTION_PET: SOCIAL, ACTION_LOOK: LOOKING,
}

const _VERBS: Dictionary[StringName, String] = {
	ACTION_FEED: "Feed", ACTION_SADDLE: "Saddle", ACTION_RIDE: "Ride", ACTION_STAY: "Stay",
	ACTION_FOLLOW: "Follow", ACTION_PET: "Pet", ACTION_LOOK: "Look",
}
const _TILE: float = float(WorldMap.TILE_SIZE)


# --- Reading ----------------------------------------------------------------------------

## Definition of `animal`, or null when unknown.
static func def_of(animal: EntityState) -> AnimalDef:
	return ContentDB.animal(animal.def_id)


## Every animal, in ascending entity id (a companion that is down too). Read-only.
static func all(state: GameState) -> Array[EntityState]:
	return state.entities_of(EntityState.KIND_ANIMAL)


## The animal with entity id `entity_id`, or null.
static func by_id(state: GameState, entity_id: int) -> EntityState:
	var entity: EntityState = state.entities.get(entity_id, null)
	return entity if entity != null and entity.kind == EntityState.KIND_ANIMAL else null


static func owner_of(animal: EntityState) -> int:
	return _int(animal, KEY_OWNER)


static func is_tamed(animal: EntityState) -> bool:
	var owner: Variant = animal.data.get(KEY_OWNER)
	return (int(owner) if owner is float else SerialUtil.to_int(owner, 0)) != 0


static func is_baby(animal: EntityState) -> bool:
	return _int(animal, KEY_BABY_DAYS) > 0


## True when it wants a baby (views show a heart).
static func is_fed(animal: EntityState) -> bool:
	return _int(animal, KEY_FED_DAYS) > 0


## True when there is something to collect (views show it over the animal).
static func has_product(animal: EntityState) -> bool:
	return SerialUtil.to_bool(animal.data.get(KEY_PRODUCT), false)


static func is_saddled(animal: EntityState) -> bool:
	return SerialUtil.to_bool(animal.data.get(KEY_SADDLED), false)


## Id of the player riding it; 0 = nobody.
static func rider_of(animal: EntityState) -> int:
	var rider: Variant = animal.data.get(KEY_RIDER)
	return int(rider) if rider is float else SerialUtil.to_int(rider, 0)


static func is_staying(animal: EntityState) -> bool:
	return SerialUtil.to_bool(animal.data.get(KEY_STAY), false)


static func home_of(animal: EntityState) -> Vector2:
	return SerialUtil.vec2_from(animal.data.get(KEY_HOME), animal.position)


static func set_home(animal: EntityState, home: Vector2) -> void:
	animal.data[KEY_HOME] = SerialUtil.vec2_to(home)


static func _int(animal: EntityState, key: String) -> int:
	var value: Variant = animal.data.get(key)
	return int(value) if value is float else SerialUtil.to_int(value, 0)


static func tamed_count(state: GameState) -> int:
	var count: int = 0
	for animal: EntityState in all(state):
		if is_tamed(animal):
			count += 1
	return count


## Tamed animals whose feet are within `radius_px` of `pos`, in ascending id (a feeding
## trough: feed() the ones that wants_food()).
static func tamed_near(state: GameState, pos: Vector2, radius_px: float) -> Array[EntityState]:
	var out: Array[EntityState] = []
	for animal: EntityState in all(state):
		if is_tamed(animal) and animal.position.distance_to(pos) <= radius_px:
			out.append(animal)
	return out


## True when players can hurt it: wild and alive.
static func is_huntable(animal: EntityState) -> bool:
	return animal.hp > 0 and not is_tamed(animal)


## True when feeding tamed `animal` its food does something: it is hurt, or a grown one
## that can have a baby.
static func wants_food(animal: EntityState) -> bool:
	var def: AnimalDef = def_of(animal)
	if def == null or not is_tamed(animal) or animal.hp <= 0 or not def.is_tameable():
		return false
	if animal.hp < def.hp:
		return true
	return def.breeds and not is_baby(animal) and not is_fed(animal) and _int(animal, KEY_REST_DAYS) <= 0


# --- Making, hurting --------------------------------------------------------------------

## Creates an animal with its feet at `position` and returns it; `owner` > 0: a tamed one.
## Null for an unknown def. Changes state.
static func spawn(state: GameState, def_id: StringName, position: Vector2, owner: int = 0) -> EntityState:
	var def: AnimalDef = ContentDB.animal(def_id)
	if def == null:
		return null
	var animal: EntityState = EntityState.new(state.next_entity_id, EntityState.KIND_ANIMAL, def_id)
	state.next_entity_id += 1
	animal.position = position
	animal.hp = def.hp
	animal.radius = def.body_radius_px
	animal.ai_state = AnimalSystem.STATE_IDLE
	animal.data = {
		KEY_OWNER: float(owner), KEY_HOME: SerialUtil.vec2_to(position), KEY_FEEDINGS: 0.0, KEY_BABY_DAYS: 0.0,
		KEY_FED_DAYS: 0.0, KEY_REST_DAYS: 0.0, KEY_PRODUCT: false, KEY_PRODUCT_DAYS: float(def.product_days),
		KEY_SADDLED: false, KEY_RIDER: 0.0, KEY_STAY: false,
	}
	state.entities[animal.id] = animal
	return animal


## `animal_spawned` {entity_id, def_id, position, owner} (global).
static func spawned_event(animal: EntityState) -> GameEvent:
	return GameEvent.new(&"animal_spawned", {"entity_id": animal.id, "def_id": animal.def_id,
			"position": animal.position, "owner": owner_of(animal)})


## The wild, not invulnerable animals in ascending id.
static func huntable(state: GameState) -> Array[EntityState]:
	var out: Array[EntityState] = []
	for animal: EntityState in all(state):
		if is_huntable(animal) and animal.invulnerable_ticks <= 0:
			out.append(animal)
	return out


## A melee strike of `player` (Combat.melee_strike): hits the wild animals in the sector.
## Changes state.
static func strike(state: GameState, player: PlayerState, direction: Vector2, reach: float, arc_degrees: float,
		power: int, crit_chance: float, weapon: Combat.Weapon = null) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var origin: Vector2 = Interaction.feet_center(player.position)
	for animal: EntityState in huntable(state):
		var center: Vector2 = Enemies.body_center(animal)
		if Combat.sector_hits_circle(origin, direction, reach, arc_degrees, center, animal.radius):
			var push: Vector2 = center - origin
			var hit: Array[GameEvent] = hurt(state, player.id, animal, power, crit_chance,
					push if push.length_squared() > 0.000001 else direction)
			events.append_array(hit)
			if weapon != null:
				events.append_array(StatusEffects.from_hit(state, animal, hit, weapon.effect, weapon.effect_chance,
						weapon.effect_ticks, player.id))
	return events


## The huntable animal whose body touches `p` within `margin` px (nearest, then lowest id),
## or null: projectiles.
static func huntable_at(animals: Array[EntityState], p: Vector2, margin: float) -> EntityState:
	var best: EntityState = null
	var best_distance: float = INF
	for animal: EntityState in animals:
		if not is_huntable(animal) or animal.invulnerable_ticks > 0:
			continue
		var distance: float = p.distance_to(Enemies.body_center(animal))
		if distance <= animal.radius + margin and distance < best_distance:
			best = animal
			best_distance = distance
	return best


## Damages wild `animal` with attack power `power` (attacker: a player id, 0 = none), like
## Combat.hit_enemy: `animal_hit` {entity_id, def_id, damage, crit, hp_left}, then death
## (kill) or a push, and it and its herd run away. No effect on tamed ones. Changes state.
static func hurt(state: GameState, attacker_id: int, animal: EntityState, power: int, crit_chance: float,
		push: Vector2) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not is_huntable(animal) or animal.invulnerable_ticks > 0:
		return events
	var def: AnimalDef = def_of(animal)
	var roll: Dictionary = Combat.roll_damage(power, def.defense if def != null else 0, crit_chance,
			state.rng.stream(Combat.RNG_STREAM))
	var damage: int = roll["damage"]
	animal.hp = maxi(animal.hp - damage, 0)
	events.append(GameEvent.new(&"animal_hit", {"entity_id": animal.id, "def_id": animal.def_id, "damage": damage,
			"crit": roll["crit"], "hp_left": animal.hp}, attacker_id))
	var from: Vector2 = animal.position - push
	for other: EntityState in huntable(state):
		if other.def_id == animal.def_id and other.position.distance_to(animal.position) <= HERD_RADIUS_TILES * _TILE:
			AnimalSystem.start_flee(state, other, from, AnimalSystem.HIT_FLEE_TICKS)
	if animal.hp <= 0:
		events.append_array(kill(state, animal, attacker_id))
		return events
	animal.invulnerable_ticks = maxi(animal.invulnerable_ticks, Combat.ENEMY_HIT_INVULNERABLE_TICKS)
	EnemyAI.set_num(animal, AnimalSystem.KEY_HIT_TICK, float(state.tick))
	Motion.start_entity(animal, Motion.knockback_motion(push), Motion.KNOCKBACK_TICKS)
	return events


## Removes hunted `animal`: its loot lands on the ground, the hunter gets a little XP.
## `animal_killed` {entity_id, def_id, killer, xp, position, loot: ground item ids}, then
## Progression's events. Changes state.
static func kill(state: GameState, animal: EntityState, killer_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var def: AnimalDef = def_of(animal)
	var hunter: PlayerState = state.players.get(killer_id, null)
	var dropped: Array[int] = []
	if def != null:
		for drop: Array in Buffs.roll_drops(hunter, def.loot, state.rng.stream(Combat.LOOT_STREAM)):
			var item_id: StringName = drop[0]
			var count: int = drop[1]
			dropped.append(GroundItems.spawn(state, item_id, count, animal.position).id)
	animal.hp = 0
	state.entities.erase(animal.id)
	var xp: int = def.xp if def != null else 0
	events.append(GameEvent.new(&"animal_killed", {"entity_id": animal.id, "def_id": animal.def_id,
			"killer": killer_id, "xp": xp, "position": animal.position, "loot": dropped}, killer_id))
	events.append_array(Progression.add_xp(state, killer_id, xp, Progression.SOURCE_KILL))
	return events


## Removes `animal` without a death: `animal_despawned` {entity_id, def_id, reason}.
## Changes state.
static func despawn(state: GameState, animal: EntityState, reason: String) -> GameEvent:
	state.entities.erase(animal.id)
	return GameEvent.new(&"animal_despawned", {"entity_id": animal.id, "def_id": animal.def_id, "reason": reason})


# --- Taming, feeding, products, babies --------------------------------------------------

## Gives `animal` one helping of its food (the caller takes the item away). `feeder`: the
## player, 0 = a trough (tamed ones only). `animal_fed` {entity_id, def_id, tamed,
## feedings}; a wild one may become the feeder's: `animal_tamed` {entity_id, def_id}.
## Changes state.
static func feed(state: GameState, animal: EntityState, feeder: int = 0) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var def: AnimalDef = def_of(animal)
	if def == null or not def.is_tameable():
		return events
	AnimalSystem.start_eating(state, animal)
	if is_tamed(animal):
		if def.breeds and not is_baby(animal) and _int(animal, KEY_REST_DAYS) <= 0:
			animal.data[KEY_FED_DAYS] = float(FED_DAYS)
		animal.hp = mini(animal.hp + ceili(def.hp * FEED_HEAL), def.hp)
		events.append(_fed_event(animal, feeder))
		return events
	if feeder == 0:
		return events
	# It trusts players for a while.
	AnimalSystem.calm_down(animal)
	EnemyAI.set_num(animal, AnimalSystem.KEY_CALM_UNTIL, float(state.tick + AnimalSystem.CALM_TICKS))
	var feedings: int = _int(animal, KEY_FEEDINGS) + 1
	animal.data[KEY_FEEDINGS] = float(feedings)
	events.append(_fed_event(animal, feeder))
	var chance: float = def.tame_chances[mini(feedings, def.tame_chances.size()) - 1]
	if state.rng.stream(RNG_STREAM).randf() < chance:
		events.append_array(tame(state, animal, feeder))
	return events


static func _fed_event(animal: EntityState, feeder: int) -> GameEvent:
	return GameEvent.new(&"animal_fed", {"entity_id": animal.id, "def_id": animal.def_id, "tamed": is_tamed(animal),
			"feedings": _int(animal, KEY_FEEDINGS)}, feeder)


## Makes `animal` belong to player `owner`, at home where it stands. A companion follows at
## once (the owner's others stay). Changes state.
static func tame(state: GameState, animal: EntityState, owner: int) -> Array[GameEvent]:
	animal.data[KEY_OWNER] = float(owner)
	set_home(animal, animal.position)
	AnimalSystem.calm_down(animal)
	var events: Array[GameEvent] = [GameEvent.new(&"animal_tamed",
			{"entity_id": animal.id, "def_id": animal.def_id}, owner)]
	var def: AnimalDef = def_of(animal)
	if def != null and def.companion:
		events.append_array(Pets.set_following(state, animal, true))
	return events


## Takes what `animal` has for `player` (check() passed): `animal_collected` {entity_id,
## def_id, item, count}, `items_gained` (source "harvest"), `inventory_changed`. Changes
## state.
static func collect(state: GameState, player: PlayerState, animal: EntityState) -> Array[GameEvent]:
	var def: AnimalDef = def_of(animal)
	animal.data[KEY_PRODUCT] = false
	animal.data[KEY_PRODUCT_DAYS] = float(def.product_days)
	var events: Array[GameEvent] = [GameEvent.new(&"animal_collected", {"entity_id": animal.id,
			"def_id": animal.def_id, "item": def.product, "count": def.product_count}, player.id)]
	events.append_array(Stumps.give_all(state, player, [[def.product, def.product_count]], player.position, "harvest"))
	return events


## One day start for every tamed animal: `animal_product_ready` {entity_id, def_id, item}
## and `animal_grew_up` {entity_id, def_id} (global). Changes state.
static func process_day(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for animal: EntityState in all(state):
		var def: AnimalDef = def_of(animal)
		if def == null or not is_tamed(animal):
			continue
		for key: String in [KEY_FED_DAYS, KEY_REST_DAYS]:
			animal.data[key] = float(maxi(_int(animal, key) - 1, 0))
		if is_baby(animal):
			animal.data[KEY_BABY_DAYS] = float(_int(animal, KEY_BABY_DAYS) - 1)
			if not is_baby(animal):
				animal.radius = def.body_radius_px
				events.append(GameEvent.new(&"animal_grew_up", {"entity_id": animal.id, "def_id": animal.def_id}))
			continue
		if def.product.is_empty() or has_product(animal):
			continue
		var days: int = _int(animal, KEY_PRODUCT_DAYS) - 1
		if days <= 0:
			days = def.product_days
			if state.rng.stream(RNG_STREAM).randf() < def.product_chance:
				animal.data[KEY_PRODUCT] = true
				events.append(GameEvent.new(&"animal_product_ready",
						{"entity_id": animal.id, "def_id": animal.def_id, "item": def.product}))
		animal.data[KEY_PRODUCT_DAYS] = float(days)
	return events


## Fed pairs have their babies: `animal_born` {entity_id, def_id, position, owner,
## parents: [ids]} (global). None beyond TAMED_CAP. Changes state.
static func breed(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var waiting: Array[EntityState] = []
	for animal: EntityState in all(state):
		if is_tamed(animal) and is_fed(animal) and not is_baby(animal) and rider_of(animal) == 0:
			waiting.append(animal)
	if waiting.size() < 2 or tamed_count(state) >= TAMED_CAP:
		return events
	for i: int in waiting.size():
		var a: EntityState = waiting[i]
		for k: int in range(i + 1, waiting.size()):
			var b: EntityState = waiting[k]
			if not is_fed(a) or not is_fed(b) or a.def_id != b.def_id \
					or a.position.distance_to(b.position) > BREED_RADIUS_TILES * _TILE:
				continue
			for parent: EntityState in [a, b]:
				parent.data[KEY_FED_DAYS] = 0.0
				parent.data[KEY_REST_DAYS] = float(REST_DAYS)
			var baby: EntityState = spawn(state, a.def_id, a.position, owner_of(a))
			baby.data[KEY_BABY_DAYS] = float(BABY_DAYS)
			baby.radius *= BABY_SIZE
			set_home(baby, home_of(a))
			if def_of(baby).companion:
				baby.data[KEY_STAY] = true
			events.append(GameEvent.new(&"animal_born", {"entity_id": baby.id, "def_id": baby.def_id,
					"position": baby.position, "owner": owner_of(baby), "parents": [a.id, b.id]}))
			if tamed_count(state) >= TAMED_CAP:
				return events
			break
	return events


# --- The interact key -------------------------------------------------------------------

## What E does with `animal` (or a weak enemy that can be tamed) for `player` now: one of
## the ACTION_* names, "" for nothing. The first that fits: feed (its food is held and it
## wants it), collect, saddle, ride, stay / follow (its own companion), pet; a wild one
## that can be tamed: feed with its food held, else look.
static func action_for(state: GameState, player: PlayerState, animal: EntityState) -> StringName:
	var held: ItemDef = Gathering.held_item(player)
	var held_id: StringName = held.id if held != null else &""
	if animal.kind == EntityState.KIND_ENEMY:
		var pet: AnimalDef = Pets.def_for_enemy(animal)
		return ACTION_FEED if pet != null and held_id == pet.food and Pets.is_weak(animal) else ACTION_NONE
	var def: AnimalDef = def_of(animal)
	if def == null or rider_of(animal) != 0 or animal.hp <= 0:
		return ACTION_NONE
	if not is_tamed(animal):
		if not def.is_tameable():
			return ACTION_NONE
		return ACTION_FEED if held_id == def.food else ACTION_LOOK
	var mine: bool = owner_of(animal) == player.id
	if held_id == def.food and wants_food(animal):
		return ACTION_FEED
	if has_product(animal):
		return ACTION_COLLECT
	if def.rideable and not is_baby(animal):
		if held_id == SADDLE_ITEM and not is_saddled(animal):
			return ACTION_SADDLE
		if is_saddled(animal) and mine:
			return ACTION_RIDE
	if def.companion and mine:
		return ACTION_FOLLOW if is_staying(animal) else ACTION_STAY
	return ACTION_PET


## Text of the prompt for `action` on `animal`: "Feed", "Collect egg", "Milk", "Shear",
## "Pet", "Ride", "Stay", "Follow"...
static func verb_of(animal: EntityState, action: StringName) -> String:
	if action == ACTION_COLLECT:
		var def: AnimalDef = def_of(animal)
		return def.product_verb if def != null else ""
	return _VERBS.get(action, "")


## "" when `player` can do `action` with `target` (an animal, or an enemy to tame) now, else
## the reason. Pure.
static func check(state: GameState, player: PlayerState, target: EntityState, action: StringName) -> String:
	if not in_reach(player, target):
		return "out of reach"
	if player.mount != 0:
		return "you are riding"
	var held: ItemDef = Gathering.held_item(player)
	var held_id: StringName = held.id if held != null else &""
	if target.kind == EntityState.KIND_ENEMY:
		var pet: AnimalDef = Pets.def_for_enemy(target)
		if action != ACTION_FEED or pet == null or target.hp <= 0:
			return "that does not work"
		if held_id != pet.food:
			return "it does not like that"
		if not Pets.is_weak(target):
			return "it is still too strong"
		return "you have too many animals" if tamed_count(state) >= TAMED_CAP else ""
	var def: AnimalDef = def_of(target)
	if def == null or target.hp <= 0:
		return "that does not work"
	var tamed: bool = is_tamed(target)
	match action:
		ACTION_LOOK:
			return ""
		ACTION_FEED:
			if not def.is_tameable() or held_id != def.food:
				return "it does not like that"
			if tamed:
				return "" if wants_food(target) else "it is not hungry"
			return "you have too many animals" if tamed_count(state) >= TAMED_CAP else ""
	if not tamed:
		return "it is wild"
	match action:
		ACTION_PET:
			return ""
		ACTION_COLLECT:
			if not has_product(target):
				return "nothing to collect"
			if not def.product_tool.is_empty() and not player.inventory.has(def.product_tool):
				return "needs a %s" % String(def.product_tool).replace("_", " ")
			return ""
		ACTION_SADDLE:
			if not def.rideable or is_baby(target) or is_saddled(target):
				return "that does not work"
			return "" if held_id == SADDLE_ITEM else "needs a saddle"
	if owner_of(target) != player.id:
		return "it is not yours"
	match action:
		ACTION_RIDE:
			return Riding.check(state, player, target)
		ACTION_STAY, ACTION_FOLLOW:
			return "" if def.companion else "that does not work"
	return "that does not work"


static func in_reach(player: PlayerState, target: EntityState) -> bool:
	return Interaction.feet_center(player.position).distance_to(Enemies.body_center(target)) <= REACH_PX + target.radius


## The animal (or enemy to tame) E means for `player`, or null: in reach, in front of the
## player or at its feet, and action_for() is one of `up_to` (USEFUL, SOCIAL or LOOKING).
## The nearest; ties: the lowest id.
static func in_front(state: GameState, player: PlayerState, up_to: int = LOOKING) -> EntityState:
	var best: EntityState = null
	var best_distance: float = INF
	var from: Vector2 = Interaction.feet_center(player.position)
	for entity_id: int in state.entities:
		var e: EntityState = state.entities[entity_id]
		if (e.kind != EntityState.KIND_ANIMAL and e.kind != EntityState.KIND_ENEMY) or not in_reach(player, e):
			continue
		var to: Vector2 = Enemies.body_center(e) - from
		var distance: float = to.length()
		if distance > AT_FEET_PX and absf(Vector2(player.facing).angle_to(to)) > deg_to_rad(FRONT_HALF_ANGLE_DEGREES):
			continue
		if distance > best_distance or (distance == best_distance and e.id > best.id):
			continue
		var action: StringName = action_for(state, player, e)
		if action == ACTION_NONE or _RANKS[action] > up_to:
			continue
		best = e
		best_distance = distance
	return best

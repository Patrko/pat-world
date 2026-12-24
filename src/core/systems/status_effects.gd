class_name StatusEffects
extends System
## Status effects (SPEC 11.7) on players, enemies and animals: BURNING, POISONED, FROZEN,
## STUNNED and WET. A target is a PlayerState or an EntityState; both keep them in `effects`:
## effect -> Vector2i(ticks left, id of the player who caused it; 0 = nobody).
##
## Use apply(), has(), clear(), ticks_left(), speed_factor(), damage_factor(); from_hit()
## rolls the effect a weapon or an enemy attack carries. The system itself (tick) deals the
## damage, spreads fire and counts the effects down. It runs after EnemyAISystem and
## DragonSystem, so an effect of N ticks put on by a command or a projectile holds an enemy
## for N of its turns.
##
## - burning: BURN_DAMAGE_* every BURN_INTERVAL_TICKS of GameState.tick. Every such tick it also sets living
##   wooden enemies (EnemyDef.wooden) within FIRE_SPREAD_PX on fire. Never buildings.
## - poisoned: POISON_DAMAGE_* every POISON_INTERVAL_TICKS.
## - frozen: moves at FROZEN_SPEED_FACTOR and takes HAMMER_FROZEN_FACTOR x from hammers.
## - stunned: does nothing at all: no steps, no attacks (an enemy's wind-up waits), and for
##   players none of the commands in BLOCKED_WHILE_STUNNED.
## - wet: does not burn (getting wet puts a fire out) and takes WET_LIGHTNING_FACTOR x from
##   lightning. Fire thaws the frozen, frost puts out the burning.
##
## Damage by an effect ignores defense and invulnerability and pushes nobody. It reports
## `player_hit` / `enemy_hit` like a hit, with `effect` added to the data, and can kill: the
## player who caused the effect gets the XP.
##
## Applying an effect again keeps the longer time. is_immune(): enemies by EnemyDef.immune (and Elites),
## players by the ItemDef.resists of what they wear, and to fire by a potion (Buffs).
##
## Events: `effect_started` {effect, ticks, entity_id} and `effect_ended` {effect,
## entity_id}; the event's player_id is the player that has the effect (entity_id 0), or 0
## for an entity.

const BURNING: StringName = &"burning"
const POISONED: StringName = &"poisoned"
const FROZEN: StringName = &"frozen"
const STUNNED: StringName = &"stunned"
const WET: StringName = &"wet"
## Every effect, in the order they are run and saved.
const IDS: Array[StringName] = [BURNING, POISONED, FROZEN, STUNNED, WET]
const RNG_STREAM: StringName = &"effects"
## Longest time an effect can have (from a save or a command): one in-game day.
const MAX_TICKS: int = ClockState.TICKS_PER_DAY

const BURN_INTERVAL_TICKS: int = 10
const BURN_DAMAGE_PLAYER: int = 2
const BURN_DAMAGE_ENTITY: int = 4
const POISON_INTERVAL_TICKS: int = 15
const POISON_DAMAGE_PLAYER: int = 1
const POISON_DAMAGE_ENTITY: int = 3
const FROZEN_SPEED_FACTOR: float = 0.5
const FIRE_SPREAD_PX: float = 24.0
const FIRE_SPREAD_TICKS: int = 60

## Longest a boss (EnemyDef.lair) stays stunned.
const BOSS_STUN_TICKS: int = 8

## Kinds of damage damage_factor() knows.
const DAMAGE_HAMMER: StringName = &"hammer"
const DAMAGE_LIGHTNING: StringName = &"lightning"
const HAMMER_FROZEN_FACTOR: float = 1.5
const WET_LIGHTNING_FACTOR: float = 2.0

## Entity kinds that can have effects. `animal` is EntityState's kind for animals.
const BODY_KINDS: Array[StringName] = [EntityState.KIND_ENEMY, &"animal"]
## Commands a stunned player cannot use (Simulation asks block_reason()). Walking is
## stopped by speed_factor(); looking through the bags, talking and leaving still work.
const BLOCKED_WHILE_STUNNED: Array[StringName] = [&"attack", &"dodge", &"use_skill", &"gather", &"till",
		&"water", &"plant", &"harvest", &"place_structure", &"remove_structure", &"use_item"]


# --- Using effects ----------------------------------------------------------------------

## Puts `effect` on `target` for `ticks` ticks, caused by player `by` (0 = nobody). Nothing
## happens to the dead, the fainted or the immune, or when a wet target would burn. Changes
## state.
static func apply(target: RefCounted, effect: StringName, ticks: int, by: int = 0) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not IDS.has(effect) or ticks <= 0 or not _is_alive(target) or is_immune(target, effect):
		return events
	if effect == BURNING and has(target, WET):
		return events
	if effect == WET or effect == FROZEN:
		events.append_array(clear(target, BURNING))
	elif effect == BURNING:
		events.append_array(clear(target, FROZEN))
	var effects: Dictionary[StringName, Vector2i] = effects_of(target)
	var old: Vector2i = effects.get(effect, Vector2i.ZERO)
	var left: int = mini(ticks, BOSS_STUN_TICKS if effect == STUNNED and _is_boss(target) else MAX_TICKS)
	effects[effect] = Vector2i(maxi(old.x, left), by if by != 0 else old.y)
	if old.x <= 0:
		events.append(_event(&"effect_started", target, {"effect": effect, "ticks": left}))
	return events


static func has(target: RefCounted, effect: StringName) -> bool:
	return effects_of(target).has(effect)


## Ticks `effect` still lasts on `target`; 0 when it does not have it.
static func ticks_left(target: RefCounted, effect: StringName) -> int:
	return effects_of(target).get(effect, Vector2i.ZERO).x


## Takes `effect` off `target` (&"" = all of them). Changes state.
static func clear(target: RefCounted, effect: StringName = &"") -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var effects: Dictionary[StringName, Vector2i] = effects_of(target)
	for id: StringName in IDS:
		if effects.has(id) and (effect.is_empty() or effect == id):
			effects.erase(id)
			events.append(_event(&"effect_ended", target, {"effect": id}))
	return events


## What the target's walking speed is multiplied with. MoveCommand, PeerInput and the
## client's prediction all use it, so they agree. Pure.
static func speed_factor(target: RefCounted) -> float:
	var effects: Dictionary[StringName, Vector2i] = effects_of(target)
	if effects.is_empty():
		return 1.0
	if effects.has(STUNNED):
		return 0.0
	return FROZEN_SPEED_FACTOR if effects.has(FROZEN) else 1.0


## What damage of kind `kind` (DAMAGE_*, or &"") does to `target` is multiplied with. Pure.
static func damage_factor(target: RefCounted, kind: StringName) -> float:
	if kind == DAMAGE_HAMMER and has(target, FROZEN):
		return HAMMER_FROZEN_FACTOR
	if kind == DAMAGE_LIGHTNING and has(target, WET):
		return WET_LIGHTNING_FACTOR
	return 1.0


## True when `effect` cannot be put on `target` (class comment). Pure.
static func is_immune(target: RefCounted, effect: StringName) -> bool:
	if target is PlayerState:
		var player: PlayerState = target
		if effect == BURNING and Buffs.is_fire_proof(player):
			return true
		for slot: StringName in player.equipment:
			var item: ItemDef = ContentDB.item(player.equipment[slot])
			if item != null and item.equip_slot == slot and item.resists.has(effect):
				return true
		return false
	var entity: EntityState = target
	if Elites.is_immune(entity, effect):
		return true
	var def: EnemyDef = ContentDB.enemy(entity.def_id) if entity.kind == EntityState.KIND_ENEMY else null
	return def != null and def.immune.has(effect)


## The effect of a hit that landed (`hit_events` not empty and not blocked by a shield):
## with chance `chance`, `effect` for `ticks`. Draws from RNG_STREAM only when the chance is
## below 1. Changes state.
static func from_hit(state: GameState, target: RefCounted, hit_events: Array[GameEvent], effect: StringName,
		chance: float, ticks: int, by: int = 0) -> Array[GameEvent]:
	if effect.is_empty() or hit_events.is_empty() or SerialUtil.to_bool(hit_events[0].data.get("blocked"), false) \
			or (chance < 1.0 and state.rng.stream(RNG_STREAM).randf() >= chance):
		return [] as Array[GameEvent]
	return apply(target, effect, ticks, by)


## Why the simulation must refuse a command of type `command` by player `player_id`; "" when
## it need not. Pure.
static func block_reason(state: GameState, player_id: int, command: StringName) -> String:
	var player: PlayerState = state.players.get(player_id, null)
	if player != null and has(player, STUNNED) and BLOCKED_WHILE_STUNNED.has(command):
		return "stunned"
	return ""


# --- Running them -----------------------------------------------------------------------

func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player_ids: Array[int] = []
	player_ids.assign(state.players.keys())
	player_ids.sort()
	for player_id: int in player_ids:
		_run(state, state.players[player_id], events)
	var entity_ids: Array[int] = []
	for entity_id: int in state.entities:
		if not state.entities[entity_id].effects.is_empty():
			entity_ids.append(entity_id)
	entity_ids.sort()
	for entity_id: int in entity_ids:
		var entity: EntityState = state.entities.get(entity_id, null)
		if entity != null and BODY_KINDS.has(entity.kind):
			_run(state, entity, events)
	return events


func _run(state: GameState, target: RefCounted, events: Array[GameEvent]) -> void:
	var effects: Dictionary[StringName, Vector2i] = effects_of(target)
	if effects.is_empty():
		return
	for effect: StringName in IDS:
		if not effects.has(effect):
			continue
		var entry: Vector2i = effects[effect]
		entry.x -= 1
		effects[effect] = entry
		var is_player: bool = target is PlayerState
		if effect == BURNING and state.tick % BURN_INTERVAL_TICKS == 0:
			_spread_fire(state, target, entry.y, events)
			events.append_array(hurt(state, target, BURN_DAMAGE_PLAYER if is_player else BURN_DAMAGE_ENTITY,
					entry.y, effect))
		elif effect == POISONED and state.tick % POISON_INTERVAL_TICKS == 0:
			events.append_array(hurt(state, target, POISON_DAMAGE_PLAYER if is_player else POISON_DAMAGE_ENTITY,
					entry.y, effect))
		if not _is_alive(target):
			effects.clear()
			return
		if entry.x <= 0 and effects.has(effect):
			events.append_array(clear(target, effect))


## `damage` HP off `target` by `effect` (class comment), credited to player `by`. Changes
## state.
static func hurt(state: GameState, target: RefCounted, damage: int, by: int, effect: StringName) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not _is_alive(target):
		return events
	if target is PlayerState:
		var player: PlayerState = target
		player.hp = maxi(player.hp - damage, 0)
		events.append(GameEvent.new(&"player_hit", {"damage": damage, "hp_left": player.hp,
				"source": Interaction.feet_center(player.position), "blocked": false, "effect": effect}, player.id))
		events.append_array(Sleep.get_up(state, player))
		if player.hp <= 0:
			events.append(SurvivalSystem.faint(player))
		return events
	var entity: EntityState = target
	if entity.kind != EntityState.KIND_ENEMY:
		# A wild animal can die of it like of a hit; one that belongs to somebody keeps its last HP.
		var wild: bool = Animals.is_huntable(entity)
		entity.hp = maxi(entity.hp - damage, 0 if wild else 1)
		events.append(GameEvent.new(&"animal_hit", {"entity_id": entity.id, "def_id": entity.def_id,
				"damage": damage, "crit": false, "hp_left": entity.hp, "effect": effect}, by))
		if entity.hp <= 0:
			events.append_array(Animals.kill(state, entity, by))
		return events
	entity.hp = maxi(entity.hp - damage, 0)
	events.append(GameEvent.new(&"enemy_hit", {"entity_id": entity.id, "def_id": entity.def_id, "damage": damage,
			"crit": false, "hp_left": entity.hp, "effect": effect}, by))
	if entity.hp <= 0:
		events.append_array(Combat.kill_enemy(state, entity, by))
	return events


static func _spread_fire(state: GameState, from: RefCounted, by: int, events: Array[GameEvent]) -> void:
	var center: Vector2 = _center_of(from)
	for enemy: EntityState in Enemies.living(state):
		var def: EnemyDef = Enemies.def_of(enemy)
		if enemy != from and def != null and def.wooden and not has(enemy, BURNING) \
				and Enemies.body_center(enemy).distance_to(center) <= FIRE_SPREAD_PX + enemy.radius:
			events.append_array(apply(enemy, BURNING, FIRE_SPREAD_TICKS, by))


# --- Helpers ----------------------------------------------------------------------------

## The effects of a PlayerState or EntityState (the dictionary itself).
static func effects_of(target: RefCounted) -> Dictionary[StringName, Vector2i]:
	if target is PlayerState:
		var player: PlayerState = target
		return player.effects
	var entity: EntityState = target
	return entity.effects


static func to_dict(effects: Dictionary[StringName, Vector2i]) -> Dictionary:
	var out: Dictionary = {}
	for id: StringName in IDS:
		if effects.has(id):
			out[String(id)] = SerialUtil.vec2i_to(effects[id])
	return out


## Unknown effects and bad times are left out.
static func from_dict(saved: Dictionary) -> Dictionary[StringName, Vector2i]:
	var out: Dictionary[StringName, Vector2i] = {}
	for id: StringName in IDS:
		var entry: Vector2i = SerialUtil.vec2i_from(saved.get(String(id)))
		if entry.x > 0:
			out[id] = Vector2i(mini(entry.x, MAX_TICKS), maxi(entry.y, 0))
	return out


static func _is_boss(target: RefCounted) -> bool:
	if target is PlayerState:
		return false
	var entity: EntityState = target
	var def: EnemyDef = ContentDB.enemy(entity.def_id) if entity.kind == EntityState.KIND_ENEMY else null
	return def != null and def.lair_boss


static func _is_alive(target: RefCounted) -> bool:
	if target is PlayerState:
		var player: PlayerState = target
		return not player.fainted and player.hp > 0
	var entity: EntityState = target
	return entity.hp > 0 and BODY_KINDS.has(entity.kind)


static func _center_of(target: RefCounted) -> Vector2:
	if target is PlayerState:
		var player: PlayerState = target
		return Interaction.feet_center(player.position)
	var entity: EntityState = target
	return Enemies.body_center(entity)


static func _event(type: StringName, target: RefCounted, data: Dictionary) -> GameEvent:
	if target is PlayerState:
		var player: PlayerState = target
		data["entity_id"] = 0
		return GameEvent.new(type, data, player.id)
	var entity: EntityState = target
	data["entity_id"] = entity.id
	return GameEvent.new(type, data)

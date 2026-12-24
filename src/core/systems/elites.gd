class_name Elites
extends RefCounted
## Enemies with one special power (SPEC 11.7). Static; the functions that change state say so.
## The power is EntityState.data["elite"] (one of IDS), drawn from the RNG stream RNG_STREAM
## when SpawnSystem or BloodMoon puts an enemy on the map (roll()). None on day 1, and never a
## lair boss, a helper (Enemies.is_minor) or a companion: a tamed wolf is a new animal.
##
## - giant: GIANT_SIZE x the body, GIANT_HP x the health, longer reach. Only where it fits.
## - swift: SWIFT_SPEED x the speed.
## - burning: its hits set on fire; does not burn. frozen: its hits slow; does not freeze.
## - vampire: heals by the damage it does: `enemy_healed` {entity_id, amount, hp_left}.
## - explosive: where it dies a circle is marked for a second, then it blows up (Strikes):
##   players and other enemies, nothing built.
## - golden: runs away as soon as it sees a player, and gone after GOLDEN_TICKS
##   (`enemy_despawned` reason "escaped"). Drops many coins.
##
## Every elite gives XP_FACTOR x the XP and rolls its loot twice.

const RNG_STREAM: StringName = &"elites"
const GIANT: StringName = &"giant"
const SWIFT: StringName = &"swift"
const BURNING: StringName = &"burning"
const FROZEN: StringName = &"frozen"
const VAMPIRE: StringName = &"vampire"
const EXPLOSIVE: StringName = &"explosive"
const GOLDEN: StringName = &"golden"
const IDS: Array[StringName] = [GIANT, SWIFT, BURNING, FROZEN, VAMPIRE, EXPLOSIVE, GOLDEN]
const KEY_ELITE: String = "elite"
## GameState.tick at which a golden one that saw a player is gone.
const KEY_GONE_TICK: String = "gone_tick"

const CHANCE: float = 0.06
## At night and from RING on.
const CHANCE_HIGH: float = 0.12
const RING: int = 2
const CHANCE_MOON: float = 0.2
const XP_FACTOR: int = 3

const GIANT_SIZE: float = 1.6
const GIANT_HP: int = 3
const GIANT_REACH: float = 1.35
const SWIFT_SPEED: float = 1.5
const GOLDEN_SPEED: float = 1.6
## A golden one never outruns a walking player.
const GOLDEN_MAX_SPEED: float = 58.0
const BURN_TICKS: int = 60
const FREEZE_TICKS: int = 40
const BLAST_RADIUS_PX: float = 40.0
const BLAST_TICKS: int = 20
const BLAST_POWER: float = 1.5
## 40 s.
const GOLDEN_TICKS: int = 800
const GOLDEN_COINS_MIN: int = 25
const GOLDEN_COINS_MAX: int = 45
const COIN: StringName = &"coin"
const DESPAWN_ESCAPED: String = "escaped"

const _TITLES: Dictionary[StringName, String] = {
	GIANT: "Giant", SWIFT: "Swift", BURNING: "Burning", FROZEN: "Frozen", VAMPIRE: "Vampire",
	EXPLOSIVE: "Explosive", GOLDEN: "Golden",
}


## The power of `entity`, &"" for a normal enemy. Pure.
static func power_of(entity: EntityState) -> StringName:
	return SerialUtil.to_string_name(entity.data.get(KEY_ELITE)) if entity.data.has(KEY_ELITE) else &""


static func is_elite(entity: EntityState) -> bool:
	return entity.data.has(KEY_ELITE)


## Name of an enemy for a health bar: "Giant Wolf", or "Wolf" for a normal one. Pure.
static func title(entity: EntityState) -> String:
	var def: EnemyDef = Enemies.def_of(entity)
	var plain: String = def.display_name if def != null else String(entity.def_id).capitalize()
	var prefix: String = _TITLES.get(power_of(entity), "")
	return plain if prefix.is_empty() else "%s %s" % [prefix, plain]


## Chance that an enemy that appears on `tile` now is one. Pure.
static func chance(state: GameState, tile: Vector2i) -> float:
	if state.clock.day <= ClockState.START_DAY:
		return 0.0
	var base: float = CHANCE
	if state.world.events.moon_active:
		base = CHANCE_MOON
	elif state.clock.is_night() or (state.world.map != null and state.world.map.ring_at(tile) >= RING):
		base = CHANCE_HIGH
	return base * Difficulty.elite_factor(state)


## Maybe gives new enemy `entity` a power. Changes state.
static func roll(state: GameState, entity: EntityState) -> void:
	var odds: float = chance(state, WorldMap.world_to_tile(entity.position))
	if odds <= 0.0 or LairBoss.is_boss(entity) or Enemies.is_minor(entity):
		return
	var rng: RandomNumberGenerator = state.rng.stream(RNG_STREAM)
	if rng.randf() < odds:
		make(state, entity, IDS[rng.randi_range(0, IDS.size() - 1)])


## Gives `entity` power `power`; one that has no room to be a giant gets swift instead. Changes
## state.
static func make(state: GameState, entity: EntityState, power: StringName) -> void:
	if power == GIANT:
		var radius: float = entity.radius * GIANT_SIZE
		if Collision.is_box_blocked(state, entity.position, Enemies.box_for_radius(radius)):
			power = SWIFT
		else:
			entity.radius = radius
			entity.hp = Enemies.max_hp(entity) * GIANT_HP
			entity.data[Enemies.KEY_MAX_HP] = float(entity.hp)
	entity.data[KEY_ELITE] = String(power)


## Walking speed is multiplied with this. Pure.
static func speed_factor(entity: EntityState, def: EnemyDef) -> float:
	if not entity.data.has(KEY_ELITE):
		return 1.0
	match power_of(entity):
		SWIFT:
			return SWIFT_SPEED
		GOLDEN:
			return maxf(minf(def.speed * GOLDEN_SPEED, GOLDEN_MAX_SPEED) / maxf(def.speed, 1.0), 1.0)
	return 1.0


## `attack` as `entity` does it: a giant reaches farther. Pure.
static func attack_of(entity: EntityState, attack: Dictionary) -> Dictionary:
	if not entity.data.has(KEY_ELITE) or power_of(entity) != GIANT:
		return attack
	var longer: Dictionary = attack.duplicate()
	longer["range_px"] = EnemyDef.attack_range(attack) * GIANT_REACH
	return longer


## Pure.
static func is_immune(entity: EntityState, effect: StringName) -> bool:
	if not entity.data.has(KEY_ELITE):
		return false
	var power: StringName = power_of(entity)
	return (power == BURNING and effect == StatusEffects.BURNING) or (power == FROZEN and effect == StatusEffects.FROZEN)


## What the power of `entity` does after its hit `hit` (events of Combat.damage_player) on
## `player`. Changes state.
static func after_hit(state: GameState, entity: EntityState, player: PlayerState, hit: Array[GameEvent]) -> Array[GameEvent]:
	if entity == null or hit.is_empty() or not entity.data.has(KEY_ELITE):
		return [] as Array[GameEvent]
	match power_of(entity):
		BURNING:
			return StatusEffects.from_hit(state, player, hit, StatusEffects.BURNING, 1.0, BURN_TICKS)
		FROZEN:
			return StatusEffects.from_hit(state, player, hit, StatusEffects.FROZEN, 1.0, FREEZE_TICKS)
		VAMPIRE:
			var amount: int = mini(SerialUtil.to_int(hit[0].data.get("damage"), 0), Enemies.max_hp(entity) - entity.hp)
			if amount > 0:
				entity.hp += amount
				return [GameEvent.new(&"enemy_healed", {"entity_id": entity.id, "amount": amount, "hp_left": entity.hp})]
	return [] as Array[GameEvent]


## A golden enemy always runs. Pure.
static func runs_away(entity: EntityState) -> bool:
	return entity.data.has(KEY_ELITE) and power_of(entity) == GOLDEN


## Counts down for a golden enemy that runs: true when it is gone now. Changes its data.
static func has_escaped(state: GameState, entity: EntityState) -> bool:
	if not entity.data.has(KEY_GONE_TICK):
		entity.data[KEY_GONE_TICK] = float(state.tick + GOLDEN_TICKS)
		return false
	return state.tick >= SerialUtil.to_int(entity.data[KEY_GONE_TICK], 0)


## What elite `entity` leaves besides its normal loot, killed by `killer_id`: ids of the
## ground items (a second roll of `loot`, coins of a golden one). Changes state.
static func drop_extra(state: GameState, entity: EntityState, loot: Array[Dictionary], killer_id: int) -> Array[int]:
	var out: Array[int] = []
	var rng: RandomNumberGenerator = state.rng.stream(RNG_STREAM)
	var drops: Array = Buffs.roll_drops(state.players.get(killer_id, null), loot, rng)
	if power_of(entity) == GOLDEN:
		drops.append([COIN, rng.randi_range(GOLDEN_COINS_MIN, GOLDEN_COINS_MAX)])
	for drop: Array in drops:
		var item_id: StringName = drop[0]
		var count: int = drop[1]
		out.append(GroundItems.spawn(state, item_id, count, entity.position).id)
	return out


## The end of an explosive one, killed by `killer_id`. Changes state.
static func on_killed(state: GameState, entity: EntityState, def: EnemyDef, killer_id: int) -> Array[GameEvent]:
	if def == null or power_of(entity) != EXPLOSIVE:
		return [] as Array[GameEvent]
	return [Strikes.mark(state, Strikes.BLAST, Enemies.body_center(entity), BLAST_RADIUS_PX, BLAST_TICKS,
			Difficulty.power(state, roundi(float(def.strength) * BLAST_POWER)), killer_id)]

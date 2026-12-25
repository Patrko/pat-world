class_name Combat
extends RefCounted
## Combat rules (SPEC 4.9): weapons, hit geometry, damage, crits, knockback, blocking,
## player damage and enemy death. Static. Functions that change state say so; the
## others are pure and may be used by views (e.g. to preview a hit arc).
##
## Weapon: the item in the selected hotbar slot (Gathering.held_item) has priority. An
## item with an ammo_item is a ranged weapon (bow): reach_px is its range. An item with
## damage, arc_degrees and reach_px all > 0 is a melee weapon (swords, spears, and
## tools, which work as weak weapons). When the held item is not a weapon or tool
## (holds_weapon_or_tool: nothing, food, a shield, a placeable...), the item in the
## equipment "weapon" slot is used instead when it is a melee weapon, or a ranged one
## with ammo in the inventory. Otherwise (e.g. a held hoe or watering can without
## weapon stats, or nothing usable equipped) the swing uses the fists (FIST_* constants;
## there is no fists item).
##
## Hit test: a melee swing hits every living enemy that is not invulnerable whose body
## circle (Enemies.body_center, EntityState.radius) intersects the swing's sector:
## centre = the player's feet centre (Interaction.feet_center), radius = reach,
## centred on the aim direction with half-angle arc / 2 (360 = full circle). Each enemy
## is hit at most once per swing, in ascending entity id.
##
## Damage = attack power - defense, x (1 +- DAMAGE_VARIANCE) from the RNG stream
## RNG_STREAM, x CRIT_MULTIPLIER on a crit, rounded, minimum 1. Player attack power =
## Strength + weapon damage (x a skill's power); enemy defense = EnemyDef.defense.
## Crit chance = CRIT_BASE_CHANCE + CRIT_CHANCE_PER_AGILITY per Agility point above
## CRIT_BASE_AGILITY, at most CRIT_MAX_CHANCE. A hit enemy is pushed away from the
## player (Motion knockback, collision-aware) and is invulnerable for
## ENEMY_HIT_INVULNERABLE_TICKS. At 0 HP it dies: kill_enemy().
##
## Invulnerability counters (players and entities) count down by one per tick in
## CooldownSystem, which runs after the commands and the combat systems (MotionSystem,
## ProjectileSystem, EnemyAISystem): a hit that sets N ticks makes the target
## ignore the hits of the next N - 1 ticks; a hit N ticks later lands.
##
## Blocking: SetBlockCommand raises the shield. It counts (is_blocking) while the player
## has a shield (active_shield: one in the equipment "shield" slot, else one held in
## the selected hotbar slot) and is not fainted. A blocked hit is one from within
## BLOCK_HALF_ANGLE_DEGREES of the player's facing (the front half) while the player
## can pay BLOCK_STAMINA_PER_HIT stamina: its damage is x (1 - shield block_fraction),
## minimum 1. Without the stamina the hit goes through in full. Blocking slows walking
## to BLOCK_SPEED_FACTOR (MoveCommand.speed).

const RNG_STREAM: StringName = &"combat"
const LOOT_STREAM: StringName = &"loot"

## Bare hands (no usable weapon held).
const FIST_DAMAGE: int = 1
const FIST_ARC_DEGREES: float = 90.0
const FIST_REACH_PX: float = 14.0
const FIST_COOLDOWN_TICKS: int = 8
const FIST_STAMINA_COST: float = 2.0

const DAMAGE_VARIANCE: float = 0.1
const CRIT_BASE_CHANCE: float = 0.05
const CRIT_CHANCE_PER_AGILITY: float = 0.01
const CRIT_BASE_AGILITY: int = 5
const CRIT_MAX_CHANCE: float = 0.5
const CRIT_MULTIPLIER: float = 1.5

const ENEMY_HIT_INVULNERABLE_TICKS: int = 5
## 0.5 s.
const PLAYER_HIT_INVULNERABLE_TICKS: int = 10

const DODGE_STAMINA_COST: float = 20.0
const DODGE_COOLDOWN_TICKS: int = 12
const DODGE_INVULNERABLE_TICKS: int = 6

const BLOCK_HALF_ANGLE_DEGREES: float = 90.0
const BLOCK_STAMINA_PER_HIT: float = 8.0
const BLOCK_SPEED_FACTOR: float = 0.5

## Arrow speed.
const PROJECTILE_SPEED_PX: float = 160.0
## The player's body circle for projectile and enemy hits, around the feet centre.
const PLAYER_BODY_RADIUS_PX: float = 5.0

const WEAPON_SLOT: StringName = &"weapon"
const SHIELD_SLOT: StringName = &"shield"
const ARMOR_SLOT: StringName = &"armor"
## Equipment slots whose item's defense counts.
const DEFENSE_SLOTS: Array[StringName] = [ARMOR_SLOT, SHIELD_SLOT]

## Tolerance of the geometry tests, so a body exactly touching an edge counts.
const GEOMETRY_EPSILON: float = 0.001


## What a swing uses: a held item's weapon stats, or the fists (item_id &"").
class Weapon extends RefCounted:
	var item_id: StringName = &""
	var damage: int = 0
	var arc_degrees: float = 0.0
	var reach_px: float = 0.0
	var cooldown_ticks: int = 1
	var stamina_cost: float = 0.0
	## &"" = melee.
	var ammo_item: StringName = &""
	## The ammunition it fires now (best_ammo()): ammo_item or one like it.
	var ammo_id: StringName = &""
	## Status effect of a hit (&"" = none), see ItemDef.effect.
	var effect: StringName = &""
	var effect_chance: float = 1.0
	var effect_ticks: int = 0
	## A hammer (StatusEffects.DAMAGE_HAMMER).
	var is_hammer: bool = false
	## The item's definition; null for the fists.
	var def: ItemDef = null

	## ItemDef.attack_style (SpecialWeapons); &"" = an ordinary swing or shot.
	func style() -> StringName:
		return &"" if def == null else def.attack_style

	func is_ranged() -> bool:
		return not ammo_item.is_empty()


## The fists.
static func fists() -> Weapon:
	var w: Weapon = Weapon.new()
	w.damage = FIST_DAMAGE
	w.arc_degrees = FIST_ARC_DEGREES
	w.reach_px = FIST_REACH_PX
	w.cooldown_ticks = FIST_COOLDOWN_TICKS
	w.stamina_cost = FIST_STAMINA_COST
	return w


## True when `def` swings as a melee weapon.
static func is_melee_item(def: ItemDef) -> bool:
	return def != null and def.ammo_item.is_empty() and def.damage > 0 and def.arc_degrees > 0.0 \
			and def.reach_px > 0.0


## True when `def` fires projectiles.
static func is_ranged_item(def: ItemDef) -> bool:
	return def != null and not def.ammo_item.is_empty()


## True when `def` (a held item) is a weapon or a tool, so it keeps priority over the
## equipped weapon even when it has no weapon stats.
static func holds_weapon_or_tool(def: ItemDef) -> bool:
	return def != null and (def.category == &"weapon" or def.category == &"tool" or not def.tool_kind.is_empty()
			or is_melee_item(def) or is_ranged_item(def) or SpecialWeapons.is_special_item(def))


## The item in the equipment weapon slot (equip_slot "weapon"), or null.
static func equipped_weapon(player: PlayerState) -> ItemDef:
	var item_id: StringName = player.equipment.get(WEAPON_SLOT, &"")
	if item_id.is_empty():
		return null
	var def: ItemDef = ContentDB.item(item_id)
	if def == null or def.equip_slot != WEAPON_SLOT:
		return null
	return def


## What an AttackCommand of `player` swings or fires (see the class comment).
static func weapon_of(player: PlayerState) -> Weapon:
	return _with_reach(_find_weapon(player), player)


## Shots the staff in `player`'s hand has left, the crystals in its bag included
## (SpecialWeapons); 0 without a staff.
static func charges_left(player: PlayerState) -> int:
	return SpecialWeapons.charges_left(player)


static func _find_weapon(player: PlayerState) -> Weapon:
	var def: ItemDef = Gathering.held_item(player)
	if is_ranged_item(def) or is_melee_item(def) or SpecialWeapons.is_special_item(def):
		return _weapon_from(def, player)
	if not holds_weapon_or_tool(def):
		var equipped: ItemDef = equipped_weapon(player)
		if is_melee_item(equipped) or (is_ranged_item(equipped)
				and not best_ammo(player, equipped.ammo_item).is_empty()):
			return _weapon_from(equipped, player)
	return fists()


## What `player` shoots with a weapon for `ammo_item`: the carried ammunition that is that
## item or like it (ItemDef.ammo_like) with the most damage, then the first; &"" when it has
## none.
static func best_ammo(player: PlayerState, ammo_item: StringName) -> StringName:
	var best: ItemDef = null
	for i: int in player.inventory.slot_count():
		var stack: ItemStack = player.inventory.get_slot(i)
		var def: ItemDef = null if stack == null else ContentDB.item(stack.item_id)
		if def == null or (def.id != ammo_item and def.ammo_like != ammo_item):
			continue
		if best == null or def.damage > best.damage:
			best = def
	return &"" if best == null else best.id


## The melee weapon skills swing: the held melee weapon; else, when the held item is
## not a weapon or tool, an equipped melee weapon; else the fists (a held bow counts as
## fists for skills).
static func melee_weapon(player: PlayerState) -> Weapon:
	return _with_reach(_find_melee_weapon(player), player)


## The weapon whose damage counts for a skill that needs no swing (a meteor): what the player
## attacks with, staffs and bows too; not a bomb or a hook, then melee_weapon().
static func skill_weapon(player: PlayerState) -> Weapon:
	var weapon: Weapon = weapon_of(player)
	if weapon.style() == ItemDef.STYLE_BOMB or weapon.style() == ItemDef.STYLE_GRAPPLE:
		return melee_weapon(player)
	return weapon


## `weapon` with the reach of `player`'s buffs, when it swings (Buffs.reach_factor).
static func _with_reach(weapon: Weapon, player: PlayerState) -> Weapon:
	if weapon.def == null or is_melee_item(weapon.def):
		weapon.reach_px *= Buffs.reach_factor(player)
	return weapon


static func _find_melee_weapon(player: PlayerState) -> Weapon:
	var def: ItemDef = Gathering.held_item(player)
	if is_melee_item(def):
		return _weapon_from(def)
	if not holds_weapon_or_tool(def):
		var equipped: ItemDef = equipped_weapon(player)
		if is_melee_item(equipped):
			return _weapon_from(equipped)
	return fists()


## `player`: who fires it (a ranged weapon takes the damage and range of its ammunition into
## account).
static func _weapon_from(def: ItemDef, player: PlayerState = null) -> Weapon:
	var w: Weapon = Weapon.new()
	w.def = def
	w.item_id = def.id
	w.damage = def.damage
	w.arc_degrees = def.arc_degrees
	w.reach_px = def.reach_px
	w.cooldown_ticks = maxi(def.swing_cooldown_ticks, 1)
	w.stamina_cost = def.stamina_cost
	w.ammo_item = def.ammo_item
	if player != null and w.is_ranged():
		w.ammo_id = best_ammo(player, w.ammo_item)
		if not w.ammo_id.is_empty() and w.ammo_id != w.ammo_item:
			var ammo: ItemDef = ContentDB.item(w.ammo_id)
			w.damage += ammo.damage - ContentDB.item(w.ammo_item).damage
			w.reach_px += ammo.reach_px
	w.effect = def.effect
	w.effect_chance = def.effect_chance
	w.effect_ticks = def.effect_ticks
	w.is_hammer = def.tool_kind == &"hammer" or def.tags.has(&"hammer")
	return w


static func stat(player: PlayerState, key: StringName) -> int:
	return player.stats.get(key, PlayerState.DEFAULT_STAT)


## Strength + weapon damage, times the player's buffs (Buffs.damage_factor).
static func attack_power(player: PlayerState, weapon: Weapon) -> int:
	return roundi(float(stat(player, &"str") + weapon.damage) * Buffs.damage_factor(player))


## Defense stat + the defense of the items in the equipment armor and shield slots.
static func defense_of(player: PlayerState) -> int:
	var total: int = stat(player, &"def")
	for slot: StringName in DEFENSE_SLOTS:
		var item_id: StringName = player.equipment.get(slot, &"")
		if item_id.is_empty():
			continue
		var def: ItemDef = ContentDB.item(item_id)
		if def != null and def.equip_slot == slot:
			total += def.defense
	return total


## Crit chance for `agility` (see the class comment).
static func crit_chance(agility: int) -> float:
	var chance: float = CRIT_BASE_CHANCE + CRIT_CHANCE_PER_AGILITY * float(maxi(agility - CRIT_BASE_AGILITY, 0))
	return clampf(chance, 0.0, CRIT_MAX_CHANCE)


## 1 after a shadow step (PlayerState.sure_crit_ticks), until a hit has landed.
static func player_crit_chance(player: PlayerState) -> float:
	if player.sure_crit_ticks > 0:
		return 1.0
	return clampf(crit_chance(stat(player, &"agi")) + Buffs.crit_bonus(player), 0.0, 1.0)


## True when `events` holds a hit on an enemy or animal.
static func landed(events: Array[GameEvent]) -> bool:
	for event: GameEvent in events:
		if event.type == &"enemy_hit" or event.type == &"animal_hit":
			return true
	return false


## Rolls one hit: {"damage": int >= 1, "crit": bool}. Always draws the variance from
## `rng`, then the crit only when `p_crit_chance` > 0.
static func roll_damage(power: int, defense: int, p_crit_chance: float, rng: RandomNumberGenerator) -> Dictionary:
	var base: float = float(maxi(power - defense, 0))
	var amount: float = base * (1.0 + rng.randf_range(-DAMAGE_VARIANCE, DAMAGE_VARIANCE))
	var crit: bool = false
	if p_crit_chance > 0.0:
		crit = rng.randf() < p_crit_chance
	if crit:
		amount *= CRIT_MULTIPLIER
	return {"damage": maxi(1, roundi(amount)), "crit": crit}


## `aim` normalized, or the facing when `aim` is zero or not finite.
static func direction_or_facing(aim: Vector2, facing: Vector2i) -> Vector2:
	if aim.is_finite() and aim.length_squared() > 0.000001:
		return aim.normalized()
	return Vector2(facing)


## The cardinal direction nearest to `direction` (horizontal on exact diagonals).
static func cardinal(direction: Vector2) -> Vector2i:
	if absf(direction.x) >= absf(direction.y):
		return Vector2i.LEFT if direction.x < 0.0 else Vector2i.RIGHT
	return Vector2i.UP if direction.y < 0.0 else Vector2i.DOWN


## True when the circle (`center`, `radius`) intersects the sector at `origin` of
## radius `reach`, centred on `direction` (normalized), `arc_degrees` wide (>= 360: a
## full circle). Pure geometry.
static func sector_hits_circle(origin: Vector2, direction: Vector2, reach: float, arc_degrees: float,
		center: Vector2, radius: float) -> bool:
	var to_center: Vector2 = center - origin
	var dist: float = to_center.length()
	if dist > reach + radius + GEOMETRY_EPSILON:
		return false
	if dist <= radius + GEOMETRY_EPSILON or arc_degrees >= 360.0:
		return true
	var half: float = deg_to_rad(arc_degrees * 0.5)
	if absf(direction.angle_to(to_center)) <= half + 0.000001:
		return true
	# Outside the angle: the nearest point of the sector lies on one of its two edges.
	for side: float in [-1.0, 1.0]:
		var edge_end: Vector2 = origin + direction.rotated(half * side) * reach
		if _segment_distance(origin, edge_end, center) <= radius + GEOMETRY_EPSILON:
			return true
	return false


## Distance from `p` to the segment `a`-`b`.
static func _segment_distance(a: Vector2, b: Vector2, p: Vector2) -> float:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq <= 0.0:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


## One melee strike of `player`: hits the enemies and wild animals (Animals.strike) in the sector (`direction`, `reach`,
## `arc_degrees`) from its feet centre with attack power `power` (see the class
## comment). With `weapon`, its status effect lands on those it hits, and a hammer hits the
## frozen harder (StatusEffects). Returns the events. Changes state.
static func melee_strike(state: GameState, player: PlayerState, direction: Vector2, reach: float,
		arc_degrees: float, power: int, weapon: Weapon = null) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var origin: Vector2 = Interaction.feet_center(player.position)
	var chance: float = player_crit_chance(player)
	for enemy: EntityState in Enemies.living(state):
		if enemy.invulnerable_ticks > 0:
			continue
		var center: Vector2 = Enemies.body_center(enemy)
		if not sector_hits_circle(origin, direction, reach, arc_degrees, center, enemy.radius):
			continue
		var push: Vector2 = center - origin
		if push.length_squared() < 0.000001:
			push = direction
		var factor: float = StatusEffects.damage_factor(enemy, StatusEffects.DAMAGE_HAMMER) \
				if weapon != null and weapon.is_hammer else 1.0
		var hit: Array[GameEvent] = hit_enemy(state, player.id, enemy, power, chance, push, factor)
		events.append_array(hit)
		if weapon != null:
			events.append_array(StatusEffects.from_hit(state, enemy, hit, weapon.effect, weapon.effect_chance,
					weapon.effect_ticks, player.id))
	events.append_array(Animals.strike(state, player, direction, reach, arc_degrees, power, chance, weapon))
	return events


## Damages `enemy` with attack power `power` (attacker `attacker_id`: a player id, 0 for
## none): `enemy_hit` {entity_id, def_id, damage, crit, hp_left}; then either death
## (kill_enemy) or invulnerability and a knockback along `push` (not for EnemyDef.heavy).
## `factor` multiplies the damage rolled (StatusEffects.damage_factor). Ignores invulnerable
## or dead enemies (no events). Changes state.
static func hit_enemy(state: GameState, attacker_id: int, enemy: EntityState, power: int, p_crit_chance: float,
		push: Vector2, factor: float = 1.0) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if enemy.hp <= 0 or enemy.invulnerable_ticks > 0:
		return events
	var def: EnemyDef = Enemies.def_of(enemy)
	var defense: int = def.defense if def != null else 0
	var roll: Dictionary = roll_damage(power, defense, p_crit_chance, state.rng.stream(RNG_STREAM))
	var damage: int = roll["damage"]
	if factor != 1.0:
		damage = maxi(1, roundi(float(damage) * factor))
	enemy.hp = maxi(enemy.hp - damage, 0)
	events.append(GameEvent.new(&"enemy_hit", {
		"entity_id": enemy.id, "def_id": enemy.def_id, "damage": damage, "crit": roll["crit"],
		"hp_left": enemy.hp,
	}, attacker_id))
	if enemy.hp <= 0:
		events.append_array(kill_enemy(state, enemy, attacker_id))
		return events
	enemy.invulnerable_ticks = maxi(enemy.invulnerable_ticks, ENEMY_HIT_INVULNERABLE_TICKS)
	if def == null or not def.heavy:
		Motion.start_entity(enemy, Motion.knockback_motion(push), Motion.KNOCKBACK_TICKS)
	return events


## Removes `enemy` from the map: its loot (EnemyDef.loot, rolled like node drops from
## the RNG stream LOOT_STREAM) lands as ground items at its feet, and the killer (a
## player id; 0 = none) gets its XP. Events: `enemy_killed` {entity_id, def_id, killer,
## xp, position, loot: ground item entity ids}, then Progression.add_xp's events
## (`xp_gained` {amount, source: "kill"}, level-ups, skill unlocks) when a player got
## XP, then for the lair boss `boss_defeated` (LairBoss.on_killed), then the small ones a
## splitting slime leaves (EnemyPowers.split). A minor enemy (Enemies.is_minor) drops nothing
## and gives less XP; an elite drops more, gives more and may leave a blast (Elites). A kill
## soon after the last one gives more XP (KillStreak). Changes state.
static func kill_enemy(state: GameState, enemy: EntityState, killer_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var def: EnemyDef = Enemies.def_of(enemy)
	var xp: int = def.xp if def != null else 0
	var dropped: Array[int] = []
	if Elites.is_elite(enemy):
		xp *= Elites.XP_FACTOR
	var streak: Array[GameEvent] = KillStreak.on_kill(state, killer_id)
	if not streak.is_empty():
		xp *= KillStreak.multiplier(state.players[killer_id].kill_streak)
	if Enemies.is_minor(enemy):
		xp = roundi(float(xp) * Enemies.MINOR_XP_FACTOR)
	elif def != null:
		for drop: Array in Buffs.roll_drops(state.players.get(killer_id, null), def.loot,
				state.rng.stream(LOOT_STREAM)):
			var item_id: StringName = drop[0]
			var count: int = drop[1]
			dropped.append(GroundItems.spawn(state, item_id, count, enemy.position).id)
		if Elites.is_elite(enemy):
			dropped.append_array(Elites.drop_extra(state, enemy, def.loot, killer_id))
	enemy.hp = 0
	state.entities.erase(enemy.id)
	events.append(GameEvent.new(&"enemy_killed", {
		"entity_id": enemy.id, "def_id": enemy.def_id, "killer": killer_id, "xp": Difficulty.xp(state, xp),
		"position": enemy.position, "loot": dropped,
	}, killer_id))
	events.append_array(streak)
	events.append_array(Elites.on_killed(state, enemy, def, killer_id))
	events.append_array(Progression.add_xp(state, killer_id, xp, Progression.SOURCE_KILL))
	events.append_array(LairBoss.on_killed(state, enemy))
	if def != null and def.split_count > 0 and not Enemies.is_minor(enemy):
		events.append_array(EnemyPowers.split(state, enemy, def))
	return events


## The player's shield: an ItemDef with equip_slot "shield" in the equipment shield
## slot, else one in the selected hotbar slot; null when it has none.
static func active_shield(player: PlayerState) -> ItemDef:
	var equipped: StringName = player.equipment.get(SHIELD_SLOT, &"")
	if not equipped.is_empty():
		var def: ItemDef = ContentDB.item(equipped)
		if def != null and def.equip_slot == SHIELD_SLOT:
			return def
	var held: ItemDef = Gathering.held_item(player)
	if held != null and held.equip_slot == SHIELD_SLOT:
		return held
	return null


## True while the player's block counts: shield raised, a shield at hand, not fainted, not
## riding, not stunned.
static func is_blocking(player: PlayerState) -> bool:
	return is_blocking_when(player, player.blocking)


## is_blocking(), if the shield were `raised` (a co-op client knows that before the state does).
static func is_blocking_when(player: PlayerState, raised: bool) -> bool:
	return raised and not player.fainted and player.hp > 0 and player.mount == 0 \
			and active_shield(player) != null and not StatusEffects.has(player, StatusEffects.STUNNED)


## True when a hit from `source_pos` comes from within BLOCK_HALF_ANGLE_DEGREES of the
## player's facing (a source on the feet centre counts as frontal).
static func is_frontal(player: PlayerState, source_pos: Vector2) -> bool:
	var to_source: Vector2 = source_pos - Interaction.feet_center(player.position)
	if to_source.length_squared() < 0.000001:
		return true
	return absf(Vector2(player.facing).angle_to(to_source)) <= deg_to_rad(BLOCK_HALF_ANGLE_DEGREES) + 0.000001


## A hit on player `player_id` with attack power `raw` from `source_pos` (pixels; an
## enemy's body centre or a projectile's path), damage variance from `rng` (null: the
## RNG_STREAM stream). Ignored (no events) when the player is unknown, fainted, at 0 HP
## or invulnerable. Damage = raw - defense_of(), variance, minimum 1 (no crits), then
## the block reduction when blocked (see the class comment). The player becomes
## invulnerable for PLAYER_HIT_INVULNERABLE_TICKS and is knocked back away from
## `source_pos`. Events: `player_hit` {damage, hp_left, source, blocked}; at 0 HP the
## player faints (SurvivalSystem.faint: `player_fainted`). A hit ends fishing, a hard one
## throws a rider off (Riding.THROW_DAMAGE). Changes state.
static func damage_player(state: GameState, player_id: int, raw: int, source_pos: Vector2,
		rng: RandomNumberGenerator = null) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not state.players.has(player_id):
		return events
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0 or player.invulnerable_ticks > 0:
		return events
	if rng == null:
		rng = state.rng.stream(RNG_STREAM)
	var roll: Dictionary = roll_damage(raw, defense_of(player), 0.0, rng)
	var damage: int = roll["damage"]
	var blocked: bool = false
	if is_blocking(player) and is_frontal(player, source_pos) \
			and SurvivalSystem.spend_stamina(player, BLOCK_STAMINA_PER_HIT):
		blocked = true
		damage = maxi(1, roundi(float(damage) * (1.0 - active_shield(player).block_fraction)))
	player.hp = maxi(player.hp - damage, 0)
	player.invulnerable_ticks = maxi(player.invulnerable_ticks, PLAYER_HIT_INVULNERABLE_TICKS)
	events.append(GameEvent.new(&"player_hit", {
		"damage": damage, "hp_left": player.hp, "source": source_pos, "blocked": blocked,
	}, player_id))
	events.append_array(Sleep.get_up(state, player))
	events.append_array(Fishing.stop(player, "hit"))
	if damage > Riding.THROW_DAMAGE:
		events.append_array(Riding.dismount(state, player, "thrown"))
	if player.hp <= 0:
		events.append(SurvivalSystem.faint(player))
		return events
	var push: Vector2 = Interaction.feet_center(player.position) - source_pos
	if push.length_squared() < 0.000001:
		push = -Vector2(player.facing)
	if player.forced_skill != Motion.PULL:
		Motion.start(player, Motion.knockback_motion(push), Motion.KNOCKBACK_TICKS)
	return events


## Fires `weapon` (ranged) for `player` along `direction` (normalized): one ammo item
## is used up and a projectile starts at the feet centre (ProjectileSystem.spawn) with
## the weapon's range, attack power and the player's crit chance. Events:
## `projectile_spawned`, `inventory_changed`. Changes state.
static func fire(state: GameState, player: PlayerState, weapon: Weapon, direction: Vector2) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var ammo: StringName = weapon.ammo_id if not weapon.ammo_id.is_empty() else weapon.ammo_item
	if not player.inventory.remove(ammo, 1):
		return events
	var projectile: EntityState = ProjectileSystem.spawn(state, ProjectileSystem.TEAM_PLAYER, player.id,
			ammo, Interaction.feet_center(player.position), direction,
			weapon.def.projectile_speed_px if weapon.def.projectile_speed_px > 0.0 else PROJECTILE_SPEED_PX,
			weapon.reach_px, attack_power(player, weapon), player_crit_chance(player))
	var ammo_def: ItemDef = ContentDB.item(ammo)
	if ammo_def != null and not ammo_def.effect.is_empty():
		ProjectileSystem.set_effect(projectile, ammo_def.effect, ammo_def.effect_chance, ammo_def.effect_ticks)
	else:
		ProjectileSystem.set_effect(projectile, weapon.effect, weapon.effect_chance, weapon.effect_ticks)
	if weapon.def.pierce > 0:
		ThrownWeapons.make_piercing(projectile, weapon.style(), weapon.def.pierce)
		events.append(ThrownWeapons.spawned_event(projectile))
	else:
		events.append(ProjectileSystem.spawned_event(projectile))
	events.append(GameEvent.new(&"inventory_changed", {}, player.id))
	return events


## The strike of an attack skill of `player` along `direction` (arc shape; circle
## shape: all around; dash shape: when the dash ends): the melee weapon's arc and reach
## unless the skill sets its own, attack power x skill power. Changes state.
static func skill_strike(state: GameState, player: PlayerState, skill: SkillDef, direction: Vector2) -> Array[GameEvent]:
	var weapon: Weapon = melee_weapon(player)
	var arc: float = skill.arc_degrees if skill.arc_degrees > 0.0 else weapon.arc_degrees
	if skill.shape == SkillDef.SHAPE_CIRCLE or skill.shape == SkillDef.SHAPE_WHIRL:
		arc = 360.0
	var reach: float = skill.reach_px * Buffs.reach_factor(player) if skill.reach_px > 0.0 else weapon.reach_px
	var power: int = roundi(float(attack_power(player, weapon)) * skill.power)
	var events: Array[GameEvent] = melee_strike(state, player, direction, reach, arc, power, weapon)
	if landed(events):
		player.sure_crit_ticks = 0
	return events

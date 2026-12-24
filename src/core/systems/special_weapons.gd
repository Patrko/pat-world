class_name SpecialWeapons
extends RefCounted
## Attacks of the weapons with an ItemDef.attack_style (SPEC 11.7), called by AttackCommand
## for everything that is not a plain swing or shot. Static; attack() changes state.
##
## - bomb: one of the held stack is thrown to the aimed place, over anything; it lies there
##   until its fuse (BOMB_FUSE_TICKS from the throw) ends and blows up (Blast.bomb).
## - fireball: flies straight and explodes at the first body, obstacle or the end of its way.
## - shards: projectile_count shots spread over spread_degrees.
## - lightning: hits at once: the nearest body within reach_px and spread_degrees of the aim
##   and in sight, then the nearest other one within chain_range_px of it, up to
##   chain_targets. The wet take twice the damage. With nothing there it only flashes.
## - boomerang: flies out and comes back, hitting on both ways; one at a time
##   (ThrownWeapons.boomerang_of). The item stays in the bag.
## - slam: a swing all around with the weapon's effect.
## - bolt: Combat.fire with ItemDef.pierce.
## - grapple: Grapple.
## - star: a swing; every ItemDef.combo_hits-th swing that hits something
##   (PlayerState.combo_hits) also sends a star that flies through everything it hits.
##
## Staffs (ItemDef.charge_item): a shot uses one charge of the held stack
## (ItemStack.data KEY_CHARGES, a float); an empty staff takes a new charge_item from the bag
## by itself, which gives charge_shots. charges_left() counts both.
##
## Events (player_id = the attacker), all after `attack_swung`:
## - `projectile_spawned` with "style" (ItemDef.attack_style), see ThrownWeapons;
## - `lightning_struck` {from: Vector2, positions: Array[Vector2], entity_ids: Array[int],
##   wet: Array[bool]}: the bolt from `from` through the bodies hit; with nothing hit one
##   position (where it ends) and no ids;
## - `ground_slam` {position, radius};
## - `charges_changed` {item, loaded (shots in the staff), left (charges_left)};
## - the hits, as with every weapon.

const KEY_CHARGES: String = "charges"
const BOMB_FUSE_TICKS: int = 24
## A throw never lands nearer than this.
const BOMB_MIN_PX: float = 12.0
const STAR_RANGE_PX: float = 144.0
const STAR_SPEED_PX: float = 220.0
## Damage of the star compared with the swing.
const STAR_POWER: float = 0.9
## Smallest cone (degrees) in which lightning looks for its first target.
const _MIN_CONE_DEGREES: float = 1.0


## True when `def` attacks in a way of its own (not only a swing or an ammo shot).
static func is_special_item(def: ItemDef) -> bool:
	return def != null and not def.attack_style.is_empty()


## True when `def` works at a distance without ammo, whatever stands in front of the player.
static func is_far_item(def: ItemDef) -> bool:
	return def != null and ItemDef.FAR_STYLES.has(def.attack_style)


## Shots the staff in `player`'s hand still has, with the crystals in the bag; 0 when it holds
## no staff. Pure.
static func charges_left(player: PlayerState) -> int:
	var def: ItemDef = Gathering.held_item(player)
	if def == null or def.charge_item.is_empty():
		return 0
	return charges_loaded(player) + player.inventory.count_of(def.charge_item) * def.charge_shots


## Shots in the held staff itself.
static func charges_loaded(player: PlayerState) -> int:
	var stack: ItemStack = player.inventory.get_slot(player.hotbar_index)
	var def: ItemDef = Gathering.held_item(player)
	if stack == null or def == null or def.charge_item.is_empty():
		return 0
	return clampi(SerialUtil.to_int(stack.data.get(KEY_CHARGES), 0), 0, def.charge_shots)


## Why `player` cannot attack with `weapon` now ("" when it can), beyond the cooldown, ammo and
## stamina rules of AttackCommand. `feet`: where it stands when the attack happens. Pure.
static func check(state: GameState, player: PlayerState, weapon: Combat.Weapon, feet: Vector2,
		direction: Vector2) -> String:
	if weapon.def == null:
		return ""
	if not weapon.def.charge_item.is_empty() and charges_left(player) <= 0:
		return "needs a mana crystal"
	match weapon.style():
		ItemDef.STYLE_BOOMERANG:
			if ThrownWeapons.boomerang_of(state, player.id) != null:
				return "the boomerang is still flying"
		ItemDef.STYLE_GRAPPLE:
			return Grapple.plan(state, player, feet, direction, weapon.reach_px).reason
	return ""


## The attack itself (class comment). `distance`: pixels to the aimed place, 0 = as far as it
## goes. Call only when check() is "". Changes state.
static func attack(state: GameState, player: PlayerState, weapon: Combat.Weapon, direction: Vector2,
		distance: float) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var def: ItemDef = weapon.def
	if not def.charge_item.is_empty():
		_use_charge(player, def, events)
	match weapon.style():
		ItemDef.STYLE_BOMB:
			_throw_bomb(state, player, weapon, direction, distance, events)
		ItemDef.STYLE_FIREBALL, ItemDef.STYLE_SHARDS:
			for i: int in def.projectile_count:
				var turn: float = 0.0
				if def.projectile_count > 1:
					turn = deg_to_rad(def.spread_degrees) * (float(i) / float(def.projectile_count - 1) - 0.5)
				events.append(ThrownWeapons.spawned_event(ThrownWeapons.shoot(state, player, weapon, direction.rotated(turn))))
		ItemDef.STYLE_LIGHTNING:
			_lightning(state, player, weapon, direction, events)
		ItemDef.STYLE_BOOMERANG:
			events.append(ThrownWeapons.spawned_event(ThrownWeapons.throw_boomerang(state, player, weapon, direction)))
		ItemDef.STYLE_GRAPPLE:
			events.append_array(Grapple.use(state, player, direction, weapon.reach_px))
		ItemDef.STYLE_BOLT:
			events.append_array(Combat.fire(state, player, weapon, direction))
		ItemDef.STYLE_SLAM, ItemDef.STYLE_STAR:
			var hits: Array[GameEvent] = Combat.melee_strike(state, player, direction, weapon.reach_px, weapon.arc_degrees,
					Combat.attack_power(player, weapon), weapon)
			if weapon.style() == ItemDef.STYLE_SLAM:
				events.append(GameEvent.new(&"ground_slam", {"position": Interaction.feet_center(player.position),
						"radius": weapon.reach_px}, player.id))
			events.append_array(hits)
			if weapon.style() == ItemDef.STYLE_STAR and Combat.landed(hits):
				_count_star(state, player, weapon, direction, events)
	return events


static func _use_charge(player: PlayerState, def: ItemDef, events: Array[GameEvent]) -> void:
	var stack: ItemStack = player.inventory.get_slot(player.hotbar_index)
	var loaded: int = charges_loaded(player)
	if loaded <= 0:
		if not player.inventory.remove(def.charge_item, 1):
			return
		loaded = def.charge_shots
	loaded -= 1
	if loaded > 0:
		stack.data[KEY_CHARGES] = float(loaded)
	else:
		stack.data.erase(KEY_CHARGES)
	events.append(GameEvent.new(&"charges_changed",
			{"item": def.id, "loaded": loaded, "left": charges_left(player)}, player.id))
	events.append(GameEvent.new(&"inventory_changed", {}, player.id))


static func _throw_bomb(state: GameState, player: PlayerState, weapon: Combat.Weapon, direction: Vector2,
		distance: float, events: Array[GameEvent]) -> void:
	if player.inventory.take(player.hotbar_index, 1) == null:
		return
	var way: float = weapon.reach_px
	if is_finite(distance) and distance > 0.0:
		way = clampf(distance, BOMB_MIN_PX, weapon.reach_px)
	events.append(ThrownWeapons.spawned_event(ThrownWeapons.throw_bomb(state, player, weapon, direction, way,
			BOMB_FUSE_TICKS)))
	events.append(GameEvent.new(&"inventory_changed", {}, player.id))


static func _count_star(state: GameState, player: PlayerState, weapon: Combat.Weapon, direction: Vector2,
		events: Array[GameEvent]) -> void:
	player.combo_hits += 1
	if player.combo_hits < weapon.def.combo_hits:
		return
	player.combo_hits = 0
	events.append(ThrownWeapons.spawned_event(ThrownWeapons.throw_star(state, player, weapon, direction, STAR_SPEED_PX,
			STAR_RANGE_PX, STAR_POWER)))


static func _lightning(state: GameState, player: PlayerState, weapon: Combat.Weapon, direction: Vector2,
		events: Array[GameEvent]) -> void:
	var origin: Vector2 = Interaction.feet_center(player.position)
	var targets: Array[EntityState] = lightning_targets(state, origin, direction, weapon)
	var positions: Array[Vector2] = []
	var ids: Array[int] = []
	var wet: Array[bool] = []
	for target: EntityState in targets:
		positions.append(Enemies.body_center(target))
		ids.append(target.id)
		wet.append(StatusEffects.has(target, StatusEffects.WET))
	if targets.is_empty():
		positions.append(_free_end(state, origin, direction, weapon.reach_px))
	events.append(GameEvent.new(&"lightning_struck",
			{"from": origin, "positions": positions, "entity_ids": ids, "wet": wet}, player.id))
	var power: int = Combat.attack_power(player, weapon)
	var crit: float = Combat.player_crit_chance(player)
	for i: int in targets.size():
		var from: Vector2 = origin if i == 0 else positions[i - 1]
		events.append_array(ThrownWeapons.hit_body(state, player.id, targets[i], power, crit, positions[i] - from,
				StatusEffects.damage_factor(targets[i], StatusEffects.DAMAGE_LIGHTNING), weapon.effect,
				weapon.effect_chance, weapon.effect_ticks))


## Whom a bolt from `origin` along `direction` hits, in order (class comment). Pure.
static func lightning_targets(state: GameState, origin: Vector2, direction: Vector2,
		weapon: Combat.Weapon) -> Array[EntityState]:
	var out: Array[EntityState] = []
	var bodies: Array[EntityState] = ThrownWeapons.hittable(state)
	var from: Vector2 = origin
	while out.size() < weapon.def.chain_targets:
		var best: EntityState = null
		var best_distance: float = INF
		for body: EntityState in bodies:
			if out.has(body):
				continue
			var center: Vector2 = Enemies.body_center(body)
			var distance: float = from.distance_to(center)
			if distance >= best_distance:
				continue
			if out.is_empty():
				if not Combat.sector_hits_circle(origin, direction, weapon.reach_px,
						maxf(weapon.def.spread_degrees, _MIN_CONE_DEGREES), center, body.radius):
					continue
			elif distance > weapon.def.chain_range_px + body.radius:
				continue
			if EnemyAI.has_line_of_sight(state, from, center):
				best = body
				best_distance = distance
		if best == null:
			break
		out.append(best)
		from = Enemies.body_center(best)
	return out


static func _free_end(state: GameState, origin: Vector2, direction: Vector2, reach: float) -> Vector2:
	var way: float = 0.0
	while way + 4.0 <= reach \
			and not ProjectileSystem.blocks_projectile(state, WorldMap.world_to_tile(origin + direction * (way + 4.0))):
		way += 4.0
	return origin + direction * way

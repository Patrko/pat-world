class_name CombatInput
extends RefCounted
## Pure client-side helpers for the local player's combat input (task 16a): the aim,
## which command a click or the interact key produces, and whether a command would
## validate now, so PlayerController only sends commands the server accepts (holding a
## key never spams rejections). The checks mirror the commands' validate() rules for
## the cooldown and stamina gates; `stamina` is what the player has left in this tick
## after the commands already sent in it (commands apply in order before the systems).
## Static; reads state, never changes it.

## Aims shorter than this (px) count as no aim (the facing is used).
const MIN_AIM_PX: float = 0.5


## Direction (normalized) from the body centre of a player whose feet are at `feet`
## (Interaction.feet_center: the centre of its swings and the start of its arrows) to
## the world point `target`; zero when the point is on the centre.
static func aim(feet: Vector2, target: Vector2) -> Vector2:
	var d: Vector2 = target - Interaction.feet_center(feet)
	if not d.is_finite() or d.length() < MIN_AIM_PX:
		return Vector2.ZERO
	return d.normalized()


## Whole pixels from that centre to `target`, for the attacks and skills that aim at a place
## (AttackCommand.distance); at least 1.
static func aim_distance(feet: Vector2, target: Vector2) -> int:
	var length: float = (target - Interaction.feet_center(feet)).length()
	return maxi(roundi(length), 1) if is_finite(length) and length < 100000.0 else 0


## Facing (and attack row) for `aim_dir`: the cardinal nearest to it, horizontal on
## exact diagonals (Combat.cardinal, what the server sets); `current` for no aim.
static func aim_facing(aim_dir: Vector2, current: Vector2i) -> Vector2i:
	if aim_dir == Vector2.ZERO or not aim_dir.is_finite():
		return current
	return Combat.cardinal(aim_dir)


## The tile in front of feet position `feet` facing `facing` (the interaction target).
static func tile_in_front(feet: Vector2, facing: Vector2i) -> Vector2i:
	return WorldMap.world_to_tile(Interaction.feet_center(feet)) + facing


## What a click (attack / use) sends: HeldItemActions.command_for on `tile` with `aim_dir`
## (harvest, eat, gather, farm, place, remove, else an AttackCommand). Null only for an
## unknown player.
static func click_command(state: GameState, player_id: int, tile: Vector2i, aim_dir: Vector2) -> Command:
	return HeldItemActions.command_for(state, player_id, tile, aim_dir)


## What the interact key sends on `tile` (door/chest/bed, harvest, gather), or null.
static func interact_command(state: GameState, player_id: int, tile: Vector2i) -> Command:
	return HeldItemActions.interact_for(state, player_id, tile)


## True for commands that repeat while their key is held (on their cooldown): attacks
## and gathering. Everything else is sent once per press.
static func repeats_on_hold(cmd: Command) -> bool:
	return cmd is AttackCommand or cmd is GatherCommand


## True for commands that use the shared action cooldown (only one per tick).
static func uses_action_cooldown(cmd: Command) -> bool:
	return cmd is AttackCommand or cmd is GatherCommand or cmd is HarvestCommand or cmd is TillCommand \
			or cmd is PlantCommand or cmd is WaterCommand or cmd is RepairStructureCommand or cmd is DigSandCommand \
			or cmd is PlantSaplingCommand or cmd is DigCommand


## True when `player` can act at all (not fainted, HP left).
static func can_act(player: PlayerState) -> bool:
	return not player.fainted and player.hp > 0 and not StatusEffects.has(player, StatusEffects.STUNNED)


## Ticks until `player` may use the action cooldown again: `known` when that is not negative
## (a co-op client counts on its own, the state is behind), else the state's.
static func cooldown_left(player: PlayerState, known: int = -1) -> int:
	return known if known >= 0 else player.action_cooldown_ticks


## The action cooldown `cmd` starts (0 for a command that does not use it).
static func cooldown_of(cmd: Command, player: PlayerState) -> int:
	if cmd is AttackCommand:
		return Combat.weapon_of(player).cooldown_ticks
	return Gathering.COOLDOWN_TICKS if uses_action_cooldown(cmd) else 0


## True when an AttackCommand would validate: action cooldown over (cooldown_left), ammo for
## a ranged weapon, `stamina` >= the weapon's cost.
static func can_attack(player: PlayerState, stamina: float, cooldown: int = -1) -> bool:
	if not can_act(player) or cooldown_left(player, cooldown) > 0:
		return false
	var weapon: Combat.Weapon = Combat.weapon_of(player)
	if weapon.is_ranged() and weapon.ammo_id.is_empty():
		return false
	return stamina >= weapon.stamina_cost


## Why the special weapon of `attack` cannot be used now although can_attack() holds
## (SpecialWeapons.check); "" when it can.
static func attack_problem(state: GameState, player: PlayerState, feet: Vector2, attack: AttackCommand) -> String:
	return SpecialWeapons.check(state, player, Combat.weapon_of(player), feet,
			Combat.direction_or_facing(attack.aim, player.facing))


## True when a click that cannot work is sent all the same, so the server tells the player why:
## an empty staff, a hook with nothing to hold on to.
static func wants_answer(cmd: Command, state: GameState, player: PlayerState, stamina: float, cooldown: int = -1) -> bool:
	return cmd is AttackCommand and can_attack(player, stamina, cooldown) \
			and ThrownWeapons.boomerang_of(state, player.id) == null \
			and SpecialWeapons.is_special_item(Combat.weapon_of(player).def)


## The pull the hook starts for `cmd` when `player` stands at `feet`, or null when it is no hook,
## does not work or pulls something to the player.
static func pull_of(cmd: Command, state: GameState, player: PlayerState, feet: Vector2) -> Grapple.Plan:
	if not cmd is AttackCommand:
		return null
	var weapon: Combat.Weapon = Combat.weapon_of(player)
	if weapon.style() != ItemDef.STYLE_GRAPPLE:
		return null
	var plan: Grapple.Plan = Grapple.plan(state, player, feet,
			Combat.direction_or_facing((cmd as AttackCommand).aim, player.facing), weapon.reach_px)
	return plan if plan.reason.is_empty() and plan.body == null else null


## True when a DodgeCommand would validate.
static func can_dodge(player: PlayerState, stamina: float) -> bool:
	return can_act(player) and player.mount == 0 and player.forced_ticks_left <= 0 \
			and player.dodge_cooldown_ticks <= 0 \
			and stamina >= Combat.DODGE_STAMINA_COST


## The skill in `slot` that a UseSkillCommand would use now, or null when it would be
## rejected (empty slot, unknown, locked, on cooldown, not enough `stamina`, a dash
## while `dashing`: a forced motion runs or starts this tick).
static func usable_skill(player: PlayerState, slot: int, stamina: float, dashing: bool) -> SkillDef:
	if not can_act(player) or slot < 0 or slot >= PlayerState.SKILL_SLOT_COUNT:
		return null
	var skill_id: StringName = player.skill_slots[slot]
	if skill_id.is_empty():
		return null
	var skill: SkillDef = ContentDB.skill(skill_id)
	if skill == null or player.level < skill.unlock_level:
		return null
	if player.skill_cooldowns.get(skill_id, 0) > 0 or stamina < skill.stamina_cost:
		return null
	if (skill.shape == SkillDef.SHAPE_DASH or skill.shape == SkillDef.SHAPE_SHADOW) and dashing:
		return null
	return skill


## True when a GatherCommand on `tile` would validate for a player whose feet will be at
## `feet` when it applies: a live node, or a stump or sapling to dig out, cooldown over
## (cooldown_left), stamina, in reach.
static func can_gather(state: GameState, player: PlayerState, feet: Vector2, tile: Vector2i,
		stamina: float, cooldown: int = -1) -> bool:
	if not can_act(player) or cooldown_left(player, cooldown) > 0 or stamina < Gathering.STAMINA_COST:
		return false
	if state.world.live_node_at(tile).is_empty() and not Stumps.can_dig_out(state.world, tile):
		return false
	return Gathering.in_reach(feet, tile)


## True when a PlaceStructureCommand on `tile` would validate for a player whose feet
## will be at `feet` when it applies (task 16b): the placement ghost is valid
## (Building.place_check() on the state now: PlacementGhost shows the same) and, after
## this tick's move, the tile is still in reach and a blocking structure would not
## overlap the player's own body.
static func can_place(state: GameState, player: PlayerState, feet: Vector2, tile: Vector2i) -> bool:
	if not Building.place_check(state, player.id, tile).is_empty():
		return false
	if not Gathering.in_reach(feet, tile):
		return false
	var def: StructureDef = Building.held_structure(player)
	return def != null and not (def.blocks and Collision.tiles_under(feet, Collision.PLAYER_BOX).has(tile))


## True when `cmd` passes the cooldown and stamina gates now (attack, gather, farming)
## or, for a placement, the ghost's validity (can_place: no rejection for a red ghost);
## other commands are always sent (once per press) and the server explains a rejection.
## `cooldown`: see cooldown_left().
static func is_ready(cmd: Command, state: GameState, player: PlayerState, feet: Vector2, stamina: float,
		cooldown: int = -1) -> bool:
	if cmd is AttackCommand:
		return can_attack(player, stamina, cooldown) \
				and attack_problem(state, player, feet, cmd as AttackCommand).is_empty()
	if cmd is GatherCommand:
		return can_gather(state, player, feet, (cmd as GatherCommand).tile, stamina, cooldown)
	if cmd is PlaceStructureCommand:
		return can_place(state, player, feet, (cmd as PlaceStructureCommand).tile)
	if uses_action_cooldown(cmd):
		return can_act(player) and cooldown_left(player, cooldown) <= 0 and stamina >= Farming.STAMINA_COST
	return true


## Stamina `cmd` spends when applied (0 for commands without a cost).
static func stamina_cost(cmd: Command, player: PlayerState) -> float:
	if cmd is AttackCommand:
		return Combat.weapon_of(player).stamina_cost
	if cmd is GatherCommand:
		return Gathering.STAMINA_COST
	if uses_action_cooldown(cmd):
		return Farming.STAMINA_COST
	return 0.0

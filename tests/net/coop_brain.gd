class_name CoopBrain
extends RefCounted
## Decides what a player of the co-op tests does in a world of CoopLand: every few seconds
## another thing out of everything version 2.0 has (PLANS), really carried out: it walks there,
## takes the tool out of the bag or a chest, and does it. think() fills the PlayerController
## input of one tick (walking, dodging, blocking, clicks, skills) and gives the commands that
## the panels and the interact key would send to `send`. It only reads the state of its own
## computer. Used by CoopBot (real processes) and CoopShadow (one process).

const PLANS: Array[StringName] = [&"hunt", &"tame", &"wolf", &"tend", &"tend", &"ride", &"ride", &"fish", &"fish", &"treasure", &"stump",
		&"gather", &"sapling", &"build", &"build", &"hammer", &"use", &"use", &"stock", &"fight", &"fight", &"bomb", &"hook",
		&"potion", &"skill", &"skill", &"talk", &"talk", &"farm", &"craft", &"monkey", &"egg", &"chores"]
const PLAN_TICKS: int = 260
const WEAPONS: Array[StringName] = [&"iron_sword", &"dragon_sword", &"star_sword", &"war_hammer", &"fire_staff", &"ice_staff",
		&"lightning_staff", &"boomerang", &"crossbow", &"bow", &"bomb", &"obsidian_sword", &"spear"]
const FAR: Array[StringName] = [&"fire_staff", &"ice_staff", &"lightning_staff", &"boomerang", &"crossbow", &"bow", &"bomb"]
## Ticks to wait for an answer before the same is asked again.
const PATIENCE: int = 12
const _TILE: float = float(WorldMap.TILE_SIZE)

var player_id: int = 0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## (Command) -> void; the brain sets the player.
var send: Callable
## Middle of the camp (CoopLand.prepare()).
var camp: Vector2i = Vector2i.ZERO
## Plans allowed, empty = all of PLANS (the evening's sleep comes by itself).
var only: Array[StringName] = []
## Own feet as the player sees them (predicted).
var at: Vector2 = Vector2.ZERO
var plan: StringName = &""
## Plan -> times started.
var done: Dictionary[StringName, int] = {}

var _ticks_left: int = 0
var _tick: int = 0
var _wait: int = 0
var _weapon: StringName = &""
var _item: StringName = &""
var _target: int = 0
var _spot: Vector2i = Vector2i(-1, -1)
var _path: Array[Vector2i] = []
var _path_goal: Vector2i = Vector2i(-1, -1)
var _path_age: int = 0
var _still: int = 0
var _last_at: Vector2 = Vector2.ZERO
var _detour: int = 0
var _dir: Vector2i = Vector2i.ZERO
var _tap: int = 0
var _pull_in: int = 0


## One tick for `player`, whose feet are at `p_at`.
func think(state: GameState, player: PlayerState, p_at: Vector2, input: PlayerController.TickInput) -> void:
	at = p_at
	_tick += 1
	_ticks_left -= 1
	_wait = maxi(_wait - 1, 0)
	if player.fainted:
		return
	var phase: StringName = state.clock.phase()
	var evening: bool = phase == ClockState.PHASE_DUSK or phase == ClockState.PHASE_NIGHT
	# Every second night everybody goes to bed, the others are for fights.
	if evening and only.is_empty() and state.clock.day % 2 == 0 and not BloodMoon.keeps_awake(state):
		if plan != &"sleep":
			_begin(state, player, &"sleep")
	elif _ticks_left <= 0 or plan.is_empty():
		var plans: Array[StringName] = PLANS if only.is_empty() else only
		var next: StringName = plans[rng.randi_range(0, plans.size() - 1)]
		if only.is_empty() and rng.randf() < 0.2 and _dragon(state) != null:
			next = &"dragon"
		if BloodMoon.is_active(state) and rng.randf() < 0.6:
			next = [&"fight", &"skill", &"stock", &"hammer"][rng.randi_range(0, 3)]
		_begin(state, player, next)
	if player.mount != 0 and plan != &"ride" and plan != &"monkey" and _wait == 0:
		_ask(DismountCommand.new())
	if player.sleeping and plan != &"sleep":
		input.move_dir = Vector2i.DOWN
	call("_plan_" + String(plan), state, player, input)
	if player.hp < player.max_hp / 2 and _tick % 40 == 0:
		_heal(player)
	if rng.randf() < 0.004:
		_give(PingCommand.new(WorldMap.world_to_tile(at) + Vector2i(rng.randi_range(-9, 9), rng.randi_range(-9, 9))))
	if player_id == GameState.OWNER_ID and only.is_empty() and _tick % 4000 == 3999:
		_give(SetDifficultyCommand.new(Difficulty.IDS[rng.randi_range(0 if rng.randf() < 0.3 else 1, 3)]))
	_still = _still + 1 if input.move_dir != Vector2i.ZERO and at.distance_to(_last_at) < 0.5 else 0
	_last_at = at


func _begin(state: GameState, player: PlayerState, next: StringName) -> void:
	plan = next
	done[next] = done.get(next, 0) + 1
	_ticks_left = PLAN_TICKS
	_wait = 0
	_target = 0
	_spot = Vector2i(-1, -1)
	_path.clear()
	_path_goal = Vector2i(-1, -1)
	_weapon = WEAPONS[rng.randi_range(0, WEAPONS.size() - 1)]
	match next:
		&"fish":
			_spot = _near_tile(state, 26, func(tile: Vector2i) -> bool: return Terrain.is_water(state.world.terrain_at(tile)) \
					and not state.world.has_structure_or_floor(tile))
			_ticks_left = 500
		&"stump":
			_spot = _near_tile(state, 20, func(tile: Vector2i) -> bool: return Stumps.can_dig_out(state.world, tile))
		&"gather", &"hook":
			_spot = _near_tile(state, 20, func(tile: Vector2i) -> bool:
				return not state.world.live_node_at(tile).is_empty() and rng.randf() < 0.3)
		&"treasure":
			var marks: Array[Vector2i] = Treasure.marks(player)
			_spot = marks[0] if not marks.is_empty() else _spot
			_ticks_left = 900
		&"build":
			var ids: Array[StringName] = ContentDB.structure_ids()
			_item = ids[rng.randi_range(0, ids.size() - 1)]
			if _item == &"moon_chest" or _item == &"dragon_egg":
				_item = &"wall"
		&"use", &"stock":
			_spot = _near_tile(state, 14, func(tile: Vector2i) -> bool:
				var def: StructureDef = state.world.structure_def_at(tile)
				if def == null or rng.randf() > 0.35:
					return false
				return def.container_slots > 0 if next == &"stock" else (def.interact != StructureDef.INTERACT_NONE or Campfires.is_out(state.world, tile)))
		&"potion":
			var usable: Array[StringName] = []
			for id: StringName in ContentDB.item_ids():
				if ContentDB.item(id).is_usable():
					usable.append(id)
			_item = usable[rng.randi_range(0, usable.size() - 1)]
		&"skill":
			var skills: Array[StringName] = ContentDB.skill_ids()
			_ask(AssignSkillCommand.new(rng.randi_range(0, 1), skills[rng.randi_range(0, skills.size() - 1)]))
		&"tend":
			_item = &"saddle" if rng.randf() < 0.2 else &""
		&"ride":
			_ticks_left = 420
		&"talk", &"farm":
			_ticks_left = 400
		&"dragon":
			_ticks_left = 700
		&"sleep":
			_ticks_left = 100000


func _over() -> void:
	_ticks_left = mini(_ticks_left, 0)


func _give(cmd: Command) -> void:
	cmd.player_id = player_id
	send.call(cmd)


## Sends `cmd` and then waits for what comes of it.
func _ask(cmd: Command, ticks: int = PATIENCE) -> void:
	_wait = ticks
	_give(cmd)


# --- walking and things -------------------------------------------------------------------

func _wander(input: PlayerController.TickInput) -> void:
	_detour -= 1
	if _detour <= 0:
		_detour = rng.randi_range(5, 45)
		_dir = Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
		if rng.randf() < 0.15:
			_tap = 2
	input.move_dir = _dir
	input.shift_down = _detour % 3 == 0 if _tap == 0 else _tap == 2
	_tap = maxi(_tap - 1, 0)


## Walks towards `goal` around what is in the way; true when within `reach` pixels.
func _go(state: GameState, goal: Vector2, reach: float, input: PlayerController.TickInput) -> bool:
	if at.distance_to(goal) <= reach:
		return true
	if _still > 8:
		_detour = 10
		_dir = Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
		_still = 0
		_path_age = 1000
	if _detour > 0:
		_detour -= 1
		input.move_dir = _dir
		return false
	var here: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(at))
	var there: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(goal))
	_path_age += 1
	if _path_age > 60 or (_path_goal.distance_squared_to(there) > 4 and _path_age > 10):
		_path_age = 0
		_path_goal = there
		_path = NpcPaths.find(state, here, there, here, 18)
	while not _path.is_empty() and at.distance_to(LairBoss.feet_on_tile(_path[0], Collision.PLAYER_BOX)) < 5.0:
		_path.pop_front()
	var to: Vector2 = goal - at if _path.is_empty() else LairBoss.feet_on_tile(_path[0], Collision.PLAYER_BOX) - at
	input.move_dir = Vector2i(int(signf(to.x)) if absf(to.x) > 2.5 else 0, int(signf(to.y)) if absf(to.y) > 2.5 else 0)
	input.shift_down = at.distance_to(goal) > 90.0
	return false


## Next to `tile`, so that it can be worked on.
func _go_to_tile(state: GameState, tile: Vector2i, input: PlayerController.TickInput) -> bool:
	return Gathering.in_reach(at, tile) or _go(state, WorldMap.tile_to_world(tile), 14.0, input)


## The nearest tile within `radius` for which `good` is true, or (-1, -1).
func _near_tile(state: GameState, radius: int, good: Callable) -> Vector2i:
	var here: Vector2i = WorldMap.world_to_tile(at)
	for ring: int in radius + 1:
		for d: int in range(-ring, ring + 1):
			for tile: Vector2i in [here + Vector2i(d, -ring), here + Vector2i(d, ring), here + Vector2i(-ring, d), here + Vector2i(ring, d)]:
				if state.world.map.in_bounds(tile) and good.call(tile):
					return tile
	return Vector2i(-1, -1)


## The held item is `id`; else gets it into the hand: from the bag, or out of a chest near by.
## False until it is there; without one anywhere the plan is over.
func _hold(state: GameState, player: PlayerState, id: StringName, input: PlayerController.TickInput) -> bool:
	var held: ItemStack = player.inventory.get_slot(player.hotbar_index)
	if held != null and held.item_id == id:
		return true
	if _wait > 0:
		return false
	for slot: int in Inventory.SIZE:
		var stack: ItemStack = player.inventory.get_slot(slot)
		if stack == null or stack.item_id != id:
			continue
		if slot < Inventory.HOTBAR_SIZE:
			_ask(SelectHotbarCommand.new(slot))
		else:
			_ask(MoveItemCommand.new(slot, rng.randi_range(0, Inventory.HOTBAR_SIZE - 1)))
		return false
	_fetch(state, player, id, input)
	return false


## Takes `id` out of the nearest container that has it (into an empty slot, or in exchange).
func _fetch(state: GameState, player: PlayerState, id: StringName, input: PlayerController.TickInput) -> void:
	var best: Vector2i = Vector2i(-1, -1)
	var best_slot: int = -1
	for tile: Vector2i in state.world.structures:
		var box: Inventory = state.world.container_at(tile)
		if box == null or (best_slot >= 0 and WorldMap.tile_to_world(tile).distance_to(at) >= WorldMap.tile_to_world(best).distance_to(at)):
			continue
		for i: int in box.slot_count():
			if box.get_slot(i) != null and box.get_slot(i).item_id == id:
				best = tile
				best_slot = i
				break
	if best_slot < 0 or WorldMap.tile_to_world(best).distance_to(at) > 40.0 * _TILE:
		_over()
		return
	if not Building.container_in_range(at, best):
		_go(state, WorldMap.tile_to_world(best), 12.0, input)
		return
	var to: int = player.inventory.first_empty_slot()
	_ask(ContainerMoveCommand.new(best, best_slot, ContainerMoveCommand.PLAYER, to if to >= 0 else rng.randi_range(8, 21), -1))


func _heal(player: PlayerState) -> void:
	for slot: int in Inventory.SIZE:
		var stack: ItemStack = player.inventory.get_slot(slot)
		if stack != null and ContentDB.item(stack.item_id).heal_value > 0:
			_give(UseItemCommand.new(slot))
			return


func _entity_near(list: Array[EntityState], tiles: float, good: Callable) -> EntityState:
	var best: EntityState = null
	for entity: EntityState in list:
		if entity.position.distance_to(at) <= tiles * _TILE and (best == null or entity.position.distance_to(at) < best.position.distance_to(at)) \
				and good.call(entity):
			best = entity
	return best


## Goes for `body` with the weapon of this plan, clicking.
func _attack(state: GameState, player: PlayerState, body: EntityState, input: PlayerController.TickInput) -> void:
	if not _hold(state, player, _weapon, input):
		return
	var center: Vector2 = Enemies.body_center(body)
	input.has_aim = true
	input.aim_point = center
	var reach: float = 80.0 if FAR.has(_weapon) else 18.0
	if _go(state, body.position, reach + body.radius, input) or _tick % 11 == 0:
		input.attack_down = true
		input.attack_pressed = _tick % 7 == 0


# --- plans --------------------------------------------------------------------------------

func _plan_hunt(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	var animal: EntityState = _entity_near(Animals.all(state), 24.0, Animals.is_huntable)
	if animal == null:
		_over()
		return
	_attack(state, player, animal, input)


func _plan_tame(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	var animal: EntityState = Animals.by_id(state, _target)
	if animal == null or Animals.is_tamed(animal):
		animal = _entity_near(Animals.all(state), 28.0, func(a: EntityState) -> bool:
			return Animals.is_huntable(a) and Animals.def_of(a).is_tameable())
	if animal == null:
		_over()
		return
	_target = animal.id
	if _hold(state, player, Animals.def_of(animal).food, input) and _touch(state, player, animal, input) and _wait == 0:
		_ask(AnimalCommand.new(animal.id, Animals.ACTION_FEED))


## Walks up to `body`; true in reach for the interact key.
func _touch(state: GameState, player: PlayerState, body: EntityState, input: PlayerController.TickInput) -> bool:
	if Animals.in_reach(player, body):
		return true
	_go(state, body.position, 4.0, input)
	return false


## A wild wolf: make it weak, then the bone.
func _plan_wolf(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	var wolf: EntityState = _entity_near(Enemies.living(state), 30.0, func(e: EntityState) -> bool: return Pets.def_for_enemy(e) != null)
	if wolf == null:
		_over()
	elif Pets.is_weak(wolf):
		if _hold(state, player, Pets.def_for_enemy(wolf).food, input) and _touch(state, player, wolf, input) and _wait == 0:
			_ask(AnimalCommand.new(wolf.id, Animals.ACTION_FEED), 6)
	else:
		_weapon = &"wooden_sword"
		_attack(state, player, wolf, input)


## Goes to a tame animal and does what the interact key offers.
func _plan_tend(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	var animal: EntityState = Animals.by_id(state, _target)
	if animal == null or not Animals.is_tamed(animal):
		var tame: Array[EntityState] = Animals.tamed_near(state, at, 24.0 * _TILE)
		if tame.is_empty():
			_over()
			return
		animal = tame[rng.randi_range(0, tame.size() - 1)]
		_target = animal.id
		if _item != &"saddle" and rng.randf() < 0.7:
			_item = Animals.def_of(animal).food
	if not _item.is_empty() and not _hold(state, player, _item, input):
		return
	if _touch(state, player, animal, input) and _wait == 0:
		var action: StringName = Animals.action_for(state, player, animal)
		if action.is_empty() or action == Animals.ACTION_RIDE:
			_target = 0
			_wait = PATIENCE
			return
		_ask(AnimalCommand.new(animal.id, action))
		if action != Animals.ACTION_FEED:
			_target = 0


## Gets on a horse, rides around, hits things on the way, often gets off.
func _plan_ride(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	if player.mount != 0:
		_wander(input)
		if _tick % 25 == 0:
			input.attack_down = true
			input.attack_pressed = true
		if _tick % 60 == 0:
			_give(SelectHotbarCommand.new(rng.randi_range(0, 7)))
		if _ticks_left < 100 and rng.randf() < 0.03:
			_ask(DismountCommand.new())
			_over()
		return
	var horse: EntityState = _entity_near(Animals.all(state), 40.0, func(a: EntityState) -> bool:
		return Animals.owner_of(a) == player_id and Animals.def_of(a).rideable and not Animals.is_baby(a) and Animals.rider_of(a) == 0)
	if horse == null:
		_over()
	elif not Animals.is_saddled(horse):
		if _hold(state, player, Animals.SADDLE_ITEM, input) and _touch(state, player, horse, input) and _wait == 0:
			_ask(AnimalCommand.new(horse.id, Animals.ACTION_SADDLE))
	elif _touch(state, player, horse, input) and _wait == 0:
		_ask(AnimalCommand.new(horse.id, Animals.ACTION_RIDE), 20)


func _plan_fish(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	if player.fishing:
		if player.fishing_bite_ticks > 0:
			_pull_in = _pull_in - 1 if _pull_in > 0 else rng.randi_range(1, 6)
			if _pull_in == 1:
				_ask(FishCommand.new(player.fishing_tile))
				_pull_in = 0
		elif rng.randf() < 0.001:
			_give(FishCommand.new(player.fishing_tile))
		return
	if _spot.x < 0:
		_over()
		return
	if not _hold(state, player, &"fishing_rod", input):
		return
	if Fishing.tile_check(state, player, _spot).is_empty():
		if _wait == 0:
			_ask(FishCommand.new(_spot), 24)
	else:
		_go(state, WorldMap.tile_to_world(_spot), 10.0, input)


func _plan_treasure(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	if _spot.x < 0 or not Treasure.marks(player).has(_spot):
		_over()
		return
	if _hold(state, player, &"hoe", input) and _go_to_tile(state, _spot, input) and _wait == 0:
		_ask(DigCommand.new(_spot))


func _plan_stump(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	if _spot.x < 0 or not Stumps.can_dig_out(state.world, _spot):
		_over()
		return
	if _hold(state, player, &"iron_axe", input) and _go_to_tile(state, _spot, input) and _wait == 0:
		_ask(GatherCommand.new(_spot), 10)


func _plan_gather(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	if _spot.x < 0 or state.world.live_node_at(_spot).is_empty():
		_over()
		return
	var tool: StringName = &"iron_axe" if ContentDB.node(state.world.node_id_at(_spot)).tool_kind == &"axe" else \
			[&"star_pickaxe", &"iron_pickaxe"][player_id % 2]
	if _hold(state, player, tool, input) and _go_to_tile(state, _spot, input) and _wait == 0:
		_ask(GatherCommand.new(_spot), 9)


func _plan_sapling(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	if not _hold(state, player, &"sapling", input):
		return
	if _wait > 0:
		return
	if _spot.x >= 0 and Stumps.plant_check(state, player_id, _spot).is_empty():
		_ask(PlantSaplingCommand.new(_spot))
		_spot = Vector2i(-1, -1)
		if rng.randf() < 0.5:
			_over()
		return
	_spot = WorldMap.world_to_tile(at) + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
	if _tick % 40 < 25:
		_wander(input)


## Several pieces of one kind, as in build mode.
func _plan_build(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	if _ticks_left < 60:
		_over()
	var def: StructureDef = ContentDB.structure(_item)
	if player.inventory.count_of(def.item_id) == 0:
		if _wait == 0:
			_fetch(state, player, def.item_id, input)
		return
	if _tick % 60 < 25:
		_wander(input)
	if _wait > 0:
		return
	for i: int in 6:
		var tile: Vector2i = WorldMap.world_to_tile(at) + Vector2i(rng.randi_range(-3, 3), rng.randi_range(-3, 3))
		if Building.build_check(state, player_id, _item, tile).is_empty():
			_give(BuildCommand.new(_item, tile))
			if rng.randf() < 0.3:
				_give(BuildCommand.new(_item, tile + Vector2i.RIGHT))
			_wait = 14
			return


## Repairs what is damaged, takes away some of the rest.
func _plan_hammer(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	if not _hold(state, player, &"hammer", input):
		return
	if _spot.x < 0 or not state.world.has_anything_built(_spot):
		_spot = _near_tile(state, 9, func(tile: Vector2i) -> bool: return Structures.is_damaged(state.world, tile))
		if _spot.x < 0:
			_spot = _near_tile(state, 9, func(tile: Vector2i) -> bool: return state.world.has_anything_built(tile) \
					and state.world.container_at(tile) == null and state.world.structure_id_at(tile) != &"bed" and rng.randf() < 0.3)
	if _spot.x < 0:
		_over()
		return
	if _go_to_tile(state, _spot, input) and _wait == 0:
		if Structures.is_damaged(state.world, _spot):
			_ask(RepairStructureCommand.new(_spot), 10)
		elif state.world.structure_id_at(_spot) == &"teleporter":
			_ask(InteractCommand.new(_spot), 10)
			_spot = Vector2i(-1, -1)
		else:
			_ask(RemoveStructureCommand.new(_spot))
			_spot = Vector2i(-1, -1)


## Doors, teleporters, hives, wells, fires.
func _plan_use(state: GameState, _player: PlayerState, input: PlayerController.TickInput) -> void:
	if _spot.x < 0 or not state.world.structures.has(_spot):
		_over()
		return
	if _go_to_tile(state, _spot, input) and _wait == 0:
		_ask(InteractCommand.new(_spot), 20)
		if rng.randf() < 0.4:
			_over()


## Moves things between the bag and a container (chests, turrets, troughs).
func _plan_stock(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	var box: Inventory = state.world.container_at(_spot) if _spot.x >= 0 else null
	if box == null:
		_over()
		return
	if not Building.container_in_range(at, _spot):
		_go(state, WorldMap.tile_to_world(_spot), 12.0, input)
		return
	if _tick % 5 != 0:
		return
	var def: StructureDef = state.world.structure_def_at(_spot)
	var from: int = rng.randi_range(0, box.slot_count() - 1)
	var own: int = rng.randi_range(0, Inventory.SIZE - 1)
	var count: int = [-1, 1, 5][rng.randi_range(0, 2)]
	if not def.container_accepts.is_empty() and rng.randf() < 0.7:
		var item: StringName = def.container_accepts[rng.randi_range(0, def.container_accepts.size() - 1)]
		for slot: int in Inventory.SIZE:
			if player.inventory.get_slot(slot) != null and player.inventory.get_slot(slot).item_id == item:
				_give(ContainerMoveCommand.new(ContainerMoveCommand.PLAYER, slot, _spot, from, count))
				return
	if rng.randf() < 0.5:
		_give(ContainerMoveCommand.new(_spot, from, ContainerMoveCommand.PLAYER, own, count))
	else:
		_give(ContainerMoveCommand.new(ContainerMoveCommand.PLAYER, own, _spot, from, count))


func _enemy(state: GameState) -> EntityState:
	return _entity_near(Enemies.living(state), 30.0, func(_e: EntityState) -> bool: return true)


func _plan_fight(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	var enemy: EntityState = _enemy(state)
	if enemy == null:
		if _ticks_left > 60:
			_ticks_left = 60
		_wander(input)
		return
	_attack(state, player, enemy, input)
	input.skill_pressed[0] = _tick % 50 == 0
	input.skill_pressed[1] = _tick % 70 == 0
	input.block_down = _tick % 90 > 70
	if _tick % 45 == 0:
		_tap = 2
	if _tap > 0:
		_tap -= 1
		input.shift_down = _tap == 1


## Bombs, also into trees, rocks, buildings and friends.
func _plan_bomb(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	_wander(input)
	if _hold(state, player, &"bomb", input) and _wait == 0:
		_ask(AttackCommand.new(Vector2.from_angle(rng.randf() * TAU), rng.randi_range(0, 120)), 30)


func _plan_hook(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	if not _hold(state, player, &"grapple_hook", input):
		return
	var goal: Vector2 = WorldMap.tile_to_world(_spot) if _spot.x >= 0 else at + Vector2(60, 0)
	var enemy: EntityState = _enemy(state)
	if enemy != null and enemy.position.distance_to(at) < 100.0:
		goal = Enemies.body_center(enemy)
	input.has_aim = true
	input.aim_point = goal
	if _go(state, goal, 90.0, input) and _tick % 20 == 0:
		input.attack_down = true
		input.attack_pressed = true
		if rng.randf() < 0.3:
			_spot = _near_tile(state, 12, func(tile: Vector2i) -> bool: return not state.world.live_node_at(tile).is_empty() and rng.randf() < 0.1)


func _plan_potion(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	if _hold(state, player, _item, input) and _wait == 0:
		_ask(UseItemCommand.new(player.hotbar_index))
		_over()


func _plan_skill(state: GameState, _player: PlayerState, input: PlayerController.TickInput) -> void:
	var enemy: EntityState = _enemy(state)
	if enemy != null:
		input.has_aim = true
		input.aim_point = Enemies.body_center(enemy)
		_go(state, enemy.position, 40.0, input)
	else:
		_wander(input)
	input.skill_pressed[_tick / 20 % 2] = _tick % 20 == 0


func _plan_talk(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	var npc: EntityState = _entity_near(Npcs.all(state), 40.0, func(_e: EntityState) -> bool: return true)
	if npc == null or rng.randf() < 0.0005:
		# At night they sleep: knock.
		for id: StringName in ContentDB.npc_ids():
			var home: StringName = ContentDB.npc(id).home_dwelling
			if not state.world.map.dwellings.has(home):
				continue
			var door: Vector2i = NpcLife.door_of(state.world.map.dwellings[home])
			if WorldMap.tile_to_world(door).distance_to(at) < 30.0 * _TILE and NpcLife.inside_at(state, door) == id:
				if _go_to_tile(state, door, input) and _wait == 0:
					_ask(KnockCommand.new(door), 30)
				return
		_over()
		return
	if player.dialogue_npc == 0 and player.trading_npc == 0:
		if Npcs.in_talk_reach(player, npc):
			if _wait == 0:
				_ask(TalkCommand.new(npc.id))
		else:
			_go(state, npc.position, 12.0, input)
		return
	if _tick % 6 != 0:
		return
	var with: int = maxi(player.dialogue_npc, player.trading_npc)
	var roll: float = rng.randf()
	if player.trading_npc != 0:
		if roll < 0.7:
			_give(TradeCommand.new(with, rng.randi_range(0, 6), rng.randi_range(1, 3), rng.randf() < 0.6))
		elif roll < 0.8:
			_give(CloseShopCommand.new())
	if player.dialogue_npc == 0:
		return
	if roll < 0.25:
		_give(GiveGiftCommand.new(with, rng.randi_range(0, Inventory.SIZE - 1)))
	elif roll < 0.9:
		var choices: Array = SerialUtil.to_array(Dialogue.current(state, player_id).get("choices"))
		if not choices.is_empty():
			# Mostly not the last one, which says goodbye.
			var pick: Dictionary = choices[rng.randi_range(0, maxi(choices.size() - 1 - int(rng.randf() < 0.8), 0))]
			_give(DialogueChoiceCommand.new(with, player.dialogue_node, int(pick["index"])))
	else:
		_give(CloseDialogueCommand.new())
	if roll > 0.98 and not player.bonds.is_empty():
		_give(DropJobCommand.new(player.bonds.keys()[rng.randi_range(0, player.bonds.size() - 1)]))


## Whatever a field near by needs next.
func _plan_farm(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	var world: WorldState = state.world
	if _spot.x < 0:
		var wanted: int = rng.randi_range(0, 3)
		_spot = _near_tile(state, 18, func(tile: Vector2i) -> bool:
			if world.structures.has(tile):
				return false
			if Farming.is_mature(state, tile):
				return true
			if world.crops.has(tile):
				return wanted == 1 and not bool(world.crops[tile]["watered"])
			if Terrain.is_tilled(world.terrain_at(tile)):
				return wanted == 0 or wanted == 2
			return wanted == 3 and Farming.is_tillable_terrain(world.terrain_at(tile)) and NpcPaths.is_free(state, tile) and rng.randf() < 0.2)
		if _spot.x < 0:
			_wander(input)
			return
	if not _go_to_tile(state, _spot, input) or player.action_cooldown_ticks > 0 or _wait > 0:
		return
	if Farming.is_mature(state, _spot):
		_ask(HarvestCommand.new(_spot))
	elif world.crops.has(_spot):
		if Farming.is_can(Farming.held_stack(player)) and Farming.can_uses(Farming.held_stack(player)) > 0:
			_ask(WaterCommand.new(_spot))
		elif not _hold(state, player, &"watering_can_full", input):
			return
	elif Terrain.is_tilled(world.terrain_at(_spot)):
		if not _hold(state, player, &"wheat_seeds" if (_spot.x + _spot.y) % 2 == 0 else &"pumpkin_seeds", input):
			return
		_ask(PlantCommand.new(_spot))
	else:
		if not _hold(state, player, &"hoe", input):
			return
		_ask(TillCommand.new(_spot))
	if rng.randf() < 0.5:
		_spot = Vector2i(-1, -1)


## What there is seldom to do: a fire to light, honey to take, a dry plant to water, an animal to look at.
func _plan_chores(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	var world: WorldState = state.world
	if _spot.x < 0:
		_spot = _near_tile(state, 24, func(tile: Vector2i) -> bool:
			var def: StructureDef = world.structure_def_at(tile)
			if def != null:
				return Campfires.is_out(world, tile) or world.structure_int(tile, WorldState.KEY_STOCK) > 0
			return world.crops.has(tile) and not bool(world.crops[tile]["watered"]) and not Farming.is_mature(state, tile))
		var animal: EntityState = _entity_near(state.entities.values(), 4.0, func(e: EntityState) -> bool: return e.kind == EntityState.KIND_ANIMAL)
		if animal != null:
			_ask(AnimalCommand.new(animal.id, Animals.ACTION_LOOK))
		if _spot.x < 0:
			_wander(input)
			return
	if not _go_to_tile(state, _spot, input) or player.action_cooldown_ticks > 0 or _wait > 0:
		return
	if not world.crops.has(_spot):
		_ask(InteractCommand.new(_spot))
	elif _hold(state, player, &"watering_can_full", input):
		_ask(WaterCommand.new(_spot))
	else:
		return
	_spot = Vector2i(-1, -1)


func _plan_craft(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	if _spot.x < 0:
		var station: StringName = CoopLand.TOOL_SPOTS[rng.randi_range(0, 3)]
		_spot = _near_tile(state, 20, func(tile: Vector2i) -> bool: return state.world.structure_id_at(tile) == station)
		if _spot.x < 0:
			_over()
			return
	if _go(state, WorldMap.tile_to_world(_spot), 30.0, input) and _tick % 10 == 0:
		var ids: Array[StringName] = ContentDB.recipe_ids()
		var id: StringName = ids[rng.randi_range(0, ids.size() - 1)]
		_give(CraftCommand.new(id, 1))
		if rng.randf() < 0.3 and player.inventory.first_empty_slot() < 0:
			_give(DropItemCommand.new(rng.randi_range(8, 21), 99))


## An egg by a fire.
func _plan_egg(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	if state.world.eggs.size() >= 3 or player.inventory.count_of(&"dragon_egg") == 0:
		_over()
		return
	var fire: Vector2i = _near_tile(state, 16, func(tile: Vector2i) -> bool: return state.world.structure_id_at(tile) == &"campfire")
	if fire.x >= 0 and _go(state, WorldMap.tile_to_world(fire), 24.0, input) and _wait == 0:
		_ask(BuildCommand.new(&"dragon_egg", WorldMap.world_to_tile(at) + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))))


func _plan_sleep(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	var phase: StringName = state.clock.phase()
	if phase != ClockState.PHASE_DUSK and phase != ClockState.PHASE_NIGHT:
		_over()
		return
	if player.sleeping:
		return
	if _spot.x < 0 or state.world.structure_id_at(_spot) != &"bed":
		_spot = _near_tile(state, 40, func(tile: Vector2i) -> bool: return state.world.structure_id_at(tile) == &"bed" \
				and not state.players.values().any(func(p: PlayerState) -> bool: return p.sleeping and p.bed_tile == tile))
		if _spot.x < 0:
			_over()
			return
	if _go_to_tile(state, _spot, input) and _wait == 0:
		_ask(InteractCommand.new(_spot), 30)
		if rng.randf() < 0.1:
			_spot = Vector2i(-1, -1)


## The dragon, when its nest is not far.
static func _dragon(state: GameState) -> EntityState:
	var nest: Vector2 = LairBoss.home_center(state, WorldGen.LAIR_DRAGON_NEST)
	for player: PlayerState in state.players.values():
		if player.position.distance_to(nest) < 60.0 * _TILE:
			return LairBoss.living_boss(state, &"dragon")
	return null


func _plan_dragon(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	var boss: EntityState = LairBoss.living_boss(state, &"dragon")
	if boss != null and not DragonSystem.is_airborne(boss) and boss.position.distance_to(at) < 24.0 * _TILE:
		_plan_fight(state, player, input)
	else:
		_go(state, LairBoss.home_center(state, WorldGen.LAIR_DRAGON_NEST), 30.0, input)


## A command as a panel or a key could send it, often one that is refused; every kind.
func _plan_monkey(state: GameState, player: PlayerState, input: PlayerController.TickInput) -> void:
	_wander(input)
	if _tick % 4 == 0:
		_give(CoopMonkey.command(state, player, at, rng))

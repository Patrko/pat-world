class_name CoopBot
extends PlayerController
## Plays a co-op world without a screen, for the co-op tests (task 27a): the real
## PlayerController with made-up input instead of the keyboard, plus the commands the
## panels would send. Every few seconds it does something else: walks, takes from and puts
## into a chest, gathers, builds, fights, farms, talks and trades, or presses random
## buttons (`monkey`); in the evening it goes to bed. It only knows the state of its own
## computer, like a player.

const ACTIVITIES: Array[StringName] = [&"chest", &"walk", &"gather", &"build", &"fight", &"trade", &"monkey", &"farm"]
const ACTIVITY_TICKS: int = 140

## Only walks (to measure the prediction).
var only_walk: bool = false
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Activity -> times started.
var done: Dictionary[StringName, int] = {}
## Microseconds spent in the bot itself.
var spent_usec: int = 0

var _activity: StringName = &""
var _ticks_left: int = 0
var _dir: Vector2i = Vector2i.ZERO
var _dir_left: int = 0
var _sprint: bool = false
var _tap: int = 0
var _stuck: int = 0
var _last_at: Vector2 = Vector2.ZERO
var _goal: Vector2 = Vector2.INF
var _step: int = 0


func _read_input() -> TickInput:
	var started: int = Time.get_ticks_usec()
	var input: TickInput = TickInput.new()
	var state: GameState = GameServer.state
	var player: PlayerState = state.players[player_id]
	_step += 1
	_ticks_left -= 1
	var evening: bool = state.clock.phase() == ClockState.PHASE_DUSK or state.clock.phase() == ClockState.PHASE_NIGHT
	if evening and not only_walk and _activity != &"sleep" and _ticks_left < ACTIVITY_TICKS / 2:
		_begin(&"sleep")
	elif _ticks_left <= 0:
		_begin(&"walk" if only_walk else ACTIVITIES[rng.randi_range(0, ACTIVITIES.size() - 1)])
	if player.fainted:
		return input
	match _activity:
		&"walk":
			_walk(input)
		&"chest":
			_chest(state, player, input)
		&"gather":
			_gather(state, player, input)
		&"build":
			_build(player, input)
		&"fight":
			_fight(state, player, input)
		&"trade":
			_trade(state, player, input)
		&"farm":
			_farm(player, input)
		&"monkey":
			_walk(input)
			if _step % 4 == 0:
				_send(_random_command(state, player))
		&"sleep":
			_sleep(state, player, input)
	_stuck = _stuck + 1 if input.move_dir != Vector2i.ZERO and predicted.distance_to(_last_at) < 0.5 else 0
	_last_at = predicted
	spent_usec += Time.get_ticks_usec() - started
	return input


func _begin(activity: StringName) -> void:
	_activity = activity
	_ticks_left = ACTIVITY_TICKS * (2 if activity == &"trade" else 1)
	_goal = Vector2.INF
	done[activity] = done.get(activity, 0) + 1


func _send(cmd: Command) -> void:
	if cmd != null:
		cmd.player_id = player_id
		GameServer.submit(cmd)


func _walk(input: TickInput) -> void:
	_dir_left -= 1
	if _dir_left <= 0:
		_dir_left = rng.randi_range(4, 40)
		_dir = Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
		_sprint = rng.randf() < 0.35
		if not only_walk and rng.randf() < 0.2:
			_tap = 2
	input.move_dir = _dir
	input.shift_down = _sprint
	if _tap > 0:
		_tap -= 1
		input.shift_down = _tap == 1


## Walks towards `goal`; true when within `reach` pixels.
func _go(goal: Vector2, reach: float, input: TickInput) -> bool:
	var to: Vector2 = goal - predicted
	if to.length() <= reach:
		return true
	if _stuck > 6 or _dir_left > 0:
		if _dir_left <= 0:
			_dir_left = 12
			_dir = Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
		_dir_left -= 1
		input.move_dir = _dir
		return false
	input.move_dir = Vector2i(int(signf(to.x)) if absf(to.x) > 3.0 else 0, int(signf(to.y)) if absf(to.y) > 3.0 else 0)
	return false


func _nearest_structure(state: GameState, id: StringName) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_distance: float = 40.0 * 16.0
	for tile: Vector2i in state.world.structures:
		if state.world.structure_id_at(tile) == id:
			var distance: float = WorldMap.tile_to_world(tile).distance_to(predicted)
			if distance < best_distance:
				best_distance = distance
				best = tile
	return best


func _chest(state: GameState, player: PlayerState, input: TickInput) -> void:
	# Everybody goes for the same chest.
	var tile: Vector2i = state.world.map.spawn_tile + Vector2i(-2, -3)
	var chest: Inventory = state.world.container_at(tile)
	if chest == null or not _go(WorldMap.tile_to_world(tile + Vector2i(0, 1)), 14.0, input):
		return
	if _step % 20 == 0:
		_send(InteractCommand.new(tile))
	if _step % 3 != 0:
		return
	var take: bool = player.inventory.count_of(&"wall") < 30 or rng.randf() < 0.5
	var from: int = rng.randi_range(0, (chest if take else player.inventory).slot_count() - 1)
	var to: int = rng.randi_range(0, (player.inventory if take else chest).slot_count() - 1)
	if (chest if take else player.inventory).get_slot(from) == null:
		return
	if take:
		_send(ContainerMoveCommand.new(tile, from, ContainerMoveCommand.PLAYER, to, [-1, 1, 5][rng.randi_range(0, 2)]))
	else:
		_send(ContainerMoveCommand.new(ContainerMoveCommand.PLAYER, from, tile, to, [-1, 1, 5][rng.randi_range(0, 2)]))


func _hold(player: PlayerState, ids: Array[StringName]) -> bool:
	for id: StringName in ids:
		for slot: int in Inventory.HOTBAR_SIZE:
			var stack: ItemStack = player.inventory.get_slot(slot)
			if stack != null and stack.item_id == id:
				if hotbar_index() != slot:
					_select_hotbar(slot)
				return true
		for slot: int in range(Inventory.HOTBAR_SIZE, Inventory.SIZE):
			var stack: ItemStack = player.inventory.get_slot(slot)
			if stack != null and stack.item_id == id and _step % 10 == 0:
				_send(MoveItemCommand.new(slot, rng.randi_range(0, Inventory.HOTBAR_SIZE - 1)))
				return false
	return false


func _gather(state: GameState, player: PlayerState, input: TickInput) -> void:
	_hold(player, [&"stone_axe", &"stone_pickaxe"])
	if _goal == Vector2.INF:
		var best: float = 30.0 * 16.0
		for tile: Vector2i in state.world.map.nodes:
			var at: Vector2 = WorldMap.tile_to_world(tile)
			var distance: float = at.distance_to(predicted)
			if distance < best and not state.world.live_node_at(tile).is_empty() and rng.randf() < 0.7:
				best = distance
				_goal = at
	if _goal == Vector2.INF:
		_walk(input)
		return
	input.has_aim = true
	input.aim_point = _goal
	if _go(_goal, 22.0, input):
		var to: Vector2 = _goal - predicted
		input.move_dir = Vector2i(int(signf(to.x)), 0) if absf(to.x) > absf(to.y) else Vector2i(0, int(signf(to.y)))
		input.attack_down = true
		input.attack_pressed = _step % 30 == 0


func _build(player: PlayerState, input: TickInput) -> void:
	_walk(input)
	if _step % 60 < 40:
		_hold(player, [&"wall", &"fence", &"torch", &"floor"])
	else:
		_hold(player, [&"hammer", &"floor", &"torch"])
	input.attack_pressed = _step % 12 == 0
	input.attack_down = input.attack_pressed


func _fight(state: GameState, player: PlayerState, input: TickInput) -> void:
	_hold(player, [&"iron_sword", &"stone_sword", &"bow"])
	var best: EntityState = null
	for enemy: EntityState in Enemies.living(state):
		if best == null or enemy.position.distance_to(predicted) < best.position.distance_to(predicted):
			best = enemy
	if best == null or best.position.distance_to(predicted) > 30.0 * 16.0:
		_walk(input)
		return
	input.has_aim = true
	input.aim_point = Enemies.body_center(best)
	_go(best.position, 14.0, input)
	input.attack_down = best.position.distance_to(predicted) < 40.0
	input.attack_pressed = input.attack_down and _step % 25 == 0
	input.block_down = _step % 80 > 65
	input.skill_pressed[0] = _step % 50 == 0
	input.skill_pressed[1] = _step % 70 == 0
	if _step % 60 == 0:
		_tap = 2
	if _tap > 0:
		_tap -= 1
		input.shift_down = _tap == 1
	if player.hp < player.max_hp / 2 and _step % 20 == 0:
		_eat(player)


func _eat(player: PlayerState) -> void:
	for slot: int in Inventory.SIZE:
		var stack: ItemStack = player.inventory.get_slot(slot)
		if stack != null and (stack.item_id == &"bandage" or stack.item_id == &"bread"):
			_send(UseItemCommand.new(slot))
			return


func _trade(state: GameState, player: PlayerState, input: TickInput) -> void:
	# First some money (CoopCamp).
	if player.dialogue_npc == 0 and player.inventory.count_of(&"coin") < 10 and _ticks_left > ACTIVITY_TICKS / 2:
		_go(WorldMap.tile_to_world(state.world.map.spawn_tile + Vector2i(2 + _step / 12 % 6, 3)), 4.0, input)
		return
	var npc: EntityState = null
	for entity: EntityState in Npcs.all(state):
		if npc == null or entity.position.distance_to(predicted) < npc.position.distance_to(predicted):
			npc = entity
	if npc == null or not _go(npc.position, 20.0, input) or _step % 5 != 0:
		return
	if player.dialogue_npc == 0:
		_send(TalkCommand.new(npc.id))
		return
	var shown: Dictionary = Dialogue.current(state, player_id)
	var choices: Array = SerialUtil.to_array(shown.get("choices"))
	var shop: ShopDef = Trading.shop_of(state, npc.id)
	if shop != null and rng.randf() < 0.6:
		_send(TradeCommand.new(npc.id, rng.randi_range(0, 5), rng.randi_range(1, 3), rng.randf() < 0.6))
	elif not choices.is_empty() and rng.randf() < 0.8:
		_send(DialogueChoiceCommand.new(npc.id, player.dialogue_node, rng.randi_range(0, choices.size() - 1)))
	else:
		_send(CloseDialogueCommand.new())


func _farm(player: PlayerState, input: TickInput) -> void:
	_walk(input)
	if _step % 60 < 30:
		_hold(player, [&"hoe"])
	else:
		_hold(player, [&"wheat_seeds"])
	input.attack_pressed = _step % 9 == 0
	input.interact_pressed = _step % 9 == 4


func _sleep(state: GameState, player: PlayerState, input: TickInput) -> void:
	if player.sleeping:
		_ticks_left = 40
		return
	var bed: Vector2i = state.world.map.spawn_tile + Vector2i(-6 + (player_id - 1) % 4 * 4, 5)
	if _go(WorldMap.tile_to_world(bed + Vector2i(0, -1)), 14.0, input) and _step % 10 == 0:
		_send(InteractCommand.new(bed))


## A command as a panel or a key could send it, often one that is refused.
func _random_command(state: GameState, player: PlayerState) -> Command:
	var slot: int = rng.randi_range(0, Inventory.SIZE - 1)
	var other: int = rng.randi_range(0, Inventory.SIZE - 1)
	var tile: Vector2i = WorldMap.world_to_tile(predicted) + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))
	match rng.randi_range(0, 23):
		0:
			return MoveItemCommand.new(slot, other)
		1:
			return SplitStackCommand.new(slot, rng.randi_range(1, 5))
		2:
			return DropItemCommand.new(slot, rng.randi_range(1, 3))
		3, 4:
			var ids: Array = ContentDB.get_default().recipes.keys()
			return CraftCommand.new(ids[rng.randi_range(0, ids.size() - 1)], rng.randi_range(1, 2))
		5:
			return UseItemCommand.new(slot)
		6:
			return EquipCommand.new(slot)
		7:
			return UnequipCommand.new([&"weapon", &"shield", &"armor"][rng.randi_range(0, 2)])
		8:
			return SpendStatPointCommand.new([&"str", &"def", &"vit", &"agi"][rng.randi_range(0, 3)])
		9:
			var skills: Array = ContentDB.get_default().skills.keys()
			return AssignSkillCommand.new(rng.randi_range(0, 1), skills[rng.randi_range(0, skills.size() - 1)])
		10:
			var quests: Array = ContentDB.get_default().quests.keys()
			return TrackQuestCommand.new(quests[rng.randi_range(0, quests.size() - 1)])
		11:
			return TillCommand.new(tile)
		12:
			return PlantCommand.new(tile)
		13:
			return WaterCommand.new(tile)
		14:
			return HarvestCommand.new(tile)
		15:
			return PlaceStructureCommand.new(tile)
		16:
			return RemoveStructureCommand.new(tile)
		17:
			return InteractCommand.new(tile)
		18:
			return GatherCommand.new(tile)
		19:
			return AttackCommand.new(Vector2.from_angle(rng.randf() * TAU))
		20:
			return UseSkillCommand.new(rng.randi_range(0, 1), Vector2.from_angle(rng.randf() * TAU))
		21:
			return SetBlockCommand.new(rng.randf() < 0.5)
		22:
			return SelectHotbarCommand.new(rng.randi_range(0, 7))
	return DodgeCommand.new(Vector2.from_angle(rng.randf() * TAU))

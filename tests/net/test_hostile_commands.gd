extends TestCase
## What a friend with a changed game can send (SPEC 10.3): every command a client may send, with
## numbers, tiles and ids at the edges and beyond, in every situation a player can be in, on
## the same way as over the network. Nothing may break, and nobody gets anything for free.

const ROUNDS: int = 1500
const INTS: Array[int] = [0, 1, 2, 3, 5, 9, 23, 24, 99, 100, 1000, -1, -2, -99, 65535, 65536, 2147483647, -2147483647, -2147483648]
const FLOATS: Array[float] = [0.0, -0.0, 1.0, -1.0, 0.0001, 1e-30, 999999.0, -999999.0, 1000000.0, 2024.5]
const NUMBERS_THAT_ARE_NONE: Array[float] = [NAN, INF, -INF, 1e30]

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _state: GameState
var _camp: Vector2i


func before_each() -> void:
	_rng.seed = 40
	_state = Simulation.new_game(7).state
	_camp = CoopLand.prepare(_state, &"village")
	for player_id: int in [2, 3, 4]:
		Presence.enter(_state, player_id, "Friend %d" % player_id)
	# Bait for everybody who cheats.
	_state.players[1].inventory.set_slot(5, ItemStack.new(&"coin", 50))


## One value of a field, from what the byte format can carry.
func _value(kind: CommandCodec.Kind, player: PlayerState) -> Variant:
	var db: ContentDB = ContentDB.get_default()
	var near: Vector2i = WorldMap.world_to_tile(player.position) + Vector2i(_rng.randi_range(-3, 3), _rng.randi_range(-3, 3))
	match kind:
		CommandCodec.Kind.INT:
			var ids: Array = _state.entities.keys()
			if _rng.randf() < 0.25 and not ids.is_empty():
				return ids[_rng.randi_range(0, ids.size() - 1)]
			return INTS[_rng.randi_range(0, INTS.size() - 1)] if _rng.randf() < 0.6 else _rng.randi_range(0, 23)
		CommandCodec.Kind.BOOL:
			return _rng.randf() < 0.5
		CommandCodec.Kind.VEC2:
			return [FLOATS[_rng.randi_range(0, FLOATS.size() - 1)], FLOATS[_rng.randi_range(0, FLOATS.size() - 1)]]
		CommandCodec.Kind.TILE, CommandCodec.Kind.CONTAINER:
			var tile: Vector2i = near
			var structures: Array = _state.world.structures.keys()
			if _rng.randf() < 0.3:
				tile = structures[_rng.randi_range(0, structures.size() - 1)]
			elif _rng.randf() < 0.2:
				tile = Vector2i([-32768, -1, 0, 255, 256, 32767][_rng.randi_range(0, 5)], [-32768, -1, 0, 255, 256, 32767][_rng.randi_range(0, 5)])
			if kind == CommandCodec.Kind.CONTAINER:
				return "player" if _rng.randf() < 0.5 else SerialUtil.vec2i_key(tile)
			return SerialUtil.vec2i_to(tile)
		CommandCodec.Kind.ID:
			var pools: Array[Array] = [db.items.keys(), db.recipes.keys(), db.structures.keys(), db.skills.keys(),
					Animals.ACTIONS, PlayerState.STAT_KEYS, ContentDB.npc_ids(), Difficulty.IDS,
					[&"", &"start", &"weapon", &"shield", &"armor", &"no_such_thing"]]
			var pool: Array = pools[_rng.randi_range(0, pools.size() - 1)]
			return String(pool[_rng.randi_range(0, pool.size() - 1)])
	return null


func _command(type: StringName, player: PlayerState) -> Command:
	var args: Dictionary = {}
	for field: Array in CommandCodec.SCHEMAS[type]:
		var kind: CommandCodec.Kind = field[1]
		args[field[0]] = _value(kind, player)
	return CommandRegistry.from_dict({"type": type, "player_id": 1, "args": args})


## Puts `player` into one of the situations a command can find it in.
func _situation(player: PlayerState) -> void:
	if player.fainted or player.mount != 0 or player.fishing or player.dialogue_npc != 0:
		return
	match _rng.randi_range(0, 9):
		0:
			for animal: EntityState in Animals.all(_state):
				if Animals.owner_of(animal) == player.id and Animals.is_saddled(animal):
					animal.position = player.position + Vector2(10, 0)
					if Riding.check(_state, player, animal).is_empty():
						Riding.mount(_state, player, animal)
						return
		1:
			player.fishing = true
			player.fishing_tile = WorldMap.world_to_tile(player.position) + Vector2i(1, 0)
			player.fishing_wait_ticks = 30
		2:
			player.hp = 0
		3:
			player.sleeping = true
		4:
			Motion.start(player, Vector2(6, 2), 5)
		5:
			for npc: EntityState in _state.entities.values():
				if npc.kind == EntityState.KIND_NPC:
					npc.position = player.position + Vector2(14, 0)
					player.dialogue_npc = npc.id
					player.dialogue_node = &"start"
					return
		6:
			player.trading_npc = [0, 999999999][_rng.randi_range(0, 1)]
		7:
			player.stamina = 0.0
		8:
			for i: int in player.inventory.slot_count():
				if player.inventory.get_slot(i) == null:
					player.inventory.set_slot(i, ItemStack.new(&"stone", 99))
		9:
			player.inventory = Inventory.from_dict(Inventory.new().to_dict())


func test_nonsense_in_every_situation_breaks_nothing() -> void:
	var sim: Simulation = Simulation.new(_state)
	var difficulty: StringName = _state.world.events.difficulty
	var inputs: Dictionary[int, PeerInput] = {}
	for player_id: int in [2, 3, 4]:
		inputs[player_id] = PeerInput.new(player_id)
	var seq: int = 0
	var sent: Dictionary[StringName, int] = {}
	var done: Dictionary[StringName, int] = {}
	for round_number: int in ROUNDS:
		var frame: NetProtocol.Frame = NetProtocol.Frame.new()
		frame.tick = _state.tick
		for player_id: int in inputs:
			var player: PlayerState = _state.players[player_id]
			if round_number % 40 == player_id:
				player.hp = maxi(player.hp, 1)
				player.stamina = player.max_stamina
				_situation(player)
			for i: int in 5:
				seq += 1
				var type: StringName = CommandCodec.CLIENT_TYPES[_rng.randi_range(0, CommandCodec.CLIENT_TYPES.size() - 1)]
				var bytes: PackedByteArray = NetProtocol.command(seq, _command(type, player))
				if bytes.is_empty():
					continue
				var arrived: NetProtocol.SeqCommand = NetProtocol.parse_command(bytes, player_id)
				if arrived != null:
					sent[type] = sent.get(type, 0) + 1
					inputs[player_id].add_command(arrived.seq, arrived.command)
			frame.commands.append_array(inputs[player_id].take(_state))
		var back: NetProtocol.Frame = NetProtocol.parse_frame(NetProtocol.frame(frame))
		if back == null or back.commands.size() != frame.commands.size():
			fail("the host's own frame cannot be read in round %d" % round_number)
			return
		for cmd: Command in back.commands:
			if cmd.validate(_state).is_empty():
				done[cmd.type_name()] = done.get(cmd.type_name(), 0) + 1
			sim.submit(cmd)
		sim.step()
		if round_number % 25 == 0:
			for problem: String in CoopRules.broken(_state):
				fail("round %d: %s" % [round_number, problem])
				return
	assert_eq(_state.world.events.difficulty, difficulty, "only the owner of the world changes it")
	assert_eq(sent.size(), CommandCodec.CLIENT_TYPES.size(), "every kind of command was sent")
	assert_true(done.size() > CommandCodec.CLIENT_TYPES.size() / 2, "many of them did something: %s" % done)


## Moving, splitting, throwing away and putting on never makes more of anything.
func test_no_count_makes_items() -> void:
	var player: PlayerState = _state.players[2]
	var chests: Array[Vector2i] = []
	for tile: Vector2i in _state.world.structures:
		if _state.world.container_at(tile) != null:
			chests.append(tile)
	var kinds: Array[StringName] = [&"move_item", &"split_stack", &"drop_item", &"container_move", &"equip", &"unequip"]
	var before: Dictionary[StringName, int] = _everything()
	var worked: int = 0
	for i: int in 6000:
		if i % 60 == 0:
			player.position = WorldMap.tile_to_world(chests[_rng.randi_range(0, chests.size() - 1)]) + Vector2(0, 14)
		var cmd: Command = _command(kinds[_rng.randi_range(0, kinds.size() - 1)], player)
		cmd.player_id = 2
		if cmd.validate(_state).is_empty():
			cmd.apply(_state)
			worked += 1
	var after: Dictionary[StringName, int] = _everything()
	for id: StringName in after:
		assert_true(after[id] <= before.get(id, 0), "%s: %d, before %d" % [id, after[id], before.get(id, 0)])
	assert_true(worked > 100, "%d of them did something" % worked)
	assert_true(CoopRules.broken(_state).is_empty())


func _everything() -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	var bags: Array[Inventory] = []
	for player: PlayerState in _state.players.values():
		bags.append(player.inventory)
		for id: StringName in player.equipment.values():
			out[id] = out.get(id, 0) + 1
	for tile: Vector2i in _state.world.structures:
		if _state.world.container_at(tile) != null:
			bags.append(_state.world.container_at(tile))
	for bag: Inventory in bags:
		for i: int in bag.slot_count():
			var stack: ItemStack = bag.get_slot(i)
			if stack != null:
				out[stack.item_id] = out.get(stack.item_id, 0) + stack.count
	out.erase(&"")
	return out


func test_numbers_that_are_none_never_leave_the_computer() -> void:
	for bad: float in NUMBERS_THAT_ARE_NONE:
		for vector: Vector2 in [Vector2(bad, 0), Vector2(0, bad), Vector2(bad, bad)] as Array[Vector2]:
			for cmd: Command in [AttackCommand.new(vector, 10), DodgeCommand.new(vector), UseSkillCommand.new(0, vector, 10)] as Array[Command]:
				assert_true(NetProtocol.command(1, cmd).is_empty(), str(cmd.to_dict()))
				cmd.player_id = 2
				if not is_finite(bad):
					assert_false(cmd.validate(_state).is_empty(), "%s is refused anyway" % str(cmd.to_dict()))


func test_a_friend_cannot_change_the_difficulty() -> void:
	var before: StringName = _state.world.events.difficulty
	for id: StringName in Difficulty.IDS:
		var command: SetDifficultyCommand = SetDifficultyCommand.new(id)
		command.player_id = 1
		# Whatever the friend writes: the command belongs to the one it came from.
		var arrived: NetProtocol.SeqCommand = NetProtocol.parse_command(NetProtocol.command(1, command), 3)
		assert_eq(arrived.command.player_id, 3)
		assert_eq(arrived.command.validate(_state), "only the owner of the world can do that")
	assert_eq(_state.world.events.difficulty, before)

extends TestCase
## Commands as bytes (CommandCodec): every type has a schema that fits it, survives the trip,
## and only the allowed ones are read from a client.

## One example of every command, with values at the edges of what the game uses.
static func examples() -> Array[Command]:
	var move: MoveCommand = MoveCommand.new(Vector2(2031.37, 1999.913), Vector2i.LEFT, true)
	move.ticks = 3
	var out: Array[Command] = [move, JoinCommand.new("Jörg Ä."), LeaveCommand.new(), SetNameCommand.new("Ann"),
			SelectHotbarCommand.new(7), GatherCommand.new(Vector2i(255, 0)), UseItemCommand.new(23),
			MoveItemCommand.new(0, 23), SplitStackCommand.new(4, 99), DropItemCommand.new(3, 1),
			CraftCommand.new(&"iron_sword", 5), TillCommand.new(Vector2i(-1, 300)), PlantCommand.new(Vector2i(1, 2)),
			WaterCommand.new(Vector2i(1, 2)), HarvestCommand.new(Vector2i(1, 2)), PlaceStructureCommand.new(Vector2i(9, 9)),
			RemoveStructureCommand.new(Vector2i(9, 9)), InteractCommand.new(Vector2i(128, 127)),
			ContainerMoveCommand.new(Vector2i(12, 40), 15, ContainerMoveCommand.PLAYER, 3, -1),
			ContainerMoveCommand.new(ContainerMoveCommand.PLAYER, 1, Vector2i(12, 40), 2, 10),
			AttackCommand.new(Vector2(0.6, -0.8), 87), DodgeCommand.new(Vector2(1, 0)), SetBlockCommand.new(true),
			UseSkillCommand.new(1, Vector2(-1, 0), 40), AssignSkillCommand.new(0, &"lunge"), SpendStatPointCommand.new(&"str"),
			EquipCommand.new(2), UnequipCommand.new(&"weapon"), TalkCommand.new(123456), DialogueChoiceCommand.new(77, &"start", 2),
			CloseDialogueCommand.new(), TrackQuestCommand.new(&""), TradeCommand.new(77, 3, 12, false),
			BuildCommand.new(&"stone_wall", Vector2i(12, 40)), RepairStructureCommand.new(Vector2i(9, 9)),
			DigSandCommand.new(Vector2i(9, 9)),
			CloseShopCommand.new(), GiveGiftCommand.new(77, 5), KnockCommand.new(Vector2i(31, 8)),
			AnimalCommand.new(4321, &"collect"), DismountCommand.new(), FishCommand.new(Vector2i(4, 200)),
			DigCommand.new(Vector2i(7, 8)), PlantSaplingCommand.new(Vector2i(255, 255)),
			PingCommand.new(Vector2i(12, 200)), DropJobCommand.new(&"smith"),
			SetDifficultyCommand.new(Difficulty.HARD)]
	for cmd: Command in out:
		cmd.player_id = 2
	return out


func test_every_command_has_a_schema_that_fits() -> void:
	var known: Array[StringName] = CommandCodec.CLIENT_TYPES + CommandCodec.HOST_TYPES
	for type: StringName in CommandRegistry.type_names():
		if not assert_true(known.has(type), "%s is not in CommandCodec: decide whether clients may send it" % type):
			continue
		var cmd: Command = CommandRegistry.from_dict({"type": type, "player_id": 1, "args": {}})
		var args: Dictionary = cmd.to_dict()["args"]
		var fields: Array[String] = []
		for field: Array in CommandCodec.SCHEMAS[type]:
			fields.append(field[0])
		assert_eq(fields, args.keys(), "the fields of %s" % type)
		assert_eq(cmd.host_only() or type == MoveCommand.TYPE, CommandCodec.HOST_TYPES.has(type), "%s from clients" % type)


func test_every_command_survives_the_trip() -> void:
	var seen: Dictionary[StringName, bool] = {}
	for cmd: Command in examples():
		seen[cmd.type_name()] = true
		var out: NetWriter = NetWriter.new()
		if not assert_true(CommandCodec.encode(out, cmd, true), "%s can be written" % cmd.type_name()):
			continue
		var reader: NetReader = NetReader.new(out.bytes)
		var back: Command = CommandCodec.decode(reader, false)
		assert_true(reader.is_complete(), cmd.type_name())
		if assert_true(back != null, cmd.type_name()):
			assert_eq(JSON.stringify(back.to_dict()), JSON.stringify(cmd.to_dict()))
	assert_eq(seen.size(), CommandRegistry.type_names().size(), "an example of every type")


func test_the_owner_of_a_client_command_is_not_in_it() -> void:
	var out: NetWriter = NetWriter.new()
	var attack: AttackCommand = AttackCommand.new(Vector2.RIGHT)
	attack.player_id = 1
	CommandCodec.encode(out, attack, false)
	assert_eq(CommandCodec.decode(NetReader.new(out.bytes), true, 3).player_id, 3, "always the peer's own")


func test_clients_cannot_send_host_commands() -> void:
	for cmd: Command in examples():
		if CommandCodec.CLIENT_TYPES.has(cmd.type_name()):
			continue
		var out: NetWriter = NetWriter.new()
		CommandCodec.encode(out, cmd, false)
		var reader: NetReader = NetReader.new(out.bytes)
		assert_null(CommandCodec.decode(reader, true, 2), cmd.type_name())
		assert_true(reader.failed)
		assert_true(NetProtocol.command(1, cmd).is_empty(), "%s is not even written" % cmd.type_name())


func test_values_that_make_no_sense_are_not_written() -> void:
	for cmd: Command in [AttackCommand.new(Vector2(NAN, 0)), AttackCommand.new(Vector2(INF, 0)),
			UseItemCommand.new(1 << 40), GatherCommand.new(Vector2i(70000, 0)), CraftCommand.new(&"../x", 1),
			CraftCommand.new(StringName("x".repeat(49)), 1), ContainerMoveCommand.new(&"nonsense", 0, &"player", 0)] as Array[Command]:
		var out: NetWriter = NetWriter.new()
		out.u8(9)
		assert_false(CommandCodec.encode(out, cmd, false), str(cmd.to_dict()))
		assert_eq(out.bytes.size(), 1, "nothing half written")

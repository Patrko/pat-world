extends TestCase
## Command pipeline: validation, rejection, ordering and registry serialization.

var _sim: Simulation


func before_each() -> void:
	_sim = Simulation.new_game(7)


func _events_of(events: Array[GameEvent], type: StringName) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for e: GameEvent in events:
		if e.type == type:
			out.append(e)
	return out


func _select(index: int, player_id: int = 1) -> SelectHotbarCommand:
	var cmd: SelectHotbarCommand = SelectHotbarCommand.new(index)
	cmd.player_id = player_id
	return cmd


func test_select_hotbar_accepts_0_to_7() -> void:
	for i: int in Inventory.HOTBAR_SIZE:
		_sim.submit(_select(i))
		var events: Array[GameEvent] = _sim.step()
		assert_eq(_sim.state.players[1].hotbar_index, i, "hotbar index %d" % i)
		var changed: Array[GameEvent] = _events_of(events, &"hotbar_changed")
		if assert_eq(changed.size(), 1, "one hotbar_changed for %d" % i):
			assert_eq(changed[0].data["index"], i)
			assert_eq(changed[0].player_id, 1)
		assert_eq(_events_of(events, &"command_rejected").size(), 0)


func test_select_hotbar_rejects_out_of_range() -> void:
	_sim.submit(_select(3))
	_sim.step()
	for bad: int in [-1, 8]:
		var before: Dictionary = _sim.state.players[1].to_dict()
		_sim.submit(_select(bad))
		var events: Array[GameEvent] = _sim.step()
		var after: Dictionary = _sim.state.players[1].to_dict()
		# Hunger drains every tick (SurvivalSystem); everything else must be unchanged.
		before.erase("hunger")
		after.erase("hunger")
		assert_eq(after, before, "player unchanged after index %d" % bad)
		assert_eq(_events_of(events, &"hotbar_changed").size(), 0)
		var rejected: Array[GameEvent] = _events_of(events, &"command_rejected")
		if assert_eq(rejected.size(), 1, "one rejection for %d" % bad):
			assert_eq(rejected[0].data["command"], SelectHotbarCommand.TYPE)
			var reason: String = rejected[0].data["reason"]
			assert_false(reason.is_empty(), "rejection has a reason")
			assert_eq(rejected[0].player_id, 1)


func test_validate_reports_reason_without_changing_state() -> void:
	var before: Dictionary = _sim.state.to_dict()
	assert_eq(_select(5).validate(_sim.state), "")
	assert_ne(_select(-1).validate(_sim.state), "")
	assert_ne(_select(8).validate(_sim.state), "")
	assert_eq(_sim.state.to_dict(), before)


func test_unknown_player_is_rejected() -> void:
	_sim.submit(_select(4, 2))
	var events: Array[GameEvent] = _sim.step()
	assert_eq(_sim.state.players[1].hotbar_index, 0)
	var rejected: Array[GameEvent] = _events_of(events, &"command_rejected")
	if assert_eq(rejected.size(), 1):
		assert_eq(rejected[0].player_id, 2)


func test_commands_apply_in_submission_order() -> void:
	_sim.submit(_select(3))
	_sim.submit(_select(6))
	_sim.submit(_select(99))
	_sim.submit(_select(2))
	assert_eq(_sim.pending_count(), 4)
	var events: Array[GameEvent] = _sim.step()
	assert_eq(_sim.pending_count(), 0)
	assert_eq(_sim.state.players[1].hotbar_index, 2, "last command wins")
	var order: Array = []
	for e: GameEvent in events:
		if e.type == &"hotbar_changed":
			order.append(e.data["index"])
		elif e.type == &"command_rejected":
			order.append("rejected")
	assert_eq(order, [3, 6, "rejected", 2])


func test_null_command_is_ignored() -> void:
	_sim.submit(null)
	assert_eq(_sim.pending_count(), 0)


func test_registry_round_trip() -> void:
	var cmd: SelectHotbarCommand = _select(5)
	var d: Dictionary = cmd.to_dict()
	assert_eq(d["type"], "select_hotbar")
	var parsed: Variant = JSON.parse_string(JSON.stringify(d))
	if not assert_true(parsed is Dictionary):
		return
	var parsed_dict: Dictionary = parsed
	var restored: Command = Command.from_dict(parsed_dict)
	if not assert_not_null(restored):
		return
	assert_true(restored is SelectHotbarCommand)
	assert_eq(restored.type_name(), SelectHotbarCommand.TYPE)
	assert_eq(restored.player_id, 1)
	var hotbar: SelectHotbarCommand = restored as SelectHotbarCommand
	assert_eq(hotbar.index, 5)
	assert_eq(restored.to_dict(), cmd.to_dict())
	assert_true(CommandRegistry.type_names().has(SelectHotbarCommand.TYPE))
	assert_true(CommandRegistry.script_for(SelectHotbarCommand.TYPE) == SelectHotbarCommand)


func test_registry_rejects_unknown_or_malformed() -> void:
	assert_null(Command.from_dict({"type": "no_such_command", "player_id": 1}))
	assert_null(Command.from_dict({}))
	assert_null(Command.from_dict({"type": 5}))
	var bad_args: Command = Command.from_dict({"type": "select_hotbar", "player_id": 1, "args": {"index": "abc"}})
	if assert_not_null(bad_args, "malformed args still build a command"):
		assert_ne(bad_args.validate(_sim.state), "", "but validation rejects it")
	var no_player: Command = Command.from_dict({"type": "select_hotbar", "args": {"index": 1}})
	if assert_not_null(no_player):
		assert_ne(no_player.validate(_sim.state), "", "a command without a player is rejected")

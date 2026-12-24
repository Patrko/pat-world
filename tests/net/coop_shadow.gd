class_name CoopShadow
extends Node
## The rules of a co-op world without the network, as fast as the computer can: one world with
## four players (CoopBrain), and next to it two copies as friends' computers have them, which
## only get the bytes of every frame. `old` was copied once and runs on its own ever since;
## `new` is copied again every now and then, like a friend who joins at that moment. After every
## tick the hashes the game itself compares have to be equal, every now and then the whole states, and the
## events of every tick. The first difference is printed down to the field, then that copy is made new and
## the run goes on. Friends also leave in the middle of whatever they do and come back; what is theirs has
## to be the same then.
##
## --world=village|beach|moon|wastes|snow --seed=N --days=N (or --ticks=N) --players=N
## --renew=TICKS (about how often `new` is made new) --plan=NAME (every bot only does that)
## --leave=0 (nobody leaves) --hour=N --difficulty=ID
## Exit code 1 when something was different.

var _args: Dictionary[String, String] = {}
var _main: Simulation
var _copies: Dictionary[String, Simulation] = {}
var _brains: Dictionary[int, CoopBrain] = {}
var _hands: Dictionary[int, PlayerController] = {}
var _pending: Dictionary[int, Array] = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _renew_at: int = 0
var _back_at: Dictionary[int, int] = {}
var _before: Dictionary[int, Dictionary] = {}
var _events: Dictionary[StringName, int] = {}
var _rejected: Dictionary[String, int] = {}
var _applied: Dictionary[StringName, int] = {}
var _problems: Array[String] = []
var _joins: int = 0
var _camp: Vector2i
var _left_while: Dictionary[String, int] = {}
## Broken rules already told.
var _known: Dictionary[String, bool] = {}


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		_args[arg.get_slice("=", 0).trim_prefix("--")] = arg.get_slice("=", 1)
	GameServer.autostart = false
	GameServer.set_process(false)
	_rng.seed = hash(_args.get("seed", "7") + _args.get("world", "village"))
	_main = Simulation.new_game(int(_args.get("seed", "7")), StringName(_args.get("difficulty", "normal")))
	_camp = CoopLand.prepare(_main.state, StringName(_args.get("world", "village")))
	if _args.has("hour"):
		_main.state.clock.tick_in_day = ClockState.ticks_at(int(_args["hour"]), 0)
	for player_id: int in range(1, int(_args.get("players", "4")) + 1):
		_enter(player_id)
	_copies["old"] = _copy()
	_copies["new"] = _copy()


func _process(_delta: float) -> void:
	var ticks: int = int(_args["ticks"]) if _args.has("ticks") else int(float(_args.get("days", "1")) * ClockState.TICKS_PER_DAY)
	var started: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 200:
		if _main.state.tick >= ticks or _problems.size() >= 12:
			_finish()
			return
		_step()


func _enter(player_id: int) -> void:
	var brain: CoopBrain = CoopBrain.new()
	brain.player_id = player_id
	brain.camp = _camp
	brain.rng.seed = _rng.randi()
	if _args.has("plan"):
		for id: String in _args["plan"].split(","):
			brain.only.append(StringName(id))
	_pending[player_id] = []
	brain.send = func(cmd: Command) -> void: _pending[player_id].append(cmd)
	_brains[player_id] = brain
	var hand: PlayerController = PlayerController.new()
	hand.player_id = player_id
	_hands[player_id] = hand


## What a friend gets when it joins now.
func _copy() -> Simulation:
	var job: SnapshotPackJob = SnapshotPackJob.new(_main.state)
	job.finish()
	var out: Array[GameState] = []
	var problem: String = NetSnapshot.unpack(job.packed, job.raw_size, _main.state.world.map, out)
	if not problem.is_empty():
		_problem("a copy cannot be read: " + problem)
		return Simulation.new(GameState.from_dict(_main.state.to_dict(), _main.state.world.map))
	return Simulation.new(out[0])


func _step() -> void:
	var state: GameState = _main.state
	var commands: Array[Command] = _main.take_pending()
	for player_id: int in _brains:
		var player: PlayerState = state.players.get(player_id, null)
		if player == null:
			continue
		var hand: PlayerController = _hands[player_id]
		hand.predicted = player.position
		hand.set("_hotbar_index", player.hotbar_index)
		var input: PlayerController.TickInput = PlayerController.TickInput.new()
		_brains[player_id].think(state, player, player.position, input)
		commands.append_array(hand.step_input(state, player, input))
		commands.append_array(_pending[player_id])
		_pending[player_id].clear()
	_come_and_go(state, commands)
	var frame: NetProtocol.Frame = NetProtocol.Frame.new()
	frame.tick = state.tick
	frame.commands = commands
	var bytes: PackedByteArray = NetProtocol.frame(frame)
	var events: Array[GameEvent] = _run(_main, bytes)
	_note(events)
	var whole: bool = state.tick % 500 == 0
	for key: String in _copies:
		var copy: Simulation = _copies[key]
		var theirs: Array[GameEvent] = _run(copy, bytes)
		var different: bool = _events_differ(events, theirs, key)
		var slot: int = StateHash.slot_at(state.tick)
		if whole:
			different = different or StateHash.of_state(state) != StateHash.of_state(copy.state)
		elif slot >= 0:
			different = different or StateHash.of_slot(state, slot) != StateHash.of_slot(copy.state, slot)
		var paths: Array[String] = []
		if different or whole:
			CoopDiff.find(copy.state.to_dict(), state.to_dict(), "", paths)
			different = different or not paths.is_empty()
		if different:
			_problem("tick %d (%s): copy `%s` differs: %s\n      commands: %s" % [state.tick, state.clock.time_text() if state.clock.has_method("time_text") else str(state.clock.hour()),
					key, "\n        ".join(paths.slice(0, 12)), _names(commands)])
			_copies[key] = _copy()
	if state.tick >= _renew_at:
		_renew_at = state.tick + _rng.randi_range(1, 2 * int(_args.get("renew", "400")))
		_joins += 1
		_copies["new"] = _copy()
	if state.tick % 50 == 0:
		for problem: String in CoopRules.broken(state):
			if not _known.has(problem):
				_known[problem] = true
				_problem("tick %d: %s" % [state.tick, problem])


func _run(sim: Simulation, bytes: PackedByteArray) -> Array[GameEvent]:
	var frame: NetProtocol.Frame = NetProtocol.parse_frame(bytes)
	if frame == null:
		_problem("a frame cannot be read")
		return []
	for cmd: Command in frame.commands:
		sim.submit(cmd)
		if sim == _main:
			_applied[cmd.type_name()] = _applied.get(cmd.type_name(), 0) + 1
	return sim.step()


func _events_differ(ours: Array[GameEvent], theirs: Array[GameEvent], key: String) -> bool:
	for i: int in maxi(ours.size(), theirs.size()):
		if i >= ours.size() or i >= theirs.size() or ours[i].type != theirs[i].type or ours[i].player_id != theirs[i].player_id \
				or str(ours[i].data) != str(theirs[i].data):
			_problem("tick %d: events of `%s` differ: %s / %s" % [_main.state.tick - 1, key,
					"none" if i >= ours.size() else "%s %s" % [ours[i].type, ours[i].data],
					"none" if i >= theirs.size() else "%s %s" % [theirs[i].type, theirs[i].data]])
			return true
	return false


func _come_and_go(state: GameState, commands: Array[Command]) -> void:
	for player_id: int in _brains:
		if player_id == GameState.OWNER_ID or (_args.get("leave", "1") == "0" and state.players.has(player_id)):
			continue
		if state.players.has(player_id):
			if _rng.randf() > 0.0004 and not _wants_to_leave(state, state.players[player_id]):
				continue
			var player: PlayerState = state.players[player_id]
			for thing: String in (CoopRules.doing(state, player) + ", " + CoopRules.around(state, player)).split(", ", false):
				_left_while[thing] = _left_while.get(thing, 0) + 1
			var leave: LeaveCommand = LeaveCommand.new()
			leave.player_id = player_id
			commands.append(leave)
			_back_at[player_id] = state.tick + _rng.randi_range(2, 1200)
			_before[player_id] = CoopRules.belongings(player)
			_before[player_id]["pet"] = _pet_of(state, player_id)
			_before[player_id]["commands"] = _names(commands.filter(func(c: Command) -> bool: return c.player_id == player_id))
		elif state.away_players.has(player_id) and state.tick >= _back_at.get(player_id, 0):
			var after: Dictionary = CoopRules.belongings(state.away_players[player_id])
			var pet: int = _pet_of(state, player_id)
			if _before.has(player_id):
				for key: String in after:
					# The commands sent with the goodbye still count; a fainted player loses things.
					if after[key] != _before[player_id][key] and _before[player_id]["commands"] == "player_leave" and not _before[player_id]["fainted"]:
						_problem("tick %d: %s of player %d changed while away: %s -> %s" % [state.tick, key, player_id, _before[player_id][key], after[key]])
				if _before[player_id]["pet"] != 0 and pet == 0:
					_problem("tick %d: the pet of player %d is gone" % [state.tick, player_id])
			var join: JoinCommand = JoinCommand.new("Friend %d" % player_id)
			join.player_id = player_id
			commands.append(join)


static func _pet_of(state: GameState, player_id: int) -> int:
	var pet: EntityState = Pets.following(state, player_id)
	return 0 if pet == null else pet.id


## More often in the middle of something.
func _wants_to_leave(state: GameState, player: PlayerState) -> bool:
	return (CoopRules.doing(state, player) != "nothing" or CoopRules.around(state, player).contains(" in the air")) \
			and _rng.randf() < 0.0015


func _names(commands: Array) -> String:
	var out: PackedStringArray = PackedStringArray()
	for cmd: Command in commands:
		if not cmd is MoveCommand:
			out.append(String(cmd.type_name()))
	return ", ".join(out)


func _note(events: Array[GameEvent]) -> void:
	for e: GameEvent in events:
		_events[e.type] = _events.get(e.type, 0) + 1
		if e.type == &"command_rejected":
			var text: String = "%s: %s" % [e.data["command"], e.data["reason"]]
			_rejected[text] = _rejected.get(text, 0) + 1


func _problem(text: String) -> void:
	_problems.append(text)
	print("PROBLEM ", text)


func _finish() -> void:
	set_process(false)
	var plans: Dictionary[StringName, int] = {}
	for player_id: int in _brains:
		for plan: StringName in _brains[player_id].done:
			plans[plan] = plans.get(plan, 0) + _brains[player_id].done[plan]
	print("== shadow %s seed %s: %d ticks (%.1f days), %d late copies, left while %s, %d problems" % [_args.get("world", "village"),
			_args.get("seed", "7"), _main.state.tick, float(_main.state.tick) / ClockState.TICKS_PER_DAY, _joins, _left_while, _problems.size()])
	print("plans: ", plans)
	print("events: ", _events)
	print("commands: ", _applied)
	if _args.has("rejected"):
		print("rejected: ", _rejected)
	for hand: PlayerController in _hands.values():
		hand.free()
	get_tree().quit(1 if not _problems.is_empty() else 0)

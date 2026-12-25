class_name ClientWorld
extends RefCounted
## The world as a friend's computer runs it (SPEC 10.3): a Simulation that only steps with
## the host's frames (NetClient), at the pace of PlaybackClock, plus the prediction of the
## own player's walking (MovePrediction). GameServer owns one while it is a client, calls
## process() every rendered frame and passes the signals on.
##
## Two clocks run here: the playback of the host's ticks, and an even 20 Hz clock for the
## own input (input_due), so walking does not feel the network.
##
## Every frame may carry the hash of one part of the state (StateHash). When the own state
## differs, that is logged as a warning, a new copy is asked for, and the game goes on with
## the old one. The copy is of the host's present, usually some ticks ahead of the playback:
## then it waits until the old world has played up to its tick, and replaces it there. When
## it is behind, the frames since then are applied to it at once. Either way every tick is
## played once: no event is lost or comes twice, and nothing jumps in time.

## Prediction errors up to this many pixels are smoothed, longer ones snap. (Dashes and
## pushes are always smoothed: they are not errors.)
const SNAP_PX: float = 24.0
## Frames run at once while catching up after loading.
const CATCH_UP_STEPS: int = 30
const MAX_INPUT_STEPS: int = 5
## With this many moves unanswered (about a second: the network stopped) the own player
## stands still: the host would throw further ones away (PeerInput) and pull it back.
const MAX_UNANSWERED_MOVES: int = 20

## Where joining is: NetClient.STAGE_NAMES and 0..1.
signal progressed(stage: StringName, progress: float)
## The own player is in the world now; `sim` runs it. Before the events of that step.
signal entered
## A step is done; its events.
signal stepped(events: Array[GameEvent])
## Time for one tick of input: submit() the own player's commands now.
signal input_due
## The predicted position changed by `offset` because of a frame; `snap`: too much to smooth.
signal corrected(offset: Vector2, snap: bool)
## A new copy of the state replaced a wrong one (`sim` is a new object). `tick`, `part`: where
## the difference was found (StateHash.PARTS).
signal resynced(tick: int, part: StringName)
## The connection is over (NetProtocol.REASON_*).
signal ended(reason: StringName)

var net: NetClient = NetClient.new()
## Null until the first copy of the state is loaded.
var sim: Simulation = null
var clock: PlaybackClock = PlaybackClock.new()
var prediction: MovePrediction = MovePrediction.new()
## The own player is in the world.
var is_in: bool = false
## For measurements: corrections during play and the biggest, in pixels (not counting
## dashes and pushes), snaps, and resyncs.
var corrections: int = 0
var max_correction: float = 0.0
var snaps: int = 0
var resyncs: int = 0

var _input_time: float = 0.0
var _last_stage: StringName = &""
var _last_progress: float = -1.0
var _mismatch_tick: int = -1
var _mismatch_part: StringName = &""
var _over: bool = false


func start(address: String, port: int, hello: NetProtocol.Hello) -> void:
	net.start(address, port, hello)


## start() over a link that is on its way already (a friend code: SocketLink).
func start_link(link: NetLink, hello: NetProtocol.Hello) -> void:
	net.start_link(link, hello)


## One rendered frame of `delta` seconds.
func process(delta: float) -> void:
	if _over:
		net.poll(delta, null)
		return
	net.poll(delta, null if sim == null else sim.state.world.map)
	var now: float = float(Time.get_ticks_usec()) / 1000000.0
	for frame: NetProtocol.Frame in net.arrived:
		clock.frame_arrived(frame.tick, now)
	if net.stage == NetClient.Stage.ENDED:
		_over = true
		ended.emit(net.reason)
		return
	_tell_progress()
	_use_copy()
	if sim == null or _over:
		return
	_play(delta)
	if is_in and not _over:
		_input_time += delta
		var steps: int = 0
		while _input_time >= PlaybackClock.TICK_SECONDS and steps < MAX_INPUT_STEPS and not _over:
			_input_time -= PlaybackClock.TICK_SECONDS
			steps += 1
			input_due.emit()
		if _input_time >= PlaybackClock.TICK_SECONDS:
			_input_time = 0.0
	net.flush()


## No signals and no steps any more, also when called from a signal handler.
func stop() -> void:
	_over = true


## Sends the own player's command. A MoveCommand goes as the motion from the predicted
## position to its target, and is predicted at once. Commands before the own player is in,
## and those a client may not send, are ignored.
func submit(cmd: Command) -> void:
	if not is_in or _over or cmd == null:
		return
	if cmd is MoveCommand:
		var move: MoveCommand = cmd
		var player: PlayerState = own_player()
		if player == null or not move.target_position.is_finite() or prediction.waiting() >= MAX_UNANSWERED_MOVES:
			return
		var motion: Vector2 = (move.target_position - prediction.position).limit_length(PeerInput.MAX_MOTION_PX * 0.99)
		var seq: int = net.send_move(motion, move.facing, move.sprinting)
		prediction.add(sim.state, player, seq, motion, move.sprinting)
	elif not net.send_command(cmd):
		push_warning("GameServer: a client cannot send the command %s." % cmd.type_name())
	elif cmd is SetBlockCommand:
		prediction.shield(net.last_seq(), (cmd as SetBlockCommand).active)


func own_player() -> PlayerState:
	return null if sim == null else sim.state.players.get(net.player_id, null)


## 0..1 between the last own input tick and the next.
func input_fraction() -> float:
	return clampf(_input_time / PlaybackClock.TICK_SECONDS, 0.0, 1.0)


## Installs a finished copy of the state when it is time for it: at once when joining, else as
## soon as the running world is at its tick (or already past it). Called after every tick.
func _use_copy() -> void:
	if _over or not net.has_state() or (sim != null and sim.state.tick < net.state_tick):
		return
	var copy: GameState = net.take_state()
	if sim == null:
		sim = Simulation.new(copy)
		clock.reset()
	else:
		_replace(copy)


## Goes on with `copy` instead of the running state, at the tick where that is.
func _replace(copy: GameState) -> void:
	var tick: int = sim.state.tick
	if net.state_tick < tick and not net.has_history(net.state_tick, tick):
		push_warning("Co-op: the new copy of the world came too late; asking again.")
		net.request_resync(0)
		return
	var fresh: Simulation = Simulation.new(copy)
	for frame: NetProtocol.Frame in net.replay_frames(tick):
		_step(fresh, frame)
	sim = fresh
	resyncs += 1
	var player: PlayerState = own_player()
	if player == null:
		_fail("the own player is not in the new copy of the world")
		return
	resynced.emit(_mismatch_tick, _mismatch_part)
	if not _over:
		_reconcile(prediction.acked_seq)


func _play(delta: float) -> void:
	var waiting: int = net.frames.size()
	var steps: int = 0
	if net.stage == NetClient.Stage.CATCHING_UP:
		steps = mini(waiting, CATCH_UP_STEPS)
		if waiting - steps <= int(clock.wanted):
			steps = maxi(waiting - int(clock.wanted), 0)
			net.send_ready()
	else:
		steps = clock.advance(delta, waiting)
	for i: int in steps:
		if _over:
			return
		_run(net.next_frame())
		_use_copy()


func _run(frame: NetProtocol.Frame) -> void:
	if frame.hash_slot >= 0 and not net.is_resyncing() \
			and StateHash.of_slot(sim.state, frame.hash_slot) != frame.slot_hash:
		_mismatch_tick = frame.tick
		_mismatch_part = StateHash.part_of(frame.hash_slot)
		push_warning("Co-op: the world differs from the host's at tick %d in %s; getting a new copy."
				% [_mismatch_tick, _mismatch_part])
		net.request_resync(frame.hash_slot)
	var events: Array[GameEvent] = _step(sim, frame)
	if not is_in and net.stage == NetClient.Stage.ENTERING and own_player() != null:
		is_in = true
		net.stage = NetClient.Stage.PLAYING
		prediction.reset(own_player().position)
		_tell_progress()
		entered.emit()
	if not is_in or _over:
		return
	if own_player() == null:
		_fail("the own player is gone")
		return
	stepped.emit(events)
	if not _over:
		_reconcile(frame.acks.get(net.player_id, prediction.acked_seq))


static func _step(p_sim: Simulation, frame: NetProtocol.Frame) -> Array[GameEvent]:
	for cmd: Command in frame.commands:
		p_sim.submit(cmd)
	return p_sim.step()


func _reconcile(acked_seq: int) -> void:
	prediction.reconcile(sim.state, own_player(), acked_seq)
	var error: float = prediction.last_error.length()
	if error == 0.0:
		return
	var snap: bool = error > SNAP_PX and not prediction.last_was_forced
	if not prediction.last_was_forced:
		corrections += 1
		max_correction = maxf(max_correction, error)
		snaps += 1 if snap else 0
	corrected.emit(prediction.last_error, snap)


## The host says something impossible (`what`).
func _fail(what: String) -> void:
	_over = true
	net.give_up(what)
	ended.emit(NetProtocol.REASON_BAD_DATA)


func _tell_progress() -> void:
	var stage: StringName = NetClient.STAGE_NAMES[net.stage]
	var progress: float = snappedf(net.progress(), 0.01)
	if not is_in and (stage != _last_stage or progress != _last_progress):
		_last_stage = stage
		_last_progress = progress
		progressed.emit(stage, progress)

extends Node
## Dev check (task 8b), windowed: how the player is drawn while walking in the real game
## scene. Run from the project root (needs a window; headless renders nothing):
##   tools/godot.sh --path . --max-fps 60 res://src/game/dev/player_motion_check.tscn
##   tools/godot.sh --path . --disable-vsync --max-fps 144 res://src/game/dev/player_motion_check.tscn
## (with V-Sync on the frame rate cannot exceed the monitor's). Add `-- --shots` to save
## docs/screenshots/task8b_gather.png (+ _3x) on the strike frame of the first swing.
##
## Drives the game only through input actions, set on GameServer.pre_step before the
## player controller reads them (this node connects first): walk (BFS) to the nearest
## tile with OPEN_AREA free tiles right of and below it, stand, walk right, down, left,
## up, sprint right (LEG_TICKS each, no pause between), stand, then walk to the nearest
## free tile below a tree, face it and hold E for GATHER_SWINGS swings. Sprinting starts
## only once Shift has been held past a tap (task 16a, SprintDodgeInput), so the sprint
## leg is preceded by SPRINT_START: right + Shift for SPRINT_START_TICKS ticks, not
## measured as a leg (its turn into right is).
##
## Every frame, on RenderingServer.frame_pre_draw (what is about to be drawn), it logs
## the PlayerView position (whole pixels), the unrounded interpolated position, the
## player's offset from the camera's screen centre, and the visual's facing, animation
## and frame. Report per leg (steady part: EDGE_FRAMES dropped at each end):
## - even steps: max deviation of the drawn position from the straight line
##   position = c + speed * t (t = summed frame deltas, the clock GameServer steps on);
##   whole-pixel rounding alone gives at most 0.5 px; the unrounded position should
##   deviate ~0. Histogram of per-frame pixel steps. Sideways wobble.
## - sprite vs camera: spread of the player's offset from the camera centre (0 = the
##   camera follows the same whole pixel as the sprite every frame).
## - facing: frames whose drawn pixel moved against the visual's facing; at each turn,
##   frames from the visual turning to the drawn pixel first moving the new way.
## - walk/idle: frames moving but not walking; walk-cycle rate (8 fps walk, 12.8 sprint);
##   at the stop, frames from the last drawn move to idle.
## Exit 0 when every check passes (and no position corrections or rejected commands).

const MAIN_SCENE: String = "res://main.tscn"
const SHOT_DIR: String = "res://docs/screenshots/"
const UPSCALE: int = 3
const ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down", &"sprint_dodge", &"interact"]
const TREES: Array[StringName] = [&"oak_tree", &"pine_tree"]
const SETTLE_TICKS: int = 10
const LEG_TICKS: int = 30
const STAND_TICKS: int = 10
const GATHER_SWINGS: int = 2
const TIMEOUT_MSEC: int = 90000
## Frames dropped at each end of a leg before measuring the steady part.
const EDGE_FRAMES: int = 3
## Allowed deviation of the drawn position from the line: rounding (0.5) + float slack.
const MAX_ROUNDED_DEVIATION: float = 0.51
const MAX_SMOOTH_DEVIATION: float = 0.01
const WALK_FPS_TOLERANCE: float = 0.15

## Shift held this long before the sprint leg: the walk ticks of a would-be tap plus
## the first sprinting tick.
const SPRINT_START_TICKS: int = SprintDodgeInput.TAP_TICKS + 1

enum Phase { SETTLE, GO_OPEN, SETTLE_OPEN, RIGHT, DOWN, LEFT, UP, SPRINT_START, SPRINT_RIGHT, STAND, GO_TREE,
		FACE_TREE, GATHER, DONE }

## Free tiles needed for the legs, from the start tile: right 6 + sprint start 1.2 +
## sprint 10, down 6.
const OPEN_AREA: Vector2i = Vector2i(19, 8)

## Legs measured: phase, direction, sprint.
const LEGS: Array[Array] = [
	[Phase.RIGHT, Vector2i.RIGHT, false], [Phase.DOWN, Vector2i.DOWN, false],
	[Phase.LEFT, Vector2i.LEFT, false], [Phase.UP, Vector2i.UP, false],
	[Phase.SPRINT_RIGHT, Vector2i.RIGHT, true],
]

## Turns measured: phase, direction (the sprint leg's turn happens in SPRINT_START).
const TURNS: Array[Array] = [
	[Phase.RIGHT, Vector2i.RIGHT], [Phase.DOWN, Vector2i.DOWN], [Phase.LEFT, Vector2i.LEFT],
	[Phase.UP, Vector2i.UP], [Phase.SPRINT_START, Vector2i.RIGHT],
]


## One drawn frame.
class Sample:
	extends RefCounted
	var t: float = 0.0
	var phase: int = 0
	var pos: Vector2 = Vector2.ZERO
	var smooth: Vector2 = Vector2.ZERO
	var cam_offset: Vector2 = Vector2.ZERO
	var facing: Vector2i = Vector2i.ZERO
	var anim: StringName = &""
	var frame: int = 0
	var seg_len: float = 0.0
	var seg_facing: Vector2i = Vector2i.ZERO


var _main: Node = null
var _view: PlayerView = null
var _controller: PlayerController = null
var _camera: Camera2D = null
var _phase: Phase = Phase.SETTLE
var _phase_ticks: int = 0
var _time: float = 0.0
var _samples: Array[Sample] = []
var _deltas: PackedFloat32Array = PackedFloat32Array()
var _path: Array[Vector2i] = []
var _path_index: int = 0
var _tree_tile: Vector2i = Vector2i(-1, -1)
var _swings: int = 0
var _swing_anims: PackedStringArray = PackedStringArray()
var _corrections: int = 0
var _rejections: PackedStringArray = PackedStringArray()
var _failures: PackedStringArray = PackedStringArray()
var _shots: bool = false
var _shot_done: bool = false
var _start_msec: int = 0
var _finished: bool = false


func _ready() -> void:
	_shots = OS.get_cmdline_user_args().has("--shots")
	GameServer.pre_step.connect(_on_pre_step)
	GameServer.position_corrected.connect(_on_position_corrected)
	GameServer.command_rejected.connect(_on_command_rejected)
	GameServer.node_hit.connect(_on_node_hit)
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	_view = _main.get("player_view") as PlayerView
	_controller = _main.get("controller") as PlayerController
	_camera = _main.get("camera") as Camera2D
	RenderingServer.frame_pre_draw.connect(_on_frame_pre_draw)
	_start_msec = Time.get_ticks_msec()
	print("motion_check: start at %s; refresh rate %.1f Hz, max_fps %d, vsync %d" % [
			_player().position, DisplayServer.screen_get_refresh_rate(), Engine.max_fps,
			DisplayServer.window_get_vsync_mode()])


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_on_frame_pre_draw):
		RenderingServer.frame_pre_draw.disconnect(_on_frame_pre_draw)


func _process(delta: float) -> void:
	if _finished:
		return
	_time += delta
	if _phase >= Phase.RIGHT and _phase <= Phase.STAND:
		_deltas.append(delta)
	if Time.get_ticks_msec() - _start_msec > TIMEOUT_MSEC:
		_fail("timeout in phase %s" % Phase.keys()[_phase])
		_finish()
	elif _phase == Phase.DONE:
		_finish()


func _on_frame_pre_draw() -> void:
	if _finished or _view == null:
		return
	var s: Sample = Sample.new()
	s.t = _time
	s.phase = _phase
	s.pos = _view.global_position
	s.smooth = _controller.previous.lerp(_controller.predicted, GameServer.tick_fraction())
	s.cam_offset = s.pos - _camera.get_screen_center_position()
	s.facing = _view.visual.get_facing()
	s.anim = _view.visual.current_animation()
	s.frame = _view.visual.current_frame()
	s.seg_len = _controller.previous.distance_to(_controller.predicted)
	s.seg_facing = _controller.facing
	_samples.append(s)
	if _phase == Phase.GATHER and _view.visual.get_action() == PlayerView.ATTACK_ACTION:
		if _swing_anims.is_empty() or _swing_anims[_swing_anims.size() - 1] != String(s.anim):
			_swing_anims.append(String(s.anim))
		if _shots and not _shot_done and s.frame == 1:
			_shot_done = true
			_shoot.call_deferred("task8b_gather")


func _on_pre_step() -> void:
	_phase_ticks += 1
	match _phase:
		Phase.SETTLE:
			_press([])
			if _phase_ticks >= SETTLE_TICKS:
				if _plan(_is_open_area):
					print("motion_check: open area at tile %s, %d tiles away" % [_path[_path.size() - 1], _path.size() - 1])
					_go(Phase.GO_OPEN)
				else:
					_fail("no open area")
					_go(Phase.DONE)
		Phase.GO_OPEN:
			if _follow(_player()):
				_go(Phase.SETTLE_OPEN)
		Phase.SETTLE_OPEN:
			_press([])
			if _phase_ticks >= SETTLE_TICKS:
				_go(Phase.RIGHT)
		Phase.RIGHT:
			_timed([&"move_right"], LEG_TICKS, Phase.DOWN)
		Phase.DOWN:
			_timed([&"move_down"], LEG_TICKS, Phase.LEFT)
		Phase.LEFT:
			_timed([&"move_left"], LEG_TICKS, Phase.UP)
		Phase.UP:
			_timed([&"move_up"], LEG_TICKS, Phase.SPRINT_START)
		Phase.SPRINT_START:
			_timed([&"move_right", &"sprint_dodge"], SPRINT_START_TICKS, Phase.SPRINT_RIGHT)
		Phase.SPRINT_RIGHT:
			_timed([&"move_right", &"sprint_dodge"], LEG_TICKS, Phase.STAND)
		Phase.STAND:
			if _timed([], STAND_TICKS, Phase.GO_TREE):
				if _plan(_is_below_tree):
					_tree_tile = _path[_path.size() - 1] + Vector2i.UP
				else:
					_fail("no reachable tree")
					_go(Phase.DONE)
		Phase.GO_TREE:
			if _follow(_player()):
				_go(Phase.FACE_TREE)
		Phase.FACE_TREE:
			_press([&"move_up"])
			if _phase_ticks > 3:
				_press([])
				_go(Phase.GATHER)
		Phase.GATHER:
			_press([&"interact"])
			if _swings >= GATHER_SWINGS and _view.visual.get_action() == &"":
				_press([])
				_go(Phase.DONE)
			elif _phase_ticks > 400:
				_fail("only %d swings" % _swings)
				_go(Phase.DONE)
		_:
			_press([])


func _timed(keys: Array, ticks: int, next: Phase) -> bool:
	if _phase_ticks <= ticks:
		_press(keys)
		return false
	_go(next)
	_on_pre_step_again()
	return true


## The next phase's first tick is this same step (no idle tick between legs).
func _on_pre_step_again() -> void:
	_phase_ticks = 0
	if _phase >= Phase.RIGHT and _phase <= Phase.STAND:
		_on_pre_step()


func _go(phase: Phase) -> void:
	_phase = phase
	_phase_ticks = 0


func _player() -> PlayerState:
	return GameServer.state.players[1]


func _press(held: Array) -> void:
	for action: StringName in ACTIONS:
		if held.has(action):
			Input.action_press(action)
		else:
			Input.action_release(action)


func _is_below_tree(tile: Vector2i) -> bool:
	return TREES.has(GameServer.state.world.live_node_at(tile + Vector2i.UP))


func _is_open_area(tile: Vector2i) -> bool:
	return DevPaths.is_open_area(GameServer.state, tile, OPEN_AREA)


## Path from the player's tile to the nearest tile where `is_goal(tile)`; fills _path.
func _plan(is_goal: Callable) -> bool:
	var start: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(_player().position))
	_path = DevPaths.plan(GameServer.state, start, is_goal)
	_path_index = 0
	return not _path.is_empty()


func _follow(player: PlayerState) -> bool:
	if _phase_ticks > _path.size() * 20 + 100:
		_fail("stuck following the path at %s" % player.position)
		_go(Phase.DONE)
		return false
	var steer: Array = DevPaths.steer(_path, _path_index, player.position)
	var action: StringName = steer[0]
	_path_index = steer[1]
	_press([] if action == &"" else [action])
	return action == &""


func _shoot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var big: Image = img.duplicate() as Image
	big.resize(img.get_width() * UPSCALE, img.get_height() * UPSCALE, Image.INTERPOLATE_NEAREST)
	for pair: Array in [[img, SHOT_DIR + file_name + ".png"], [big, SHOT_DIR + file_name + "_%dx.png" % UPSCALE]]:
		var image: Image = pair[0]
		var path: String = pair[1]
		if image.save_png(ProjectSettings.globalize_path(path)) != OK:
			_fail("cannot save %s" % path)
		else:
			print("motion_check: saved %s (%s, frame %d)" % [path, _view.visual.current_animation(),
					_view.visual.current_frame()])


func _on_position_corrected(_player_id: int, _position: Vector2) -> void:
	_corrections += 1


func _on_command_rejected(player_id: int, command: StringName, reason: String) -> void:
	_rejections.append("tick %d player %d %s: %s" % [GameServer.state.tick, player_id, command, reason])


func _on_node_hit(player_id: int, tile: Vector2i, _node_id: StringName, _hits_taken: int, _hits_needed: int) -> void:
	if player_id == 1 and tile == _tree_tile:
		_swings += 1


func _fail(message: String) -> void:
	_failures.append(message)
	printerr("motion_check: FAIL %s" % message)


## Samples of `phase`.
func _phase_samples(phase: int) -> Array[Sample]:
	var out: Array[Sample] = []
	for s: Sample in _samples:
		if s.phase == phase:
			out.append(s)
	return out


func _analyze_leg(index: int) -> void:
	var leg: Array = LEGS[index]
	var phase: int = leg[0]
	var dir_i: Vector2i = leg[1]
	var sprint: bool = leg[2]
	var dir: Vector2 = Vector2(dir_i)
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var speed: float = MoveCommand.speed(sprint)
	var step_len: float = speed / float(ClockState.TICKS_PER_SECOND)
	var label: String = Phase.keys()[phase]
	var all: Array[Sample] = _phase_samples(phase)
	var moving: Array[Sample] = []
	var obstructed: int = 0
	for s: Sample in all:
		if s.seg_len > CharacterMotion.MOVE_EPSILON_PX and s.seg_facing == dir_i:
			moving.append(s)
			if absf(s.seg_len - step_len) > 0.01:
				obstructed += 1
	if moving.size() <= EDGE_FRAMES * 2 + 2:
		_fail("%s: only %d moving frames" % [label, moving.size()])
		return
	var steady: Array[Sample] = moving.slice(EDGE_FRAMES, moving.size() - EDGE_FRAMES)
	var offset_sum: float = 0.0
	for s: Sample in steady:
		offset_sum += s.smooth.dot(dir) - speed * s.t
	var c: float = offset_sum / float(steady.size())
	var dev_r: float = 0.0
	var dev_s: float = 0.0
	var perp_min: float = INF
	var perp_max: float = -INF
	var steps: Dictionary[int, int] = {}
	var not_whole: int = 0
	for i: int in steady.size():
		var s: Sample = steady[i]
		var line: float = c + speed * s.t
		dev_r = maxf(dev_r, absf(s.pos.dot(dir) - line))
		dev_s = maxf(dev_s, absf(s.smooth.dot(dir) - line))
		perp_min = minf(perp_min, s.pos.dot(perp))
		perp_max = maxf(perp_max, s.pos.dot(perp))
		if s.pos != s.pos.floor():
			not_whole += 1
		if i > 0:
			var step: int = roundi(s.pos.dot(dir) - steady[i - 1].pos.dot(dir))
			var count: int = steps.get(step, 0)
			steps[step] = count + 1
	var dt: float = (steady[steady.size() - 1].t - steady[0].t) / float(steady.size() - 1)
	# Sprite vs camera: offset from the camera's screen centre over the whole leg.
	var off_min: Vector2 = Vector2(INF, INF)
	var off_max: Vector2 = Vector2(-INF, -INF)
	var against: int = 0
	var not_walking: int = 0
	var frame_changes: int = 0
	for i: int in all.size():
		var s: Sample = all[i]
		off_min = off_min.min(s.cam_offset)
		off_max = off_max.max(s.cam_offset)
		# The frame the visual turns may still show the tail of the old step (that frame
		# spans the step); any other drawn move must go the way the visual faces.
		if i > 0 and s.facing == all[i - 1].facing:
			var moved: Vector2 = s.pos - all[i - 1].pos
			if moved != Vector2.ZERO and Vector2i(moved.sign()) != s.facing:
				against += 1
	for i: int in steady.size():
		var s: Sample = steady[i]
		if not String(s.anim).begins_with("walk_"):
			not_walking += 1
		elif i > 0 and s.frame != steady[i - 1].frame:
			frame_changes += 1
	var span_t: float = steady[steady.size() - 1].t - steady[0].t
	var walk_fps: float = float(frame_changes) / span_t if span_t > 0.0 else 0.0
	var expected_fps: float = AnimatedCharacter.WALK_FPS * (MoveCommand.SPRINT_MULTIPLIER if sprint else 1.0)
	var spread: Vector2 = off_max - off_min
	var step_keys: Array = steps.keys()
	step_keys.sort()
	var hist: PackedStringArray = PackedStringArray()
	for k: int in step_keys:
		hist.append("%dpx x%d" % [k, steps[k]])
	print("motion_check: %-12s %3d frames (%d steady, %.2f px/frame), rounded dev %.3f px, unrounded dev %.4f px, steps [%s], sideways %.0f px, camera spread %s, facing-against %d, not-walking %d, walk cycle %.1f fps (expected %.1f)%s" % [
			label, all.size(), steady.size(), speed * dt, dev_r, dev_s, ", ".join(hist), perp_max - perp_min,
			spread, against, not_walking, walk_fps, expected_fps,
			", OBSTRUCTED %d frames" % obstructed if obstructed > 0 else ""])
	if obstructed > 0:
		print("motion_check: %s was obstructed (slid or stopped); its numbers are not a steady walk" % label)
		return
	if dev_r > MAX_ROUNDED_DEVIATION:
		_fail("%s: drawn position deviates %.3f px from even spacing" % [label, dev_r])
	if dev_s > MAX_SMOOTH_DEVIATION:
		_fail("%s: interpolated position deviates %.4f px" % [label, dev_s])
	if not_whole > 0:
		_fail("%s: %d frames off the pixel grid" % [label, not_whole])
	if perp_max - perp_min > 0.0:
		_fail("%s: sideways wobble" % label)
	if spread != Vector2.ZERO:
		_fail("%s: sprite moved against the camera by %s px" % [label, spread])
	if against > 0:
		_fail("%s: %d frames moved against the visual's facing" % [label, against])
	if not_walking > 0:
		_fail("%s: %d moving frames not walking" % [label, not_walking])
	if absf(walk_fps - expected_fps) > expected_fps * WALK_FPS_TOLERANCE:
		_fail("%s: walk cycle %.1f fps, expected %.1f" % [label, walk_fps, expected_fps])


## Turn timing at the start of leg `index`: frames from the visual turning to the drawn
## pixel first moving the new way (>= 0, under one tick of frames = in step).
func _analyze_turn(index: int, frames_per_tick: float) -> void:
	var turn: Array = TURNS[index]
	var phase: int = turn[0]
	var dir_i: Vector2i = turn[1]
	var first_index: int = -1
	for i: int in _samples.size():
		if _samples[i].phase == phase:
			first_index = i
			break
	if first_index <= 0:
		return
	var turn_at: int = -1
	var move_at: int = -1
	var already_facing: bool = _samples[first_index - 1].facing == dir_i
	for i: int in range(first_index, _samples.size()):
		var s: Sample = _samples[i]
		if turn_at < 0 and s.facing == dir_i:
			turn_at = i
		var moved: Vector2 = s.pos - _samples[i - 1].pos
		if move_at < 0 and moved != Vector2.ZERO and Vector2i(moved.sign()) == dir_i:
			move_at = i
		if turn_at >= 0 and move_at >= 0:
			break
	var label: String = Phase.keys()[phase]
	if turn_at < 0 or move_at < 0:
		_fail("%s: no turn (%d) or no move (%d)" % [label, turn_at, move_at])
		return
	var lead: int = move_at - turn_at
	print("motion_check: turn into %-12s %s: visual turned %d frame(s) before the drawn pixel moved (%.1f ms; one tick = %.1f frames)" % [
			label, "(no turn)" if already_facing else "", lead,
			(_samples[move_at].t - _samples[turn_at].t) * 1000.0, frames_per_tick])
	if not already_facing and (lead < 0 or float(lead) >= frames_per_tick):
		_fail("%s: turn not in step with the drawn position (lead %d frames)" % [label, lead])


## Stop: frames from the drawn pixel's last move to the visual idling.
func _analyze_stop(frames_per_tick: float) -> void:
	var first_index: int = -1
	for i: int in _samples.size():
		if _samples[i].phase == Phase.STAND:
			first_index = i
			break
	if first_index <= 0:
		_fail("no stand phase")
		return
	var last_move: int = -1
	var idle_at: int = -1
	for i: int in range(maxi(first_index - 40, 1), _samples.size()):
		if _samples[i].phase > Phase.STAND:
			break
		if _samples[i].pos != _samples[i - 1].pos:
			last_move = i
		if i >= first_index and idle_at < 0 and String(_samples[i].anim).begins_with("idle_"):
			idle_at = i
	if idle_at < 0 or last_move < 0:
		_fail("never idled after stopping, or no move before the stop")
		return
	var gap: int = idle_at - last_move
	print("motion_check: stop: idle %d frame(s) after the last drawn move (%.1f ms)" % [
			gap, (_samples[idle_at].t - _samples[last_move].t) * 1000.0])
	if gap < 0 or float(gap) > frames_per_tick + 1.0:
		_fail("idle not in step with the drawn stop (%d frames)" % gap)


func _finish() -> void:
	if _finished:
		return
	_finished = true
	_press([])
	var total: float = 0.0
	var dmin: float = INF
	var dmax: float = 0.0
	for d: float in _deltas:
		total += d
		dmin = minf(dmin, d)
		dmax = maxf(dmax, d)
	var fps: float = float(_deltas.size()) / total if total > 0.0 else 0.0
	print("motion_check: ---- report ----")
	print("motion_check: %.1f FPS over the walk (%d frames), frame delta %.2f..%.2f ms" % [
			fps, _deltas.size(), dmin * 1000.0, dmax * 1000.0])
	var frames_per_tick: float = fps / float(ClockState.TICKS_PER_SECOND)
	for i: int in LEGS.size():
		_analyze_leg(i)
	for i: int in TURNS.size():
		_analyze_turn(i, frames_per_tick)
	_analyze_stop(frames_per_tick)
	print("motion_check: gather: %d swings at %s, swing animations %s" % [_swings, _tree_tile, _swing_anims])
	if _swings > 0 and not _swing_anims.has("attack_up"):
		_fail("swing did not play attack_up toward the tree")
	print("motion_check: position_corrected %d, command_rejected %d" % [_corrections, _rejections.size()])
	for line: String in _rejections.slice(0, 10):
		print("  " + line)
	if _corrections > 0 or not _rejections.is_empty():
		_fail("corrections or rejections")
	print("motion_check: %s" % ("PASS" if _failures.is_empty() else "FAIL: " + "; ".join(_failures)))
	get_tree().quit(0 if _failures.is_empty() else 1)

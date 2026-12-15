extends Node
## Automated smoke test of the playable game (task 6b). Run windowed:
##   tools/godot.sh --path . res://src/game/dev/smoke_play.tscn
## Instances main.tscn and drives it only through input actions (Input.action_press /
## action_release), set on GameServer.pre_step before the player controller reads them
## (this node connects first): walk right 2 s, walk down 1 s, sprint left 2 s, then walk
## (BFS over Collision.is_tile_blocked) to the nearest tile below a live tree, face it
## and hold E until the tree is depleted; then walk to a tile right above another tree
## (sorting check). Records every position_corrected and command_rejected and prints
## counts, wood gained, stamina before/after the sprint and the average FPS. Screenshots
## (skipped when headless): docs/screenshots/task6b_start.png, task6b_tree.png,
## task6b_behind.png, each with a _3x copy.
## Exit code 0 when there were no corrections and no rejections and the tree was
## depleted, else 1.

const MAIN_SCENE: String = "res://main.tscn"
const SHOT_DIR: String = "res://docs/screenshots/"
const UPSCALE: int = 3
const TREES: Array[StringName] = [&"oak_tree", &"pine_tree"]
const ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down", &"sprint_dodge", &"interact"]
## Search radius for paths, in tiles.
const SEARCH_RADIUS: int = 40
const SETTLE_TICKS: int = 10
const GATHER_TIMEOUT_TICKS: int = 600
const TIMEOUT_MSEC: int = 120000
## Arrival tolerance on each axis: half a walking step.
const TOLERANCE: float = 1.6

enum Phase { SETTLE, SHOT_START, WALK_RIGHT, WALK_DOWN, SPRINT_LEFT, GO_TREE, FACE_TREE, GATHER,
		SETTLE_TREE, SHOT_TREE, GO_BEHIND, FACE_BEHIND, SETTLE_BEHIND, SHOT_BEHIND, DONE }

var _phase: Phase = Phase.SETTLE
var _phase_ticks: int = 0
var _path: Array[Vector2i] = []
var _path_index: int = 0
var _tree_tile: Vector2i = Vector2i(-1, -1)
var _tree_depleted: bool = false
var _wood_before: int = 0
var _wood_gained_events: int = 0
var _stamina_before_sprint: float = 0.0
var _stamina_after_sprint: float = 0.0
var _sprint_moved_ticks: int = 0
var _last_position: Vector2 = Vector2.ZERO
var _skip_frame_stat: bool = false
var _corrections: Array[String] = []
var _rejections: Array[String] = []
var _gather_swings: int = 0
var _failures: PackedStringArray = PackedStringArray()
var _shot_busy: bool = false
var _start_msec: int = 0
var _fps_frames: int = 0
var _fps_start_usec: int = 0
var _worst_frame_msec: float = 0.0
var _finished: bool = false


func _ready() -> void:
	# Connect before the game exists, so this runs before PlayerController on pre_step.
	GameServer.pre_step.connect(_on_pre_step)
	GameServer.position_corrected.connect(_on_position_corrected)
	GameServer.command_rejected.connect(_on_command_rejected)
	GameServer.node_depleted.connect(_on_node_depleted)
	GameServer.node_hit.connect(_on_node_hit)
	GameServer.items_gained.connect(_on_items_gained)
	var packed: PackedScene = load(MAIN_SCENE) as PackedScene
	add_child(packed.instantiate())
	_start_msec = Time.get_ticks_msec()
	print("smoke_play: start at %s, tick %d" % [_player().position, GameServer.state.tick])


func _process(delta: float) -> void:
	if _finished:
		return
	if _phase >= Phase.WALK_RIGHT:
		if _fps_frames == 0:
			_fps_start_usec = Time.get_ticks_usec()
		elif not _shot_busy and not _skip_frame_stat:
			_worst_frame_msec = maxf(_worst_frame_msec, delta * 1000.0)
		_skip_frame_stat = _shot_busy
		_fps_frames += 1
	if Time.get_ticks_msec() - _start_msec > TIMEOUT_MSEC:
		_fail("timeout in phase %s" % Phase.keys()[_phase])
		_finish()
		return
	match _phase:
		Phase.SHOT_START:
			_shoot("task6b_start", Phase.WALK_RIGHT)
		Phase.SHOT_TREE:
			_shoot("task6b_tree", Phase.GO_BEHIND)
		Phase.SHOT_BEHIND:
			_shoot("task6b_behind", Phase.DONE)
		Phase.DONE:
			_finish()


func _on_pre_step() -> void:
	_phase_ticks += 1
	var player: PlayerState = _player()
	match _phase:
		Phase.SETTLE:
			_press([])
			if _phase_ticks >= SETTLE_TICKS:
				_go(Phase.SHOT_START)
		Phase.WALK_RIGHT:
			_timed([&"move_right"], 40, Phase.WALK_DOWN)
		Phase.WALK_DOWN:
			_timed([&"move_down"], 20, Phase.SPRINT_LEFT)
		Phase.SPRINT_LEFT:
			if _phase_ticks == 1:
				_stamina_before_sprint = player.stamina
			elif player.position != _last_position:
				_sprint_moved_ticks += 1
			_last_position = player.position
			if _timed([&"move_left", &"sprint_dodge"], 40, Phase.GO_TREE):
				_stamina_after_sprint = player.stamina
				_wood_before = player.inventory.count_of(&"wood")
				if _plan(Vector2i.UP):
					_tree_tile = _path[_path.size() - 1] + Vector2i.UP
					print("smoke_play: nearest tree %s at %s, path %d tiles" % [
							GameServer.state.world.live_node_at(_tree_tile), _tree_tile, _path.size()])
				else:
					_fail("no reachable tree")
					_go(Phase.DONE)
		Phase.GO_TREE:
			if _follow(player):
				_go(Phase.FACE_TREE)
		Phase.FACE_TREE:
			_press([&"move_up"])
			if _phase_ticks > 3:
				_press([])
				var target: Dictionary = Interaction.target(GameServer.state, 1)
				if target["tile"] != _tree_tile:
					_fail("target %s is not the tree %s" % [target["tile"], _tree_tile])
					_go(Phase.DONE)
				else:
					_go(Phase.GATHER)
		Phase.GATHER:
			_press([&"interact"])
			if _tree_depleted:
				_press([])
				_go(Phase.SETTLE_TREE)
			elif _phase_ticks > GATHER_TIMEOUT_TICKS:
				_fail("tree not depleted after %d ticks" % GATHER_TIMEOUT_TICKS)
				_press([])
				_go(Phase.SETTLE_TREE)
		Phase.SETTLE_TREE:
			if _phase_ticks >= SETTLE_TICKS:
				_go(Phase.SHOT_TREE)
		Phase.GO_BEHIND:
			if _phase_ticks == 1:
				if not _plan(Vector2i.DOWN):
					print("smoke_play: no tree to stand behind; skipping the sorting shot")
					_go(Phase.DONE)
					return
			if _follow(player):
				_go(Phase.FACE_BEHIND)
		Phase.FACE_BEHIND:
			_press([&"move_down"])
			if _phase_ticks > 3:
				_press([])
				_go(Phase.SETTLE_BEHIND)
		Phase.SETTLE_BEHIND:
			if _phase_ticks >= SETTLE_TICKS:
				_go(Phase.SHOT_BEHIND)
		_:
			_press([])


## Holds `keys` for `ticks` steps; on the next call releases them, logs the position
## and moves on to `next` (returns true then).
func _timed(keys: Array, ticks: int, next: Phase) -> bool:
	if _phase_ticks <= ticks:
		_press(keys)
		return false
	_press([])
	print("smoke_play: after %s (%d ticks): position %s, stamina %.1f" % [Phase.keys()[_phase], ticks,
			_player().position, _player().stamina])
	_go(next)
	return true


func _go(phase: Phase) -> void:
	_phase = phase
	_phase_ticks = 0


func _player() -> PlayerState:
	return GameServer.state.players[1]


## Holds exactly the actions in `held`, releases the others.
func _press(held: Array) -> void:
	for action: StringName in ACTIONS:
		if held.has(action):
			Input.action_press(action)
		else:
			Input.action_release(action)


## Feet position standing in the middle of `tile` (box centred in the tile).
static func _stand_position(tile: Vector2i) -> Vector2:
	return Vector2(tile.x * WorldMap.TILE_SIZE + 8, tile.y * WorldMap.TILE_SIZE + 11)


## BFS from the player's tile to the nearest free tile `s` with a live tree on
## `s + tree_dir`. Fills _path (start tile first). False when none in SEARCH_RADIUS.
func _plan(tree_dir: Vector2i) -> bool:
	var state: GameState = GameServer.state
	var start: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(_player().position))
	var came_from: Dictionary[Vector2i, Vector2i] = {start: start}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	var goal: Vector2i = Vector2i(-1, -1)
	while head < queue.size():
		var tile: Vector2i = queue[head]
		head += 1
		if TREES.has(state.world.live_node_at(tile + tree_dir)):
			goal = tile
			break
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var next: Vector2i = tile + d
			if came_from.has(next) or (next - start).length() > SEARCH_RADIUS:
				continue
			if Collision.is_tile_blocked(state, next):
				continue
			came_from[next] = tile
			queue.append(next)
	if goal == Vector2i(-1, -1):
		return false
	_path = [goal]
	while _path[0] != start:
		_path.insert(0, came_from[_path[0]])
	_path_index = 0
	return true


## Steers along _path one axis at a time; true once the last tile is reached.
func _follow(player: PlayerState) -> bool:
	if _phase_ticks > _path.size() * 20 + 100:
		_fail("stuck following the path at %s (waypoint %d/%d)" % [player.position, _path_index, _path.size()])
		_press([])
		_go(Phase.DONE)
		return false
	while _path_index < _path.size():
		var delta: Vector2 = _stand_position(_path[_path_index]) - player.position
		if absf(delta.x) > TOLERANCE:
			_press([&"move_right" if delta.x > 0.0 else &"move_left"])
			return false
		if absf(delta.y) > TOLERANCE:
			_press([&"move_down" if delta.y > 0.0 else &"move_up"])
			return false
		_path_index += 1
	_press([])
	return true


func _shoot(file_name: String, next: Phase) -> void:
	if _shot_busy:
		return
	_shot_busy = true
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		var big: Image = img.duplicate() as Image
		big.resize(img.get_width() * UPSCALE, img.get_height() * UPSCALE, Image.INTERPOLATE_NEAREST)
		for pair: Array in [[img, SHOT_DIR + file_name + ".png"], [big, SHOT_DIR + file_name + "_%dx.png" % UPSCALE]]:
			var image: Image = pair[0]
			var path: String = pair[1]
			var err: Error = image.save_png(ProjectSettings.globalize_path(path))
			if err != OK:
				_fail("cannot save %s (%s)" % [path, error_string(err)])
			else:
				print("smoke_play: saved %s (%d x %d)" % [path, image.get_width(), image.get_height()])
	else:
		print("smoke_play: headless, skipped screenshot %s" % file_name)
	_shot_busy = false
	_go(next)


func _on_position_corrected(player_id: int, position: Vector2) -> void:
	_corrections.append("tick %d player %d -> %s (phase %s)" % [GameServer.state.tick, player_id, position,
			Phase.keys()[_phase]])


func _on_command_rejected(player_id: int, command: StringName, reason: String) -> void:
	_rejections.append("tick %d player %d %s: %s (phase %s)" % [GameServer.state.tick, player_id, command,
			reason, Phase.keys()[_phase]])


func _on_node_hit(_player_id: int, tile: Vector2i, _node_id: StringName, _hits_taken: int, _hits_needed: int) -> void:
	if tile == _tree_tile:
		_gather_swings += 1


func _on_node_depleted(tile: Vector2i, _node_id: StringName, _depleted_to: StringName) -> void:
	if tile == _tree_tile:
		_tree_depleted = true


func _on_items_gained(_player_id: int, items: Dictionary) -> void:
	_wood_gained_events += SerialUtil.to_int(items.get("wood"), 0)


func _fail(message: String) -> void:
	_failures.append(message)
	printerr("smoke_play: FAIL %s" % message)


func _finish() -> void:
	if _finished:
		return
	_finished = true
	_press([])
	var player: PlayerState = _player()
	var seconds: float = float(Time.get_ticks_usec() - _fps_start_usec) / 1000000.0
	var avg_fps: float = (_fps_frames - 1) / seconds if seconds > 0.0 and _fps_frames > 1 else 0.0
	print("smoke_play: ---- report ----")
	print("smoke_play: ticks %d, final position %s, facing %s" % [GameServer.state.tick, player.position, player.facing])
	print("smoke_play: position_corrected: %d" % _corrections.size())
	for line: String in _corrections.slice(0, 20):
		print("  " + line)
	print("smoke_play: command_rejected: %d" % _rejections.size())
	for line: String in _rejections.slice(0, 20):
		print("  " + line)
	print("smoke_play: stamina before sprint %.1f, after %.1f (moved on %d of 40 sprint ticks; expected cost %.1f)" % [
			_stamina_before_sprint, _stamina_after_sprint, _sprint_moved_ticks,
			_sprint_moved_ticks * SurvivalSystem.SPRINT_STAMINA_PER_SECOND / ClockState.TICKS_PER_SECOND])
	print("smoke_play: tree %s depleted: %s after %d swings; wood %d -> %d (items_gained wood: %d)" % [
			_tree_tile, _tree_depleted, _gather_swings, _wood_before, player.inventory.count_of(&"wood"),
			_wood_gained_events])
	print("smoke_play: average FPS %.1f over %d frames, worst frame %.1f ms (screenshot frames excluded)" % [
			avg_fps, _fps_frames, _worst_frame_msec])
	if not _tree_depleted and _failures.is_empty():
		_fail("tree not depleted")
	if not _corrections.is_empty():
		_fail("%d position corrections" % _corrections.size())
	if not _rejections.is_empty():
		_fail("%d rejected commands" % _rejections.size())
	print("smoke_play: %s" % ("PASS" if _failures.is_empty() else "FAIL: " + "; ".join(_failures)))
	get_tree().quit(0 if _failures.is_empty() else 1)

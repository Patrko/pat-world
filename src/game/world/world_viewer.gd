extends Node2D
## Dev tool (temporary): generates the WorldMap for a seed, draws it with a WorldView and
## lets you look around. Prints generation and build times.
##
##   tools/godot.sh --path . res://src/game/world/world_viewer.tscn -- --seed=42
##
## Keys: WASD / arrows pan, Z toggles 1x / 1/4x zoom.
## Options (after `--`):
##   --seed=N        world seed (default 1)
##   --bench         pan automatically for 3 s at 1x, then 3 s at 1/4x, print the
##                   average FPS of each, quit
##   --novsync       turn vsync off (to see the headroom above the refresh rate)
##   --shots=a,b     save screenshots and quit; names: spawn, coast, deep_coast, dirt,
##                   forest_rocky, overview (1/4x at spawn), hermit, smith, farmer, lair,
##                   tile_X_Y, base (see below)
##   --out=DIR       screenshot folder (default res://docs/screenshots)
##   --prefix=TEXT   screenshot file name prefix (default world_seed<N>_); spawn and base
##                   shots also get a 3x nearest upscale named <prefix><shot>_3x.png
##   --base          build the test base (below) without taking shots
##
## The `base` shot (or --base) first writes a small base into the state near spawn
## (viewer_base.gd: walled room with doors, floor and furniture, fenced farm plot with
## dry and wet soil and every crop stage, a green and a red placement ghost, player
## sprites for sorting checks), then builds; it also prints the time to redraw one
## placed and one removed wall.

const WorldViewScene: PackedScene = preload("res://src/game/world/world_view.tscn")
const ViewerBase := preload("res://src/game/world/viewer_base.gd")
const PLAYER_SHEET: String = "res://assets/placeholder/chars/player.png"
## Player sheet cell (chars/player.json) and the feet point in it (anchor + 1 row).
const PLAYER_CELL: Vector2i = Vector2i(16, 24)
const PLAYER_FEET: Vector2i = Vector2i(8, 24)

## Pan speed in screen pixels per second (world speed scales with the zoom).
const PAN_SPEED: float = 240.0
const ZOOM_OUT: float = 0.25
const BENCH_WARMUP: float = 1.0
const BENCH_SECONDS: float = 3.0
## Size of the 1x view in tiles (480 x 270 px, rounded up).
const VIEW_TILES: Vector2i = Vector2i(30, 17)

var _state: GameState = null
var _map: WorldMap = null
var _view: WorldView = null
## Top-left room tile of the test base (when built).
var _base_origin: Vector2i = Vector2i(-1, -1)
var _camera: Camera2D = null
## Camera centre before rounding to whole pixels.
var _cam_pos: Vector2 = Vector2.ZERO
var _zoomed_out: bool = false
## Automated panning direction while benchmarking (zero otherwise).
var _auto_dir: Vector2 = Vector2.ZERO
var _args: Dictionary[String, String] = {}


func _ready() -> void:
	_args = _parse_args(OS.get_cmdline_user_args())
	if _args.has("novsync"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var world_seed: int = int(_args.get("seed", "1"))
	var start: int = Time.get_ticks_msec()
	_state = GameState.create(world_seed)
	_map = _state.world.map
	var gen_msec: int = Time.get_ticks_msec() - start
	var with_base: bool = _args.has("base") or _args.get("shots", "").split(",").has("base")
	if with_base:
		_base_origin = ViewerBase.find_origin(_map)
		ViewerBase.setup(_state, _base_origin)
	_view = WorldViewScene.instantiate() as WorldView
	add_child(_view)
	_view.build_world(_state.world)
	print("WorldViewer: seed %d, %dx%d tiles, %d nodes; generated in %d ms, built in %.0f ms"
			% [world_seed, _map.width, _map.height, _map.nodes.size(), gen_msec, _view.build_msec])
	if with_base:
		_add_base_views()
	_camera = Camera2D.new()
	add_child(_camera)
	_camera.make_current()
	_move_camera_to(WorldMap.tile_to_world(_map.spawn_tile))
	if _args.has("shots"):
		_capture.call_deferred(world_seed)
	elif _args.has("bench"):
		_bench.call_deferred()


func _process(delta: float) -> void:
	var dir: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if _auto_dir != Vector2.ZERO:
		dir = _auto_dir
	if dir != Vector2.ZERO:
		_move_camera_to(_cam_pos + dir * PAN_SPEED / _camera.zoom.x * delta)


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_Z:
		_set_zoomed_out(not _zoomed_out)


func _set_zoomed_out(value: bool) -> void:
	_zoomed_out = value
	_camera.zoom = Vector2.ONE * (ZOOM_OUT if value else 1.0)


## Centres the camera on `p`, snapped to whole pixels.
func _move_camera_to(p: Vector2) -> void:
	_cam_pos = p
	_camera.position = p.round()


# --- Test base ---------------------------------------------------------------------

## Ghosts and player sprites of the test base, and the one-structure redraw timing.
func _add_base_views() -> void:
	var green: PlacementGhost = PlacementGhost.new()
	_view.add_child(green)
	green.update_for(_state, 1, _base_origin + ViewerBase.GREEN_GHOST)
	var red: PlacementGhost = PlacementGhost.new()
	_view.add_child(red)
	red.update_for(_state, 2, _base_origin + ViewerBase.RED_GHOST)
	print("WorldViewer: base at %s; green ghost valid=%s, red ghost valid=%s (%s)"
			% [_base_origin, green.valid, red.valid, red.reason])
	var feet: Array[Vector2i] = [ViewerBase.PLAYER_1_FEET, ViewerBase.PLAYER_2_FEET]
	feet.append_array(ViewerBase.EXTRA_FEET)
	var texture: Texture2D = load(PLAYER_SHEET) as Texture2D
	for f: Vector2i in feet:
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture = texture
		sprite.centered = false
		sprite.region_enabled = true
		sprite.region_rect = Rect2(Vector2.ZERO, Vector2(PLAYER_CELL))
		sprite.position = ViewerBase.feet_position(_base_origin, f)
		sprite.offset = -Vector2(PLAYER_FEET)
		_view.entities_root.add_child(sprite)
	_time_one_structure()


## Places then removes one wall next to the room (state written by hand, then the
## event), printing the redraw time of each; the terrain layers must not be rebuilt.
func _time_one_structure() -> void:
	var world: WorldState = _state.world
	var tile: Vector2i = _base_origin + Vector2i(-1, 0)
	if world.structures.has(tile) or not world.node_id_at(tile).is_empty():
		return
	var builds: int = _view.build_count
	world.structures[tile] = WorldState.make_structure_entry(&"wall")
	var start: int = Time.get_ticks_usec()
	_view.apply_event(GameEvent.new(&"structure_placed", {"tile": tile, "id": &"wall"}, 1))
	var placed_usec: int = Time.get_ticks_usec() - start
	world.structures.erase(tile)
	start = Time.get_ticks_usec()
	_view.apply_event(GameEvent.new(&"structure_removed", {"tile": tile, "id": &"wall"}, 1))
	var removed_usec: int = Time.get_ticks_usec() - start
	print("WorldViewer: one wall placed redrawn in %.2f ms, removed in %.2f ms; layer rebuilds: %d"
			% [placed_usec / 1000.0, removed_usec / 1000.0, _view.build_count - builds])


# --- Benchmark ---------------------------------------------------------------------

func _bench() -> void:
	for zoomed_out: bool in [false, true]:
		_set_zoomed_out(zoomed_out)
		_move_camera_to(WorldMap.tile_to_world(_map.spawn_tile) - Vector2(1200, 600))
		_auto_dir = Vector2(2.0, 1.0).normalized()
		await get_tree().create_timer(BENCH_WARMUP).timeout
		var frames: int = 0
		var worst_usec: int = 0
		var start: int = Time.get_ticks_usec()
		var last: int = start
		while Time.get_ticks_usec() - start < int(BENCH_SECONDS * 1000000.0):
			await get_tree().process_frame
			var now: int = Time.get_ticks_usec()
			worst_usec = maxi(worst_usec, now - last)
			last = now
			frames += 1
		var elapsed: float = float(last - start) / 1000000.0
		print("WorldViewer bench: zoom %s, panned %.0f s: %d frames, average %.1f FPS, worst frame %.1f ms"
				% ["1/4x" if zoomed_out else "1x", elapsed, frames, float(frames) / elapsed,
				float(worst_usec) / 1000.0])
	_auto_dir = Vector2.ZERO
	get_tree().quit()


# --- Screenshots -------------------------------------------------------------------

func _capture(world_seed: int) -> void:
	var out_dir: String = _args.get("out", "res://docs/screenshots")
	var prefix: String = _args.get("prefix", "world_seed%d_" % world_seed)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	for shot: String in _args.get("shots", "").split(",", false):
		var center: Vector2 = _shot_center(shot)
		if center.x < 0.0:
			print("WorldViewer: no spot found for shot %s" % shot)
			continue
		_set_zoomed_out(shot == "overview")
		_move_camera_to(center)
		for i: int in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image: Image = get_viewport().get_texture().get_image()
		var path: String = out_dir.path_join("%s%s.png" % [prefix, shot])
		_save(image, path)
		if shot == "spawn" or shot == "base":
			var big: Image = image.duplicate() as Image
			big.resize(image.get_width() * 3, image.get_height() * 3, Image.INTERPOLATE_NEAREST)
			_save(big, out_dir.path_join("%s%s_3x.png" % [prefix, shot]))
	get_tree().quit()


func _save(image: Image, path: String) -> void:
	var err: Error = image.save_png(path)
	if err != OK:
		push_error("WorldViewer: cannot save %s (%s)" % [path, error_string(err)])
	else:
		print("WorldViewer: saved %s (%dx%d), camera at %s" % [path, image.get_width(), image.get_height(),
				_camera.position])


## Camera centre for a named shot; (-1, -1) when the map has no such spot.
func _shot_center(shot: String) -> Vector2:
	match shot:
		"spawn", "overview":
			return WorldMap.tile_to_world(_map.spawn_tile)
		"base":
			if _base_origin.x >= 0:
				return (Vector2(_base_origin) + Vector2(8.0, 3.0)) * WorldMap.TILE_SIZE
		"hermit", "smith", "farmer", "ranger", "alchemist", "fisher":
			if _map.dwellings.has(StringName(shot)):
				return WorldGen.rect_center(_map.dwellings[StringName(shot)]).round() * WorldMap.TILE_SIZE
		"lair", "ice_cave", "dragon_nest":
			if _map.lairs.has(StringName(shot)):
				return WorldGen.rect_center(_map.lairs[StringName(shot)]).round() * WorldMap.TILE_SIZE
		"coast", "deep_coast", "dirt", "forest_rocky":
			var tile: Vector2i = _find_view(shot)
			if tile.x >= 0:
				return Vector2(tile * WorldMap.TILE_SIZE) + Vector2(0.0, WorldMap.TILE_SIZE * 0.5)
	var parts: PackedStringArray = shot.split("_")
	if parts.size() == 3 and parts[0] == "tile" and parts[1].is_valid_int() and parts[2].is_valid_int():
		return WorldMap.tile_to_world(Vector2i(int(parts[1]), int(parts[2])))
	return Vector2(-1.0, -1.0)


## The view (centre tile) nearest to spawn that shows the wanted mix: "coast" = sea
## (water connected to the map edge), sand and grass; "deep_coast" = the same with deep
## water; "dirt" = grassland with dirt patches, some touching forest; "forest_rocky" =
## forest and rocky hills that touch, with trees. (-1, -1) when none qualifies.
func _find_view(kind: String) -> Vector2i:
	var w: int = _map.width
	var h: int = _map.height
	var sea: PackedByteArray = _sea_mask()
	# Summed-area tables ((w + 1) x (h + 1)) of per-tile counts, one per feature.
	const WATER: int = 0
	const SAND: int = 1
	const GRASS: int = 2
	const FOREST: int = 3
	const ROCKY: int = 4
	const BORDER: int = 5 # forest tile with a rocky 4-neighbour
	const TREES: int = 6
	const DEEP: int = 7
	const DIRT: int = 8
	const DIRT_FOREST: int = 9 # dirt tile with a forest 4-neighbour
	const FEATURES: int = 10
	# One flat table: entry k of corner (x, y) is at ((y * sw) + x) * FEATURES + k.
	var sw: int = w + 1
	var sat: PackedInt32Array = PackedInt32Array()
	sat.resize(sw * (h + 1) * FEATURES)
	var row_sums: PackedInt32Array = PackedInt32Array()
	row_sums.resize(FEATURES)
	var hits: PackedInt32Array = PackedInt32Array()
	hits.resize(FEATURES)
	for y: int in h:
		row_sums.fill(0)
		for x: int in w:
			var tile: Vector2i = Vector2i(x, y)
			var t: int = _map.terrain_at(tile)
			hits.fill(0)
			hits[WATER] = sea[y * w + x]
			hits[SAND] = 1 if t == Terrain.SAND else 0
			hits[GRASS] = 1 if Terrain.is_grassland(t) else 0
			hits[FOREST] = 1 if t == Terrain.FOREST else 0
			hits[ROCKY] = 1 if t == Terrain.ROCKY else 0
			if t == Terrain.FOREST:
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if _map.terrain_at(tile + d) == Terrain.ROCKY:
						hits[BORDER] = 1
			hits[TREES] = 1 if NodeTypes.is_tree(_map.node_at(tile)) else 0
			hits[DEEP] = 1 if t == Terrain.WATER_DEEP else 0
			hits[DIRT] = 1 if t == Terrain.DIRT else 0
			if t == Terrain.DIRT:
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if _map.terrain_at(tile + d) == Terrain.FOREST:
						hits[DIRT_FOREST] = 1
			var below: int = ((y + 1) * sw + x + 1) * FEATURES
			var above: int = (y * sw + x + 1) * FEATURES
			for k: int in FEATURES:
				row_sums[k] += hits[k]
				sat[below + k] = sat[above + k] + row_sums[k]
	var area: float = float(VIEW_TILES.x * VIEW_TILES.y)
	var best: Vector2i = Vector2i(-1, -1)
	var best_d2: int = 1 << 30
	var half: Vector2i = Vector2i(VIEW_TILES.x >> 1, VIEW_TILES.y >> 1)
	var f: Array[float] = []
	f.resize(FEATURES)
	for cy: int in range(half.y, h - half.y, 2):
		for cx: int in range(half.x, w - half.x, 2):
			var x0: int = cx - half.x
			var y0: int = cy - half.y
			var x1: int = x0 + VIEW_TILES.x
			var y1: int = y0 + VIEW_TILES.y
			var a: int = (y1 * sw + x1) * FEATURES
			var b: int = (y0 * sw + x1) * FEATURES
			var c: int = (y1 * sw + x0) * FEATURES
			var d: int = (y0 * sw + x0) * FEATURES
			for k: int in FEATURES:
				f[k] = float(sat[a + k] - sat[b + k] - sat[c + k] + sat[d + k])
			var ok: bool = false
			if kind == "coast":
				ok = f[WATER] >= 0.25 * area and f[WATER] <= 0.55 * area and f[SAND] >= 0.1 * area \
						and f[GRASS] >= 0.1 * area
			elif kind == "deep_coast":
				ok = f[WATER] >= 0.3 * area and f[WATER] <= 0.6 * area and f[DEEP] >= 0.2 * area \
						and f[SAND] >= 0.06 * area and f[GRASS] >= 0.06 * area
			elif kind == "dirt":
				ok = f[DIRT] >= 0.1 * area and f[GRASS] >= 0.4 * area and f[DIRT_FOREST] >= 4.0
			else:
				ok = f[FOREST] >= 0.2 * area and f[ROCKY] >= 0.2 * area and f[BORDER] >= 8.0 \
						and f[TREES] >= 15.0
			if not ok:
				continue
			var d2: int = (Vector2i(cx, cy) - _map.spawn_tile).length_squared()
			if d2 < best_d2:
				best_d2 = d2
				best = Vector2i(cx, cy)
	return best


## 1 per water tile 4-connected to the map edge, row-major.
func _sea_mask() -> PackedByteArray:
	var w: int = _map.width
	var h: int = _map.height
	var sea: PackedByteArray = PackedByteArray()
	sea.resize(w * h)
	var queue: Array[Vector2i] = []
	for x: int in w:
		queue.append(Vector2i(x, 0))
		queue.append(Vector2i(x, h - 1))
	for y: int in h:
		queue.append(Vector2i(0, y))
		queue.append(Vector2i(w - 1, y))
	var head: int = 0
	while head < queue.size():
		var t: Vector2i = queue[head]
		head += 1
		if not _map.in_bounds(t) or sea[t.y * w + t.x] == 1 or not Terrain.is_water(_map.terrain_at(t)):
			continue
		sea[t.y * w + t.x] = 1
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			queue.append(t + d)
	return sea


## "--key=value" -> {key: value}; "--flag" -> {flag: ""}.
static func _parse_args(args: PackedStringArray) -> Dictionary[String, String]:
	var out: Dictionary[String, String] = {}
	for arg: String in args:
		if not arg.begins_with("--"):
			continue
		var body: String = arg.substr(2)
		var eq: int = body.find("=")
		if eq < 0:
			out[body] = ""
		else:
			out[body.substr(0, eq)] = body.substr(eq + 1)
	return out

extends Node
## Dev scene for task 7b (light sources): writes the world viewer's test base
## (viewer_base.gd: torches, furnace, campfire) into GameServer.state near spawn, puts
## player 1 right beside the campfire, sets the clock to `clock_time`, then instances
## main.tscn. Dev only: views never write state like this.
##   light_night.tscn (23:00), light_dusk.tscn (20:30): screenshot targets, e.g.
##     tools/godot.sh --path . -s tools/capture_scene.gd -- --scene=res://src/game/dev/light_night.tscn --out=docs/screenshots/task7b_night_base.png --delay=0.5
##   light_bench.tscn (`bench`): also places BENCH_COUNT campfires/torches in a grid on
##   screen around the player, then prints the average FPS over MEASURE_SECONDS with
##   vsync on (as shipped) and off (headroom) and quits. Run windowed:
##     tools/godot.sh --path . res://src/game/dev/light_bench.tscn

const ViewerBase := preload("res://src/game/world/viewer_base.gd")
const MAIN_SCENE: String = "res://main.tscn"
## Player 1 feet, px from the base origin tile: on the tile right of the campfire (4, 7).
const PLAYER_FEET: Vector2i = Vector2i(5 * 16 + 6, 7 * 16 + 12)
const BENCH_COUNT: int = 30
const BENCH_COLUMNS: int = 6
## Grid spacing of the bench lights, tiles.
const BENCH_STEP: Vector2i = Vector2i(4, 3)
const WARMUP_SECONDS: float = 1.0
const MEASURE_SECONDS: float = 5.0

## "HH:MM", 24 h.
@export var clock_time: String = "23:00"
@export var bench: bool = false


func _ready() -> void:
	var state: GameState = GameServer.state
	if state == null or state.world.map == null:
		push_error("light_preview: no game running")
		return
	var origin: Vector2i = ViewerBase.find_origin(state.world.map)
	ViewerBase.setup(state, origin)
	state.players.erase(2)
	var player: PlayerState = state.players[1]
	player.position = ViewerBase.feet_position(origin, PLAYER_FEET)
	player.facing = Vector2i.LEFT
	player.inventory.set_slot(0, ItemStack.new(&"torch", 3))
	var parts: PackedStringArray = clock_time.split(":")
	var minute: int = parts[1].to_int() if parts.size() > 1 else 0
	state.clock.tick_in_day = ClockState.ticks_at(parts[0].to_int(), minute)
	if bench:
		_place_bench_lights(state, WorldMap.world_to_tile(player.position))
	var packed: PackedScene = load(MAIN_SCENE) as PackedScene
	add_child(packed.instantiate())
	if bench:
		_run_bench.call_deferred()


## BENCH_COUNT lights in a grid centred on `center`, alternating campfire and torch.
func _place_bench_lights(state: GameState, center: Vector2i) -> void:
	var rows: int = ceili(float(BENCH_COUNT) / BENCH_COLUMNS)
	var top_left: Vector2i = center - Vector2i((BENCH_COLUMNS - 1) * BENCH_STEP.x / 2, (rows - 1) * BENCH_STEP.y / 2)
	for i: int in range(BENCH_COUNT):
		var tile: Vector2i = top_left + Vector2i(i % BENCH_COLUMNS * BENCH_STEP.x, i / BENCH_COLUMNS * BENCH_STEP.y)
		if not state.world.node_id_at(tile).is_empty():
			state.world.remove_node(tile)
		state.world.structures[tile] = WorldState.make_structure_entry(&"campfire" if i % 2 == 0 else &"torch")


func _run_bench() -> void:
	var lights: int = 0
	var layer: LightLayer = get_tree().root.find_child("LightLayer", true, false) as LightLayer
	if layer != null:
		lights = layer.light_count()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	var on: float = await _measure()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var off: float = await _measure()
	print("light_bench: %d lights (%d placed in the grid), darkness %.2f: average FPS vsync on %.1f, vsync off %.1f"
			% [lights, BENCH_COUNT, LightLayer.darkness_at(float(GameServer.state.clock.tick_in_day)), on, off])
	get_tree().quit(0)


func _measure() -> float:
	await get_tree().create_timer(WARMUP_SECONDS).timeout
	var frames: int = 0
	var start: int = Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < int(MEASURE_SECONDS * 1000000.0):
		await get_tree().process_frame
		frames += 1
	return frames / (float(Time.get_ticks_usec() - start) / 1000000.0)

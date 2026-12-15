extends SceneTree
## Frame-rate check for AnimatedCharacter (task 8a): 100 characters of every sheet on
## screen, walking and turning, a few flashing and attacking every second, each in an
## InterpolatedBody fed at 20 Hz. Prints the average FPS over MEASURE_SECONDS with vsync
## on (as shipped), then with vsync off (headroom).
##
## Usage (needs a real window; do NOT pass --headless):
##   tools/godot.sh --path . -s tools/anim_bench.gd

const COUNT: int = 100
const COLUMNS: int = 10
const WARMUP_SECONDS: float = 1.0
const MEASURE_SECONDS: float = 5.0
const SHEETS: Array[StringName] = [
	&"player", &"hermit", &"smith", &"farmer", &"trader",
	&"slime", &"wolf", &"skeleton", &"goblin", &"cave_bat", &"forest_troll",
]
const DIRS: Array[Vector2i] = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]
const TICK_SECONDS: float = 1.0 / ClockState.TICKS_PER_SECOND

var _bodies: Array[InterpolatedBody] = []
var _chars: Array[AnimatedCharacter] = []
var _homes: Array[Vector2] = []
var _tick: int = 0
var _acc: float = 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene: PackedScene = load("res://src/game/anim/animated_character.tscn") as PackedScene
	var world: Node2D = Node2D.new()
	root.add_child(world)
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.35, 0.6, 0.26)
	bg.size = Vector2(480, 270)
	world.add_child(bg)
	for i: int in range(COUNT):
		var body: InterpolatedBody = InterpolatedBody.new()
		var home: Vector2 = Vector2(28 + (i % COLUMNS) * 46, 34 + floori(float(i) / COLUMNS) * 25)
		world.add_child(body)
		body.push_position(home, 0)
		var c: AnimatedCharacter = scene.instantiate() as AnimatedCharacter
		c.setup(SHEETS[i % SHEETS.size()])
		body.add_child(c)
		c.set_moving(true, 1.0 + 0.6 * float(i % 2))
		_bodies.append(body)
		_chars.append(c)
		_homes.append(home)
	process_frame.connect(_on_frame)
	await create_timer(WARMUP_SECONDS).timeout
	var vsync_fps: float = await _measure()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await create_timer(WARMUP_SECONDS).timeout
	var free_fps: float = await _measure()
	print("anim_bench: %d AnimatedCharacters, window %s, average FPS vsync on: %.1f, vsync off: %.1f (%.2f ms/frame)"
			% [COUNT, DisplayServer.window_get_size(), vsync_fps, free_fps, 1000.0 / free_fps])
	quit(0)


## Average frames per second over MEASURE_SECONDS of real time.
func _measure() -> float:
	var frames_start: int = Engine.get_process_frames()
	var usec_start: int = Time.get_ticks_usec()
	await create_timer(MEASURE_SECONDS).timeout
	var frames: int = Engine.get_process_frames() - frames_start
	var seconds: float = float(Time.get_ticks_usec() - usec_start) / 1000000.0
	return float(frames) / seconds


## 20 Hz feed: each body walks a small back-and-forth path; every second some characters
## turn, flash or attack.
func _on_frame() -> void:
	_acc += maxf(0.0, root.get_process_delta_time())
	while _acc >= TICK_SECONDS:
		_acc -= TICK_SECONDS
		_tick += 1
		for i: int in range(COUNT):
			var phase: float = float((_tick + i * 3) % 40) / 40.0
			var offset: float = 8.0 * (1.0 - absf(phase * 2.0 - 1.0))
			_bodies[i].push_position(_homes[i] + Vector2(offset, 0.0), _tick)
		if _tick % ClockState.TICKS_PER_SECOND == 0:
			for i: int in range(COUNT):
				var c: AnimatedCharacter = _chars[i]
				c.set_facing(DIRS[(i + floori(float(_tick) / ClockState.TICKS_PER_SECOND)) % DIRS.size()])
				if i % 5 == 0:
					c.flash()
				if i % 7 == 0:
					for action: StringName in [&"attack", &"attack_a", &"talk"]:
						if c.has_action(action):
							c.play_action(action, 0.3)
							break

extends Node2D
## Dev tool (task 8a): every character sheet on a 480x270 grass screen, each cycling
## idle -> walk down/left/right/up -> attack after a wind-up hold -> hurt with a flash
## (NPCs talk instead), plus a player in an InterpolatedBody walking a square on
## positions pushed at 20 Hz. A dark line under each character marks its feet point
## (the node origin): the lowest sprite row should sit on it.
##
## Characters start at different steps of their cycle so one screenshot shows several
## states; the small label under each name is the animation playing now.

const CHARACTER_SCENE: PackedScene = preload("res://src/game/anim/animated_character.tscn")
const TERRAIN_PNG: String = "res://assets/placeholder/terrain/terrain.png"
const TERRAIN_JSON: String = "res://assets/placeholder/terrain/terrain.json"
const GRASS_TILES: Array[String] = ["grass_0", "grass_1", "grass_2"]
const TILE: int = 16
const SCREEN: Vector2i = Vector2i(480, 270)

## [sheet id, feet point] in screen pixels.
const LAYOUT: Array[Array] = [
	[&"player", Vector2i(32, 64)], [&"hermit", Vector2i(80, 64)], [&"smith", Vector2i(128, 64)],
	[&"farmer", Vector2i(176, 64)], [&"trader", Vector2i(224, 64)],
	[&"skeleton", Vector2i(272, 64)], [&"goblin", Vector2i(320, 64)],
	[&"slime", Vector2i(32, 144)], [&"wolf", Vector2i(80, 144)], [&"cave_bat", Vector2i(128, 144)],
	[&"forest_troll", Vector2i(192, 152)],
]
const IDLE_SECONDS: float = 1.2
const WALK_SECONDS: float = 1.0
const WINDUP_SECONDS: float = 0.4
const STRIKE_SECONDS: float = 0.3
const HURT_SECONDS: float = 0.4
const TALK_SECONDS: float = 1.0
const PAUSE_SECONDS: float = 0.4
const WALK_DIRS: Array[Vector2i] = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]
## Each character starts this much further into its cycle than the one before.
const STAGGER_SECONDS: float = 0.71
const ATTACK_ACTIONS: Array[StringName] = [&"attack", &"attack_a", &"attack_b"]

## Square walk: corners (feet points), walking speed (MoveCommand.WALK_SPEED).
const SQUARE: Array[Vector2] = [
	Vector2(376.0, 64.0), Vector2(440.0, 64.0), Vector2(440.0, 128.0), Vector2(376.0, 128.0),
]
const SQUARE_SPEED: float = 64.0
const TICK_SECONDS: float = 1.0 / ClockState.TICKS_PER_SECOND

const MARKER_COLOR: Color = Color(0.08, 0.1, 0.06, 0.55)
const PATH_COLOR: Color = Color(0.08, 0.1, 0.06, 0.25)


## One character on its scripted cycle.
class Actor:
	extends RefCounted
	var character: AnimatedCharacter = null
	var state_label: Label = null
	## Steps: [kind, seconds, arg]; kind = &"idle", &"walk" (arg dir), &"windup" (arg
	## action), &"talk", &"hurt", &"pause".
	var steps: Array[Array] = []
	var index: int = 0
	var time_left: float = 0.0
	var cycle: int = 0


var _grass: Texture2D = null
var _grass_regions: Array[Rect2] = []
var _actors: Array[Actor] = []
var _walker: InterpolatedBody = null
var _walker_char: AnimatedCharacter = null
var _walk_tick: int = 0
var _walk_acc: float = 0.0


func _ready() -> void:
	_load_grass()
	for i: int in range(LAYOUT.size()):
		var id: StringName = LAYOUT[i][0]
		var feet: Vector2i = LAYOUT[i][1]
		_add_actor(id, feet, i)
	_add_walker()
	var title: Label = _label("idle > walk D L R U > wind-up 0.4 s > attack > hurt + flash",
			Vector2(4.0, 256.0), 472.0)
	title.theme_type_variation = &"LabelMuted"
	queue_redraw()


func _process(delta: float) -> void:
	for actor: Actor in _actors:
		_run_actor(actor, delta)
		actor.state_label.text = _short_state(actor.character)
	_walk_acc += delta
	while _walk_acc >= TICK_SECONDS:
		_walk_acc -= TICK_SECONDS
		_walk_tick += 1
		_push_walker()


func _draw() -> void:
	if _grass != null and not _grass_regions.is_empty():
		for ty: int in range(ceili(float(SCREEN.y) / TILE)):
			for tx: int in range(ceili(float(SCREEN.x) / TILE)):
				# Fixed pattern (not randomness): mostly variant 0, sometimes 1 or 2.
				var h: int = (tx * 374761393 + ty * 668265263) & 0x7fffffff
				h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
				h = (h ^ (h >> 16)) % 9
				var region: Rect2 = _grass_regions[h if h < _grass_regions.size() else 0]
				draw_texture_rect_region(_grass, Rect2(tx * TILE, ty * TILE, TILE, TILE), region)
	for entry: Array in LAYOUT:
		var feet: Vector2i = entry[1]
		var half: int = 16 if entry[0] == &"forest_troll" else 9
		draw_rect(Rect2(feet.x - half, feet.y, half * 2 + 1, 1), MARKER_COLOR)
	for i: int in range(SQUARE.size()):
		var a: Vector2 = SQUARE[i]
		var b: Vector2 = SQUARE[(i + 1) % SQUARE.size()]
		draw_rect(Rect2(minf(a.x, b.x), minf(a.y, b.y), absf(b.x - a.x) + 1.0, absf(b.y - a.y) + 1.0),
				PATH_COLOR, false)


## Advances `actor`'s script by `delta` seconds, entering every step it reaches.
func _run_actor(actor: Actor, delta: float) -> void:
	actor.time_left -= delta
	while actor.time_left <= 0.0:
		actor.index += 1
		if actor.index >= actor.steps.size():
			actor.index = 0
			actor.cycle += 1
		_enter_step(actor)


func _add_actor(id: StringName, feet: Vector2i, order: int) -> void:
	var character: AnimatedCharacter = CHARACTER_SCENE.instantiate() as AnimatedCharacter
	if not character.setup(id):
		character.free()
		return
	character.position = Vector2(feet)
	add_child(character)
	var actor: Actor = Actor.new()
	actor.character = character
	actor.steps = _steps_for(character)
	var name_label: Label = _label(String(id).replace("_", " "), Vector2(feet.x - 32, feet.y + 3), 64.0)
	name_label.theme_type_variation = &"LabelOutlined"
	actor.state_label = _label("", Vector2(feet.x - 32, feet.y + 12), 64.0)
	actor.state_label.theme_type_variation = &"LabelMuted"
	# Attacks of different characters face different ways.
	actor.cycle = order
	_enter_step(actor)
	# Spread the characters over their cycles: skip ahead a different time each, in
	# small steps so the characters' state ends up as if they had been running.
	var skip: float = STAGGER_SECONDS * order
	while skip > 0.0:
		var dt: float = minf(skip, 0.05)
		_run_actor(actor, dt)
		actor.character._advance(dt, Engine.get_process_frames())
		skip -= dt
	_actors.append(actor)


func _steps_for(character: AnimatedCharacter) -> Array[Array]:
	var steps: Array[Array] = [[&"idle", IDLE_SECONDS, null]]
	for dir: Vector2i in WALK_DIRS:
		steps.append([&"walk", WALK_SECONDS, dir])
	for action: StringName in ATTACK_ACTIONS:
		if character.has_action(action):
			steps.append([&"windup", WINDUP_SECONDS + STRIKE_SECONDS, action])
			steps.append([&"pause", PAUSE_SECONDS, null])
	if character.has_action(&"talk"):
		steps.append([&"talk", TALK_SECONDS, null])
	if character.has_action(&"hurt"):
		steps.append([&"hurt", HURT_SECONDS, null])
		steps.append([&"pause", PAUSE_SECONDS, null])
	return steps


func _enter_step(actor: Actor) -> void:
	var step: Array = actor.steps[actor.index]
	var kind: StringName = step[0]
	actor.time_left += step[1]
	var c: AnimatedCharacter = actor.character
	# Attacks, talking and hurt rotate through the directions from cycle to cycle.
	var action_dir: Vector2i = WALK_DIRS[actor.cycle % WALK_DIRS.size()]
	match kind:
		&"idle":
			c.set_facing(Vector2i.DOWN)
			c.set_moving(false)
		&"walk":
			var dir: Vector2i = step[2]
			c.set_facing(dir)
			c.set_moving(true)
		&"windup":
			var action: StringName = step[2]
			c.set_moving(false)
			c.set_facing(action_dir)
			c.hold_windup(WINDUP_SECONDS, action, STRIKE_SECONDS)
		&"talk":
			c.set_moving(false)
			c.set_facing(action_dir)
			c.play_action(&"talk", TALK_SECONDS)
		&"hurt":
			c.set_moving(false)
			c.play_action(&"hurt", HURT_SECONDS)
			c.flash()
		&"pause":
			c.set_moving(false)


func _add_walker() -> void:
	_walker = InterpolatedBody.new()
	add_child(_walker)
	_walker_char = CHARACTER_SCENE.instantiate() as AnimatedCharacter
	_walker_char.setup(&"player")
	_walker.add_child(_walker_char)
	_walker.push_position(_square_point(0), 0)
	_walker_char.set_moving(true)
	_label("20 Hz, interpolated", Vector2(SQUARE[0].x - 12.0, SQUARE[2].y + 3.0), 88.0) \
			.theme_type_variation = &"LabelMuted"


## Feet point after `tick` ticks along the square, and the facing of that side.
func _square_point(tick: int) -> Vector2:
	var side: float = SQUARE[0].distance_to(SQUARE[1])
	var dist: float = fmod(SQUARE_SPEED * TICK_SECONDS * tick, side * SQUARE.size())
	var i: int = int(dist / side)
	var a: Vector2 = SQUARE[i]
	var b: Vector2 = SQUARE[(i + 1) % SQUARE.size()]
	return a.move_toward(b, dist - side * i)


func _push_walker() -> void:
	var before: Vector2 = _square_point(_walk_tick - 1)
	var now: Vector2 = _square_point(_walk_tick)
	var step: Vector2 = now - before
	_walker.push_position(now, _walk_tick)
	if not step.is_zero_approx():
		_walker_char.set_facing(Vector2i(signi(roundi(step.x)), signi(roundi(step.y))))


func _load_grass() -> void:
	_grass = load(TERRAIN_PNG) as Texture2D
	var json: JSON = load(TERRAIN_JSON) as JSON
	if _grass == null or json == null or not json.data is Dictionary:
		return
	var data: Dictionary = json.data
	var tiles: Dictionary = data.get("tiles", {})
	for key: String in GRASS_TILES:
		if tiles.has(key):
			var c: Array = tiles[key]
			_grass_regions.append(Rect2(int(c[0]) * TILE, int(c[1]) * TILE, TILE, TILE))


func _label(text: String, pos: Vector2, width: float) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.position = pos
	label.size = Vector2(width, 8.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


static func _short_state(c: AnimatedCharacter) -> String:
	var anim: String = String(c.current_animation())
	if c.is_winding_up():
		return "wind-up"
	return anim.replace("_down", " D").replace("_left", " L").replace("_right", " R").replace("_up", " U")

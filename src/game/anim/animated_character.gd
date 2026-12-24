class_name AnimatedCharacter
extends Node2D
## Animated view of one character sheet (assets/placeholder/chars/<id>.png + <id>.json).
## Pure view: it shows what state and events tell it and never changes game state or
## rule timing (wind-up, attack and hurt durations come from the caller).
##
## The node's origin is the character's feet point (PlayerState.position /
## EntityState.position): the sidecar `anchor` pixel is drawn just above and right of
## the origin (the origin is that pixel's bottom-left corner), so the lowest art row
## sits directly above the ground point, as WorldView's nodes do and as Collision's feet
## box does (bottom edge at position.y, exclusive). Move the node (or a parent
## InterpolatedBody) in whole pixels; the sprite is never rotated, scaled or flipped
## (left and right are their own sheet rows).
##
## Animations are named `<action>_<direction>` (walk_down, idle_left, ...) on sheets
## with direction rows and `<action>` on one-row sheets (slime, cave bat), which ignore
## facing. The loop animation is idle or the move action (walk, else move, else fly);
## a sheet without idle idles with its move action. Frames are picked here from time
## (the AnimatedSprite2D is never played), so speed changes and facing changes keep the
## cycle's phase.
##
## Usage: instantiate animated_character.tscn, call setup(id), add it to the tree, then
## drive it with set_facing / set_moving / play_action / hold_windup / stop_action /
## flash / set_faded.

## A one-shot action ended: it played out, or a newer action or setup() replaced it.
## Emitted once per started action.
signal action_finished(action: StringName)

## Idle loop speed (frames per second).
const IDLE_FPS: float = 2.0
## Walk loop speed at speed_scale 1 (walking, MoveCommand.WALK_SPEED). Sprinting passes
## speed_scale = MoveCommand.SPRINT_MULTIPLIER (1.6).
const WALK_FPS: float = 8.0
## Time hold_windup() gives the attack frames after the wind-up pose, unless told.
const WINDUP_STRIKE_SECONDS: float = 0.25
## Shortest one-shot action; shorter or zero durations last this long.
const MIN_ACTION_SECONDS: float = 0.001
## Default hit flash length, in rendered frames.
const FLASH_FRAMES: int = 2
const CALM_FLASH: float = 0.3

const CHARS_DIR: String = "res://assets/placeholder/chars/"
const FLASH_SHADER: Shader = preload("res://src/game/anim/flash.gdshader")
const IDLE_ACTION: StringName = &"idle"
## Move actions in order of preference.
const MOVE_ACTIONS: Array[StringName] = [&"walk", &"move", &"fly"]
## Actions that loop; every other action is a one-shot.
const LOOP_ACTIONS: Array[StringName] = [&"idle", &"walk", &"move", &"fly"]


## One built sheet, shared by every character using it (see load_sheet()).
class Sheet:
	extends RefCounted
	var id: StringName = &""
	var frames: SpriteFrames = null
	## Ground point in px from the cell's top-left (sidecar "anchor").
	var anchor: Vector2i = Vector2i.ZERO
	var cell: Vector2i = Vector2i.ZERO
	## Sidecar row names: "down", "left", "right", "up", or one "any" row.
	var rows: PackedStringArray = PackedStringArray()
	var directional: bool = false
	## action -> frames per row.
	var counts: Dictionary[StringName, int] = {}
	## action -> animation name per row (one entry on one-row sheets).
	var names: Dictionary[StringName, Array] = {}
	var idle_action: StringName = &""
	var move_action: StringName = &""
	## Pixels from the feet (origin) up to the top row of visible art of the first idle
	## frame on row 0; -1 = not measured yet (see art_height()).
	var art_height: int = -1
	## Visible art of that frame relative to the feet; measured with art_height.
	var art_rect: Rect2i = Rect2i()
	## The same per row, filled by row_art_rect().
	var row_rects: Dictionary[int, Rect2i] = {}

	func has_action(action: StringName) -> bool:
		return counts.has(action)

	## Animation name of `action` on `row` (row is ignored on one-row sheets).
	func anim_name(action: StringName, row: int) -> StringName:
		var per_row: Array = names[action]
		return per_row[row if directional else 0]


static var _cache: Dictionary[StringName, Sheet] = {}

## Sheet id given to setup(); &"" before.
var sheet_id: StringName = &""
## Idle loop speed of this character (frames per second); NPCs breathe slower.
var idle_fps: float = IDLE_FPS

var _sheet: Sheet = null
var _sprite: AnimatedSprite2D = null
var _facing: Vector2i = Vector2i.DOWN
var _row: int = 0
var _moving: bool = false
var _speed_scale: float = 1.0
var _loop_action: StringName = &""
## Position in the loop animation, in frames (fractional).
var _loop_phase: float = 0.0
## Current one-shot action; &"" = none (looping).
var _action: StringName = &""
var _action_elapsed: float = 0.0
var _action_duration: float = 0.0
## First frame of the timed part: 0, or 1 after a wind-up hold.
var _action_first_frame: int = 0
var _windup_left: float = 0.0
var _flash_material: ShaderMaterial = null
## The material while nothing flashes (set_look()).
var _look: Material = null
## See set_body_scale().
var _body_scale: float = 1.0
## Engine.get_process_frames() at which the flash ends; -1 = no flash.
var _flash_end_frame: int = -1
## See hide_rows().
var _hidden_rows: int = 0
## The loop stands still in its frame (a frozen or stunned body); actions still play.
var is_frozen: bool = false
## Loop action instead of idle or the move action (a dragon in the air); &"" = none.
var _loop_override: StringName = &""
## See set_pose().
var _pose: StringName = &""
var _pose_frame: int = 0


## Builds (once per id, then cached) the sheet for `id` from CHARS_DIR (or its
## stand-in while it has no art, see ArtStandIns). Null and an
## error logged when the files are missing or the sidecar is malformed.
static func load_sheet(id: StringName) -> Sheet:
	if _cache.has(id):
		return _cache[id]
	var sheet: Sheet = _build_sheet(ArtStandIns.sheet(id))
	if sheet != null:
		_cache[id] = sheet
	return sheet


## Uses sheet `id`. Can be called before or after entering the tree, and again to change
## sheets (a running action ends). Returns false (and logs an error) if the sheet fails.
func setup(id: StringName) -> bool:
	var sheet: Sheet = load_sheet(id)
	if sheet == null:
		return false
	if _hidden_rows > 0:
		sheet = _without_rows(sheet, _hidden_rows)
	var old_action: StringName = _action
	_action = &""
	_windup_left = 0.0
	sheet_id = id
	_sheet = sheet
	var sprite: AnimatedSprite2D = _get_sprite()
	sprite.sprite_frames = sheet.frames
	sprite.centered = false
	sprite.offset = -Vector2(sheet.anchor + Vector2i(0, 1))
	_row = _row_for(_facing)
	_loop_action = &""
	_set_loop(_moving)
	_refresh()
	if old_action != &"":
		action_finished.emit(old_action)
	return true


## Leaves out the lowest `rows` pixel rows of every frame (the legs of a rider behind the
## saddle); 0 = the whole sprite. A running action goes on.
func hide_rows(rows: int) -> void:
	if rows == _hidden_rows:
		return
	_hidden_rows = rows
	if _sheet == null:
		return
	_sheet = load_sheet(sheet_id)
	if rows > 0:
		_sheet = _without_rows(_sheet, rows)
	_get_sprite().sprite_frames = _sheet.frames
	_refresh()


## Faces `dir` (state facing: a cardinal Vector2i; other vectors use the larger axis,
## horizontal on ties). Zero keeps the current facing. One-row sheets ignore it.
func set_facing(dir: Vector2i) -> void:
	if dir == Vector2i.ZERO:
		return
	if absi(dir.x) >= absi(dir.y):
		_facing = Vector2i.RIGHT if dir.x > 0 else Vector2i.LEFT
	else:
		_facing = Vector2i.DOWN if dir.y > 0 else Vector2i.UP
	if _sheet != null:
		var row: int = _row_for(_facing)
		if row != _row:
			_row = row
			_refresh()


## Current facing (cardinal).
func get_facing() -> Vector2i:
	return _facing


## Walks (moving) or idles. `speed_scale` scales the walk rate: 1 at walking speed,
## about 1.6 sprinting. Calling it every frame with the same values is cheap and keeps
## the cycle running.
func set_moving(moving: bool, speed_scale: float = 1.0) -> void:
	_speed_scale = maxf(speed_scale, 0.0)
	var old: StringName = _loop_action
	_set_loop(moving)
	if _loop_action != old:
		_refresh()


## Loops `action` (one of LOOP_ACTIONS) instead of idling or walking, until set to &"".
func set_loop_override(action: StringName) -> void:
	if action == _loop_override or (not action.is_empty() and not has_action(action)):
		return
	_loop_override = action
	_set_loop(_moving)
	_refresh()


## Shows frame `frame` of `action` while no action runs (lying asleep), until set to &"".
func set_pose(action: StringName, frame: int = 0) -> void:
	if (action == _pose and frame == _pose_frame) or (not action.is_empty() and not has_action(action)):
		return
	_pose = action
	_pose_frame = frame
	_refresh()


## Holds the running wind-up pose for at least `seconds` more. False when none is held.
func extend_windup(seconds: float) -> bool:
	if not is_winding_up():
		return false
	_windup_left = maxf(_windup_left, seconds)
	return true


## Plays one-shot `action` (attack, attack_a, attack_b, hurt, talk) with its frames
## spread evenly over `duration_s` (a one-frame action such as hurt is held for it),
## then returns to idle/walk and emits action_finished. Replaces a running action.
## Returns false (with a warning) if the sheet has no such action or it is a loop.
func play_action(action: StringName, duration_s: float) -> bool:
	if not _can_play(action):
		return false
	_start_action(action, 0.0, 0, duration_s)
	return true


## Telegraph: shows frame 0 of `action` (the wind-up pose) for `duration_s`, then plays
## its remaining frames over `strike_s`, then returns to idle/walk and emits
## action_finished(action). Call once per wind-up. Returns false (with a warning) if the
## sheet has no such action.
func hold_windup(duration_s: float, action: StringName = &"attack",
		strike_s: float = WINDUP_STRIKE_SECONDS) -> bool:
	if not _can_play(action):
		return false
	var first: int = 1 if _sheet.counts[action] > 1 else 0
	_start_action(action, maxf(duration_s, 0.0), first, strike_s)
	return true


## Ends a held wind-up pose now: the strike frames of hold_windup() start at once (an
## event says the hit landed). Returns false when no wind-up pose is held.
func release_windup() -> bool:
	if not is_winding_up():
		return false
	_windup_left = 0.0
	_refresh()
	return true


## Ends the running one-shot action now (emits action_finished) and returns to
## idle/walk. Nothing happens while looping.
func stop_action() -> void:
	if _action == &"":
		return
	var done: StringName = _action
	_action = &""
	_windup_left = 0.0
	_refresh()
	action_finished.emit(done)


## Starts the loop animation at `phase` frames (wrapped to its frame count), e.g. to
## desynchronise the idle cycles of characters set up together. Cosmetic only.
func set_loop_phase(phase: float) -> void:
	if _sheet == null:
		return
	_loop_phase = fposmod(phase, float(_sheet.counts[_loop_action]))
	_refresh()


## Frames of `action` per row (0 when the sheet has no such action or before setup()).
func action_frame_count(action: StringName) -> int:
	if _sheet == null or not _sheet.has_action(action):
		return 0
	return _sheet.counts[action]


## Current one-shot action, or &"" while looping.
func get_action() -> StringName:
	return _action


## True while the wind-up pose of hold_windup() is held.
func is_winding_up() -> bool:
	return _action != &"" and _windup_left > 0.0


## True if the sheet has `action` (false before setup()).
func has_action(action: StringName) -> bool:
	return _sheet != null and _sheet.has_action(action)


## Name of the animation shown now (&"" before setup()).
func current_animation() -> StringName:
	return _get_sprite().animation if _sheet != null else &""


## Frame of the animation shown now.
func current_frame() -> int:
	return _get_sprite().frame


## Frame of the move loop while it is what shows; -1 while idle or in a one-shot action.
func walk_frame() -> int:
	if _sheet == null or not _moving or _action != &"":
		return -1
	return int(_loop_phase) % _sheet.counts[_loop_action]


## Hit flash: the sprite is drawn in `color` (alpha = strength) for `frames` rendered
## frames, counting the frame this is called in. A new flash restarts the count;
## frames <= 0 ends a running flash. With "reduce flashing" (AccessOptions) it is a faint
## tint (CALM_FLASH of its strength).
func flash(color: Color = Color.WHITE, frames: int = FLASH_FRAMES) -> void:
	if frames <= 0:
		_end_flash()
		return
	if AccessOptions.reduce_flashing:
		color.a *= CALM_FLASH
	if _flash_material == null:
		_flash_material = ShaderMaterial.new()
		_flash_material.shader = FLASH_SHADER
	_flash_material.set_shader_parameter(&"flash_color", color)
	# The material is only set while flashing so idle sprites keep batching together.
	_get_sprite().material = _flash_material
	_flash_end_frame = Engine.get_process_frames() + frames


## The material the sprite has while it does not flash (null = none): the look of a strong
## effect (PowerLook).
func set_look(look: Material) -> void:
	if look == _look:
		return
	_look = look
	if not is_flashing():
		_get_sprite().material = look


## True while a flash is drawn.
func is_flashing() -> bool:
	return _flash_end_frame >= 0


## Draws the sprite `factor` times as big from the feet up (a giant); what is measured from the
## art (bars, brackets, numbers) grows with it.
func set_body_scale(factor: float) -> void:
	_body_scale = factor
	_get_sprite().scale = Vector2.ONE * factor


func body_scale() -> float:
	return _body_scale


## Size of one frame of the sheet ((0, 0) before setup()).
func cell_size() -> Vector2i:
	return _sheet.cell if _sheet != null else Vector2i.ZERO


func _grown(rect: Rect2i) -> Rect2i:
	if _body_scale == 1.0:
		return rect
	var from: Vector2i = Vector2i((Vector2(rect.position) * _body_scale).round())
	return Rect2i(from, Vector2i((Vector2(rect.end) * _body_scale).round()) - from)


## Opacity of the whole character, 0..1 (fainting fade-out, respawn fade-in).
func set_faded(alpha: float) -> void:
	modulate.a = clampf(alpha, 0.0, 1.0)


## Colour multiplied into the sprite (white = none), e.g. a raised-shield look. Kept
## apart from set_faded() and the flash.
func set_tint(color: Color) -> void:
	_get_sprite().self_modulate = color


func get_tint() -> Color:
	return _get_sprite().self_modulate


## Texture of the frame shown now (null before setup()), e.g. for afterimages.
func current_texture() -> Texture2D:
	if _sheet == null:
		return null
	var sprite: AnimatedSprite2D = _get_sprite()
	return sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)


## Column and row in the sheet of the frame shown now ((0, 0) before setup()).
func current_cell() -> Vector2i:
	var tex: AtlasTexture = current_texture() as AtlasTexture
	if tex == null:
		return Vector2i.ZERO
	return Vector2i(tex.region.position) / _sheet.cell


## Offset of the frame's top-left corner from the origin (the feet), whole pixels.
func frame_offset() -> Vector2:
	return _get_sprite().offset


## Pixels from the feet up to the top of the visible art (see Sheet.art_height): where
## HP bars and damage numbers go. 0 before setup().
func art_height() -> int:
	if _sheet == null:
		return 0
	_measure(_sheet)
	return roundi(float(_sheet.art_height) * _body_scale)


## Box of the visible art of the sheet's first idle frame (row 0) relative to the feet
## (origin), whole pixels: where target brackets go (task 23c). Empty before setup().
func art_rect() -> Rect2i:
	if _sheet == null:
		return Rect2i()
	_measure(_sheet)
	return _grown(_sheet.art_rect)


## art_rect() of the direction faced now: a horse from the side is longer than from the front.
func row_art_rect() -> Rect2i:
	return _grown(_row_rect(_row)) if _sheet != null else Rect2i()


## Pixels from the feet up to the highest art of the idle frames of all directions, so what
## floats above the head does not jump when the character turns.
func full_height() -> int:
	if _sheet == null:
		return 0
	var height: int = 0
	for row: int in _sheet.rows.size():
		height = maxi(height, -_row_rect(row).position.y)
	return roundi(float(height) * _body_scale)


func _row_rect(row: int) -> Rect2i:
	if not _sheet.row_rects.has(row):
		_sheet.row_rects[row] = _measure_art_rect(_sheet, row)
	return _sheet.row_rects[row]


static func _measure(sheet: Sheet) -> void:
	if sheet.art_height >= 0:
		return
	sheet.art_rect = _measure_art_rect(sheet)
	sheet.art_height = -sheet.art_rect.position.y


## Visible art of the sheet's first idle frame on `row` relative to the feet; the whole
## cell when the image cannot be read (e.g. headless).
static func _measure_art_rect(sheet: Sheet, row: int = 0) -> Rect2i:
	var cell_origin: Vector2i = -(sheet.anchor + Vector2i(0, 1))
	var full: Rect2i = Rect2i(cell_origin, sheet.cell)
	var anim: StringName = sheet.anim_name(sheet.idle_action, row)
	var tex: AtlasTexture = sheet.frames.get_frame_texture(anim, 0) as AtlasTexture
	if tex == null or tex.atlas == null:
		return full
	var image: Image = tex.atlas.get_image()
	if image == null or image.is_empty():
		return full
	if image.is_compressed():
		image = image.duplicate() as Image
		if image.decompress() != OK:
			return full
	var region: Rect2i = Rect2i(tex.region)
	var used: Rect2i = image.get_region(region).get_used_rect()
	if used.size.y <= 0:
		return full
	return Rect2i(cell_origin + used.position, used.size)


## One frame of animation time, for an owner that turned _process off (set_process(false)).
func advance(delta: float) -> void:
	_advance(delta, Engine.get_process_frames())


func _process(delta: float) -> void:
	_advance(delta, Engine.get_process_frames())


## One frame of animation time; `frame` = Engine.get_process_frames() (passed in so tests
## can drive it).
func _advance(delta: float, frame: int) -> void:
	if _flash_end_frame >= 0 and frame >= _flash_end_frame:
		_end_flash()
	if _sheet == null:
		return
	if _action != &"":
		_advance_action(delta)
	if _action == &"" and not is_frozen:
		var count: int = _sheet.counts[_loop_action]
		_loop_phase = fmod(_loop_phase + delta * _loop_fps(), float(count))
	_refresh()


func _advance_action(delta: float) -> void:
	var dt: float = delta
	if _windup_left > 0.0:
		_windup_left -= dt
		if _windup_left > 0.0:
			return
		dt = -_windup_left
		_windup_left = 0.0
	_action_elapsed += dt
	if _action_elapsed >= _action_duration:
		var done: StringName = _action
		_action = &""
		action_finished.emit(done)


func _can_play(action: StringName) -> bool:
	if _sheet == null:
		push_warning("AnimatedCharacter: play '%s' before setup()" % action)
		return false
	if not _sheet.has_action(action):
		push_warning("AnimatedCharacter: sheet '%s' has no action '%s'" % [sheet_id, action])
		return false
	if action in LOOP_ACTIONS:
		push_warning("AnimatedCharacter: '%s' is a loop; use set_moving()" % action)
		return false
	return true


func _start_action(action: StringName, windup_s: float, first_frame: int, duration_s: float) -> void:
	var old_action: StringName = _action
	_action = action
	_windup_left = windup_s
	_action_first_frame = first_frame
	_action_elapsed = 0.0
	_action_duration = maxf(duration_s, MIN_ACTION_SECONDS)
	_refresh()
	# State first, then the signal: a listener that starts another action wins.
	if old_action != &"":
		action_finished.emit(old_action)


func _set_loop(moving: bool) -> void:
	_moving = moving
	if _sheet == null:
		return
	var loop: StringName = _sheet.move_action if moving else _sheet.idle_action
	if not _loop_override.is_empty():
		loop = _loop_override
	if loop != _loop_action:
		_loop_action = loop
		_loop_phase = 0.0


func _loop_fps() -> float:
	if _moving:
		return WALK_FPS * _speed_scale
	return idle_fps if _loop_action == IDLE_ACTION else WALK_FPS


## Shows the animation and frame the current state calls for.
func _refresh() -> void:
	if _sheet == null:
		return
	var anim: StringName
	var frame: int
	if _action != &"":
		anim = _sheet.anim_name(_action, _row)
		frame = _action_frame()
	elif _pose != &"":
		anim = _sheet.anim_name(_pose, _row)
		frame = mini(_pose_frame, _sheet.counts[_pose] - 1)
	else:
		anim = _sheet.anim_name(_loop_action, _row)
		frame = int(_loop_phase) % _sheet.counts[_loop_action]
	var sprite: AnimatedSprite2D = _get_sprite()
	if sprite.animation != anim:
		sprite.animation = anim
	if sprite.frame != frame:
		sprite.frame = frame


func _action_frame() -> int:
	if _windup_left > 0.0:
		return 0
	var count: int = _sheet.counts[_action]
	var timed: int = count - _action_first_frame
	if timed <= 0:
		return count - 1
	var index: int = int(_action_elapsed / _action_duration * float(timed))
	return _action_first_frame + clampi(index, 0, timed - 1)


func _row_for(facing: Vector2i) -> int:
	if _sheet == null or not _sheet.directional:
		return 0
	var row_name: String = "down"
	match facing:
		Vector2i.LEFT:
			row_name = "left"
		Vector2i.RIGHT:
			row_name = "right"
		Vector2i.UP:
			row_name = "up"
	return maxi(_sheet.rows.find(row_name), 0)


func _end_flash() -> void:
	_flash_end_frame = -1
	if _sprite != null:
		_sprite.material = _look


func _get_sprite() -> AnimatedSprite2D:
	if _sprite == null:
		_sprite = get_node_or_null(^"Sprite") as AnimatedSprite2D
		if _sprite == null:
			_sprite = AnimatedSprite2D.new()
			_sprite.name = &"Sprite"
			add_child(_sprite)
		_sprite.centered = false
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return _sprite


## `sheet` without the lowest `rows` pixel rows of its frames (built once, shared).
static func _without_rows(sheet: Sheet, rows: int) -> Sheet:
	var key: StringName = StringName("%s-%d" % [sheet.id, rows])
	if _cache.has(key):
		return _cache[key]
	var cut: Sheet = Sheet.new()
	cut.id = sheet.id
	cut.anchor = sheet.anchor
	cut.cell = sheet.cell
	cut.rows = sheet.rows
	cut.directional = sheet.directional
	cut.counts = sheet.counts
	cut.names = sheet.names
	cut.idle_action = sheet.idle_action
	cut.move_action = sheet.move_action
	cut.frames = SpriteFrames.new()
	cut.frames.remove_animation(&"default")
	for anim: String in sheet.frames.get_animation_names():
		cut.frames.add_animation(anim)
		for i: int in sheet.frames.get_frame_count(anim):
			var whole: AtlasTexture = sheet.frames.get_frame_texture(anim, i) as AtlasTexture
			var part: AtlasTexture = AtlasTexture.new()
			part.atlas = whole.atlas
			part.region = whole.region.grow_side(SIDE_BOTTOM, -float(rows))
			cut.frames.add_frame(anim, part)
	_cache[key] = cut
	return cut


static func _build_sheet(id: StringName) -> Sheet:
	var png_path: String = "%s%s.png" % [CHARS_DIR, id]
	var json_path: String = "%s%s.json" % [CHARS_DIR, id]
	var texture: Texture2D = load(png_path) as Texture2D if ResourceLoader.exists(png_path) else null
	var json: JSON = load(json_path) as JSON if ResourceLoader.exists(json_path) else null
	if texture == null or json == null or not json.data is Dictionary:
		push_error("AnimatedCharacter: cannot load sheet '%s' (%s, %s)" % [id, png_path, json_path])
		return null
	var data: Dictionary = json.data
	var cell: Vector2i = _vec2i(data.get("cell"))
	var anchor: Vector2i = _vec2i(data.get("anchor"))
	var rows_value: Variant = data.get("rows")
	var actions_value: Variant = data.get("actions")
	if cell.x <= 0 or cell.y <= 0 or not rows_value is Array or not actions_value is Dictionary:
		push_error("AnimatedCharacter: sidecar %s needs cell, rows and actions" % json_path)
		return null
	var row_list: Array = rows_value
	var actions: Dictionary = actions_value
	var sheet: Sheet = Sheet.new()
	sheet.id = id
	sheet.cell = cell
	# No anchor: bottom-centre pixel of the cell (the sheets' convention).
	@warning_ignore("integer_division")
	sheet.anchor = anchor if anchor.x >= 0 and anchor.y >= 0 else Vector2i(cell.x / 2, cell.y - 1)
	for row_name: Variant in row_list:
		sheet.rows.append(str(row_name))
	sheet.directional = sheet.rows.size() > 1
	if sheet.rows.is_empty() or texture.get_height() < sheet.rows.size() * cell.y:
		push_error("AnimatedCharacter: %s rows do not fit %s" % [json_path, png_path])
		return null
	@warning_ignore("integer_division")
	var columns: int = texture.get_width() / cell.x
	var frames: SpriteFrames = SpriteFrames.new()
	frames.remove_animation(&"default")
	var action_names: Array = actions.keys()
	action_names.sort()
	for action_key: Variant in action_names:
		var action: StringName = StringName(str(action_key))
		var span: Vector2i = _vec2i(actions[action_key])
		if span.y <= 0 or span.x < 0 or span.x + span.y > columns:
			push_error("AnimatedCharacter: %s action '%s' frames %s outside %d columns"
					% [json_path, action, span, columns])
			return null
		var per_row: Array[StringName] = []
		for row: int in range(sheet.rows.size()):
			var anim: StringName = StringName("%s_%s" % [action, sheet.rows[row]]) \
					if sheet.directional else action
			frames.add_animation(anim)
			frames.set_animation_loop(anim, action in LOOP_ACTIONS)
			frames.set_animation_speed(anim, IDLE_FPS if action == IDLE_ACTION else WALK_FPS)
			for i: int in range(span.y):
				var tex: AtlasTexture = AtlasTexture.new()
				tex.atlas = texture
				tex.region = Rect2(Vector2((span.x + i) * cell.x, row * cell.y), Vector2(cell))
				frames.add_frame(anim, tex)
			per_row.append(anim)
		sheet.names[action] = per_row
		sheet.counts[action] = span.y
	for move: StringName in MOVE_ACTIONS:
		if sheet.has_action(move):
			sheet.move_action = move
			break
	sheet.idle_action = IDLE_ACTION if sheet.has_action(IDLE_ACTION) else sheet.move_action
	if sheet.move_action == &"":
		sheet.move_action = sheet.idle_action
	if sheet.idle_action == &"":
		push_error("AnimatedCharacter: %s has no idle or move action" % json_path)
		return null
	sheet.frames = frames
	return sheet


static func _vec2i(value: Variant) -> Vector2i:
	if value is Array:
		var a: Array = value
		if a.size() == 2:
			return Vector2i(int(a[0]), int(a[1]))
	return Vector2i(-1, -1)

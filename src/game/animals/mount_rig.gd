class_name MountRig
extends RefCounted
## A player on a horse, drawn inside the PlayerView (SPEC 11.3), so horse and rider always
## move as one, for the local player with the predicted position. The sidecar of the
## saddled sheet says how (chars/horse_saddled.json, "rider"): the mount, then the player's
## sheet without its lowest rows (the legs) at offset[direction][column], then the same cell
## of the "over" sheet (saddle front, reins, the near leg).
##
## The rig adds two sprites to the PlayerView, the mount under its visual and the over sheet
## above it, and moves the visual (`visual.position`) onto the saddle. Getting on, the rider
## jumps onto the horse, which steps from where it stood (`from`) under the player; getting
## off is a jump to the ground (the horse is drawn by its own AnimalView again). View only.

const DEFAULT_SHEET: StringName = &"horse_saddled"
const HOP_SECONDS: float = 0.26
const HOP_PX: float = 9.0
const WALK_SCALE: float = 0.8
const MIN_WALK: float = 0.5
const MAX_WALK: float = 1.7
const SHADOW_SIZE: Vector2i = Vector2i(18, 5)
## A rider on a sheet that does not say where to sit.
const FALLBACK_SEAT: Vector2 = Vector2(0, -14)


## The "rider" part of a sidecar.
class Saddle:
	## "<direction>" -> offset per sheet column.
	var offsets: Dictionary[String, PackedVector2Array] = {}
	var hidden_rows: int = 0
	var over: Texture2D = null


static var _saddles: Dictionary[StringName, Saddle] = {}

var mount: AnimatedCharacter = null
var over: Sprite2D = null

var _visual: AnimatedCharacter = null
var _shadow: DropShadow = null
var _saddle: Saddle = null
var _riding: bool = false
## Seconds left of the jump on or off, and where it (and the horse) started.
var _hop_left: float = 0.0
var _hop_from: Vector2 = Vector2.ZERO
var _mount_from: Vector2 = Vector2.ZERO


## For the view `owner` with this visual and shadow.
func _init(owner: Node2D, visual: AnimatedCharacter, shadow: DropShadow) -> void:
	_visual = visual
	_shadow = shadow
	mount = AnimatedCharacter.new()
	mount.name = "Mount"
	mount.visible = false
	# Its time is advanced by update(), so that the over sheet always shows the same frame.
	mount.set_process(false)
	owner.add_child(mount)
	owner.move_child(mount, visual.get_index())
	over = Sprite2D.new()
	over.name = "MountOver"
	over.centered = false
	over.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	over.region_enabled = true
	over.visible = false
	owner.add_child(over)
	owner.move_child(over, visual.get_index() + 1)


## The "rider" data of sheet `id` (cached; an empty one when it has none).
static func saddle_of(id: StringName) -> Saddle:
	if _saddles.has(id):
		return _saddles[id]
	var saddle: Saddle = Saddle.new()
	_saddles[id] = saddle
	var path: String = "%s%s.json" % [AnimatedCharacter.CHARS_DIR, id]
	var json: JSON = load(path) as JSON if ResourceLoader.exists(path) else null
	if json == null or not json.data is Dictionary:
		return saddle
	var rider: Dictionary = SerialUtil.to_dict((json.data as Dictionary).get("rider"))
	saddle.hidden_rows = SerialUtil.to_int(rider.get("hide_bottom_rows"), 0)
	var over_path: String = "res://assets/placeholder/%s" % str(rider.get("over", ""))
	if ResourceLoader.exists(over_path):
		saddle.over = load(over_path) as Texture2D
	var offsets: Dictionary = SerialUtil.to_dict(rider.get("offset"))
	for direction: String in offsets:
		var points: PackedVector2Array = PackedVector2Array()
		var columns: Array = offsets[direction]
		for point: Array in columns:
			points.append(Vector2(float(point[0]), float(point[1])))
		saddle.offsets[direction] = points
	return saddle


## Where the rider's feet point is, relative to the mount's, on `sheet` facing `facing` while
## the mount shows `column`.
static func seat(sheet: StringName, facing: Vector2i, column: int) -> Vector2:
	var points: PackedVector2Array = saddle_of(sheet).offsets.get(_direction_name(facing), PackedVector2Array())
	if points.is_empty():
		return FALLBACK_SEAT
	return points[clampi(column, 0, points.size() - 1)]


static func _direction_name(facing: Vector2i) -> String:
	match facing:
		Vector2i.LEFT:
			return "left"
		Vector2i.RIGHT:
			return "right"
		Vector2i.UP:
			return "up"
	return "down"


func is_riding() -> bool:
	return _riding


## True while the jump on or off runs.
func is_hopping() -> bool:
	return _hop_left > 0.0


## Gets on the mount with sheet `sheet`; `hop`: with a jump, the mount coming from `from`
## (relative to the player's feet). Without it (a loaded world) the player just sits there.
func start(sheet: StringName, hop: bool, from: Vector2 = Vector2.ZERO) -> void:
	_riding = true
	if mount.sheet_id != sheet:
		mount.setup(sheet)
	_saddle = saddle_of(sheet)
	over.texture = _saddle.over
	mount.visible = true
	_shadow.set_size(SHADOW_SIZE)
	_begin_hop(hop, _visual.position)
	_mount_from = from.round()


## Gets off, `hop`: with a jump down.
func stop(hop: bool) -> void:
	if not _riding:
		return
	_riding = false
	mount.visible = false
	over.visible = false
	_visual.hide_rows(0)
	_shadow.set_size(DropShadow.CHARACTER_SIZE)
	_begin_hop(hop, _visual.position)
	if not hop:
		_visual.position = Vector2.ZERO


## One frame: the mount walks (`step_px` = length of the drawn step) and everything sits
## where the frame wants it.
func update(delta: float, facing: Vector2i, step_px: float) -> void:
	if not _riding and _hop_left <= 0.0:
		return
	_hop_left = maxf(_hop_left - delta, 0.0)
	var u: float = 1.0 - _hop_left / HOP_SECONDS
	var ground: Vector2 = Vector2.ZERO
	if _riding:
		var moving: bool = step_px > CharacterMotion.MOVE_EPSILON_PX
		mount.set_facing(facing)
		mount.set_moving(moving, walk_scale(step_px) if moving else 1.0)
		mount.advance(delta)
		mount.position = _mount_from.lerp(Vector2.ZERO, u).round()
		ground = mount.position + seat(mount.sheet_id, facing, mount.current_cell().x)
		_visual.hide_rows(_saddle.hidden_rows if _hop_left <= 0.0 else 0)
		_place_over()
	if _hop_left <= 0.0:
		_visual.position = ground
		return
	_visual.position = (_hop_from.lerp(ground, u) - Vector2(0, HOP_PX * 4.0 * u * (1.0 - u))).round()


## Walk rate of the mount for a step of `step_px` px.
static func walk_scale(step_px: float) -> float:
	return clampf(step_px / CharacterMotion.WALK_STEP_PX * WALK_SCALE, MIN_WALK, MAX_WALK)


func _begin_hop(hop: bool, from: Vector2) -> void:
	_hop_left = HOP_SECONDS if hop else 0.0
	_hop_from = from


func _place_over() -> void:
	over.visible = _hop_left <= 0.0 and over.texture != null
	if not over.visible:
		return
	var sheet: AnimatedCharacter.Sheet = AnimatedCharacter.load_sheet(mount.sheet_id)
	over.region_rect = Rect2(Vector2(mount.current_cell() * sheet.cell), Vector2(sheet.cell))
	over.offset = mount.frame_offset()
	over.position = mount.position

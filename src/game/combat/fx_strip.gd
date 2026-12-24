class_name FxStrip
extends Sprite2D
## One-shot effect from an fx strip (FxSheet: any effect of fx/fx.json with its cell, anchor
## and speed, or an older strip of 16x16 cells): plays every frame once, its anchor on the
## node's origin, then frees itself. Spawn with FxStrip.spawn(parent, id, position). Pure view.

const FX_DIR: String = "res://assets/placeholder/fx/"
const FPS: float = 15.0

var fx_id: StringName = &""
var fps: float = FPS
var count: int = 1
var _elapsed: float = 0.0


## Texture of fx strip `id` (cached), or null if it does not exist.
static func texture_of(id: StringName) -> Texture2D:
	var sheet: FxSheet = FxSheet.of(id)
	return sheet.texture if sheet != null else null


## Number of frames of strip `id` (0 if missing).
static func frame_count(id: StringName) -> int:
	var sheet: FxSheet = FxSheet.of(id)
	return sheet.frames if sheet != null else 0


## A new effect `id` at `at` (whole pixels) under `parent`, z above the world's
## sprites when `on_top`; `p_fps` 0 = the effect's own speed. Null (nothing added) when the strip is
## missing.
static func spawn(parent: Node, id: StringName, at: Vector2, on_top: bool = true, p_fps: float = 0.0) -> FxStrip:
	var sheet: FxSheet = FxSheet.of(id)
	if sheet == null or parent == null:
		return null
	var fx: FxStrip = FxStrip.new()
	fx.name = "Fx_%s" % id
	fx.fx_id = id
	fx.fps = p_fps if p_fps > 0.0 else sheet.fps if sheet.fps > 0.0 else FPS
	fx.count = sheet.frames
	sheet.apply_to(fx)
	fx.position = InterpolatedBody.pixel_round(at)
	if on_top:
		fx.z_index = 1
	parent.add_child(fx)
	return fx


func _process(delta: float) -> void:
	advance(delta)


## Advances the strip; frees it after its last frame. Returns false once done.
func advance(delta: float) -> bool:
	_elapsed += delta
	var index: int = int(_elapsed * fps)
	if index >= count:
		queue_free()
		return false
	frame = index
	return true

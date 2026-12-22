class_name FxStrip
extends Sprite2D
## One-shot effect from an fx strip (assets/placeholder/fx/<id>.png: 16x16 cells in a
## row, anchor (8, 8) = the node origin): plays every frame once at FPS, then frees
## itself. Spawn with FxStrip.spawn(parent, id, position). Pure view.

const FX_DIR: String = "res://assets/placeholder/fx/"
const CELL: int = 16
const FPS: float = 15.0

static var _textures: Dictionary[StringName, Texture2D] = {}

var fx_id: StringName = &""
var fps: float = FPS
var _elapsed: float = 0.0


## Texture of fx strip `id` (cached), or null if it does not exist.
static func texture_of(id: StringName) -> Texture2D:
	if _textures.has(id):
		return _textures[id]
	var path: String = ArtStandIns.file("%s%s.png" % [FX_DIR, id])
	var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	if tex == null:
		push_warning("FxStrip: no fx strip %s" % path)
	_textures[id] = tex
	return tex


## Number of frames of strip `id` (0 if missing).
static func frame_count(id: StringName) -> int:
	var tex: Texture2D = texture_of(id)
	@warning_ignore("integer_division")
	return 0 if tex == null else maxi(tex.get_width() / CELL, 1)


## A new effect `id` at `at` (whole pixels) under `parent`, z above the world's
## sprites when `on_top`. Null (nothing added) when the strip is missing.
static func spawn(parent: Node, id: StringName, at: Vector2, on_top: bool = true, p_fps: float = FPS) -> FxStrip:
	var tex: Texture2D = texture_of(id)
	if tex == null or parent == null:
		return null
	var fx: FxStrip = FxStrip.new()
	fx.name = "Fx_%s" % id
	fx.fx_id = id
	fx.fps = p_fps
	fx.texture = tex
	fx.hframes = frame_count(id)
	fx.frame = 0
	fx.centered = true
	fx.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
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
	if index >= hframes:
		queue_free()
		return false
	frame = index
	return true

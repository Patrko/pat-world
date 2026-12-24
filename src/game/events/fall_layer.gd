class_name FallLayer
extends MultiMeshInstance2D
## One kind of thing that falls from the sky (FallLook) over the whole screen: a MultiMesh of
## up to a few hundred pieces, one draw call, moved by fall.gdshader. It lives in SkyCanvas,
## so its pixels are whole pixels of the screen at every zoom. Hidden while nothing falls.
## View only.

const SHADER: Shader = preload("res://src/game/events/fall.gdshader")
## Rounds after which a piece repeats its places (the shader's ROUNDS).
const ROUNDS: int = 64
## Pieces start and end this far outside of the screen, both sides together (2 x MARGIN).
const MARGINS: Vector2 = Vector2(24, 24)

var id: StringName = &""
var _drift: PackedVector2Array = PackedVector2Array()
var _speeds: Array[Vector2] = []
var _clock: float = 0.0
var _look: ShaderMaterial = null


func _init(p_id: StringName) -> void:
	id = p_id
	name = "Fall_%s" % id
	visible = false
	light_mask = 0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var numbers: Dictionary = FallLook.LOOKS[id]
	_speeds.assign(numbers["speeds"])
	_drift.resize(4)
	var sheet: FxSheet = FxSheet.of(numbers["sheet"])
	texture = sheet.texture
	multimesh = make_pieces(sheet, int(numbers["count"]), func(i: int) -> int: return FallLook.kind_of(id, i))
	_look = ShaderMaterial.new()
	_look.shader = SHADER
	_look.set_shader_parameter(&"frames", float(sheet.frames))
	_look.set_shader_parameter(&"sway", float(numbers["sway"]))
	material = _look
	# The shader moves the pieces: without this the whole layer counts as off the screen.
	RenderingServer.canvas_item_set_custom_rect(get_canvas_item(), true, Rect2(-1.0e6, -1.0e6, 2.0e6, 2.0e6))


## `count` quads as big as a cell of `sheet`, their anchor at the origin; the custom data as
## fall.gdshader wants it. `kind_of(index)` gives the frame.
static func make_pieces(sheet: FxSheet, count: int, kind_of: Callable) -> MultiMesh:
	var a: Vector2 = -Vector2(sheet.anchor)
	var b: Vector2 = a + Vector2(sheet.cell)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var quad: ArrayMesh = ArrayMesh.new()
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var out: MultiMesh = MultiMesh.new()
	out.transform_format = MultiMesh.TRANSFORM_2D
	out.use_custom_data = true
	out.mesh = quad
	out.instance_count = count
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(sheet.id)
	for i: int in count:
		out.set_instance_transform_2d(i, Transform2D.IDENTITY)
		var kind: int = kind_of.call(i)
		out.set_instance_custom_data(i, Color(rng.randf(), (float(i) + 0.5) / float(count), float(kind) / 4.0, rng.randf()))
	return out


## One frame: `density` 0..1 of the pieces, `sky` = the screen (SkyCanvas), `moved` = how far
## the picture under the layer moved since the last frame (layer pixels).
func update(density: float, sky: SkyCanvas, moved: Vector2, delta: float) -> void:
	visible = density > 0.0
	if not visible:
		return
	var area: Vector2 = sky.area() + MARGINS
	_clock += delta * float(FallLook.LOOKS[id]["sway_speed"])
	for i: int in _speeds.size():
		_drift[i] = wrapped(_drift[i] + _speeds[i] * delta + moved, area)
	_look.set_shader_parameter(&"area", area)
	_look.set_shader_parameter(&"drift", _drift)
	_look.set_shader_parameter(&"clock", _clock)
	# Pieces are twice as big in a layer of twice the scale: fewer of them.
	_look.set_shader_parameter(&"density", density / (1.0 + 1.2 * float(sky.pixel_size() - 1)))
	_look.set_shader_parameter(&"alpha", clampf(density * 6.0, 0.0, 1.0))
	sky.apply_to(_look)


static func wrapped(drift: Vector2, area: Vector2) -> Vector2:
	return Vector2(fposmod(drift.x, area.x), fposmod(drift.y, area.y * float(ROUNDS)))

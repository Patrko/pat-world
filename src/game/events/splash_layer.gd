class_name SplashLayer
extends MultiMeshInstance2D
## The splashes of the rain on the ground, under everything that stands: one draw call, moved
## by splash.gdshader. In world pixels, as the ground. Hidden while it does not rain. View only.

const SHADER: Shader = preload("res://src/game/events/splash.gdshader")
const COUNT: int = 180
const ALPHA: float = 0.85

var _look: ShaderMaterial = null
var _clock: float = 0.0
var _seconds: float = 0.33


func _init() -> void:
	name = "Splashes"
	visible = false
	light_mask = 0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var sheet: FxSheet = FxSheet.of(&"rain_splash")
	texture = sheet.texture
	_seconds = sheet.seconds()
	multimesh = FallLayer.make_pieces(sheet, COUNT, func(_i: int) -> int: return 0)
	_look = ShaderMaterial.new()
	_look.shader = SHADER
	_look.set_shader_parameter(&"frames", float(sheet.frames))
	material = _look
	RenderingServer.canvas_item_set_custom_rect(get_canvas_item(), true, Rect2(-1.0e6, -1.0e6, 2.0e6, 2.0e6))


func update(density: float, sky: SkyCanvas, delta: float) -> void:
	visible = density > 0.0
	if not visible:
		return
	_clock = fposmod(_clock + delta / _seconds, float(FallLayer.ROUNDS))
	var region: Rect2 = sky.world_rect().grow(8.0)
	_look.set_shader_parameter(&"region", region.size)
	_look.set_shader_parameter(&"region_origin", region.position)
	_look.set_shader_parameter(&"density", density * minf(region.get_area() / (496.0 * 286.0), 1.0))
	_look.set_shader_parameter(&"alpha", ALPHA * clampf(density * 6.0, 0.0, 1.0))
	_look.set_shader_parameter(&"clock", _clock)
	sky.mask.apply_to(_look)

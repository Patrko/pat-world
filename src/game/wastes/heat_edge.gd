class_name HeatEdge
extends CanvasLayer
## A warm rim around the screen while the own player is too hot (Heat.is_hot()), under the HUD.
## It comes and goes in LEVELS steps and never blinks. The badge is the BuffBar's. View only.

const SHADER: Shader = preload("res://src/game/wastes/heat_edge.gdshader")
const LAYER: int = 1
const LEVELS: float = 4.0
const SECONDS: float = 1.6

var level: float = 0.0
var _rect: ColorRect = null
var _heat: float = 0.0


func _init() -> void:
	name = "HeatEdge"
	layer = LAYER
	_rect = ColorRect.new()
	_rect.name = "Edge"
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = SHADER
	_rect.material = look
	_rect.visible = false
	add_child(_rect)


func update(is_hot: bool, delta: float) -> void:
	_heat = move_toward(_heat, 1.0 if is_hot else 0.0, delta / SECONDS)
	var now: float = ceilf(_heat * LEVELS) / LEVELS if is_hot else floorf(_heat * LEVELS) / LEVELS
	if is_equal_approx(now, level):
		return
	level = now
	_rect.visible = level > 0.0
	(_rect.material as ShaderMaterial).set_shader_parameter(&"level", level)

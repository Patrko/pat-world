class_name FogLayer
extends Node2D
## Drifting fog over the whole screen: one rectangle and fog.gdshader. Around the player it is
## thin, so he and the enemies near him stay clear. It lives in SkyCanvas and moves with the
## world. Hidden without fog. View only.

const SHADER: Shader = preload("res://src/game/events/fog.gdshader")
const CELL: float = 128.0
const SPEED_LOW: Vector2 = Vector2(5.0, 1.5)
const SPEED_HIGH: Vector2 = Vector2(-9.0, 2.5)

var _look: ShaderMaterial = null
var _drift_low: Vector2 = Vector2.ZERO
var _drift_high: Vector2 = Vector2(40, 70)
var _texture: Texture2D = null
var _drawn: Vector2 = Vector2.ZERO


func _init() -> void:
	name = "Fog"
	visible = false
	light_mask = 0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_texture = FxSheet.of(&"fog").texture
	_look = ShaderMaterial.new()
	_look.shader = SHADER
	material = _look


func update(strength: float, sky: SkyCanvas, player_at: Vector2, moved: Vector2, delta: float) -> void:
	visible = strength > 0.0
	if not visible:
		return
	_drift_low = (_drift_low + SPEED_LOW * delta - moved).posmod(CELL)
	_drift_high = (_drift_high + SPEED_HIGH * delta - moved).posmod(CELL)
	if _drawn != sky.area():
		_drawn = sky.area()
		queue_redraw()
	_look.set_shader_parameter(&"drift_low", _drift_low)
	_look.set_shader_parameter(&"drift_high", _drift_high)
	_look.set_shader_parameter(&"strength", strength)
	_look.set_shader_parameter(&"clear_at", player_at)
	sky.apply_to(_look)


func _draw() -> void:
	draw_texture_rect(_texture, Rect2(Vector2.ZERO, _drawn), false)

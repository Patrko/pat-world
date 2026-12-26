class_name TitleItemButton
extends MenuItemButton
## An item of the main screen (SPEC 9.3): cream outlined text at the left edge. The focused
## one turns gold, steps STEP px to the right on a dark strip that fades out to the right, and
## the gold pointer stands before it. Everything else is MenuItemButton: the mouse and the
## keyboard share one highlight.

## Room for the pointer before the text.
const INDENT: int = 11
const STEP: int = 4
const PAD: int = 2
## Seconds the highlight takes to come and go.
const GLIDE: float = 0.12
const STRIP_COLOR: Color = Color(0.054901961, 0.039215686, 0.10980392, 0.85)
const GOLD: Color = Color(1.0, 0.82352941, 0.24705882)
const FONT_COLORS: Array[StringName] = [&"font_color", &"font_focus_color", &"font_hover_color",
		&"font_pressed_color", &"font_hover_pressed_color"]

static var _strip: GradientTexture2D = null

## 0 = plain, 1 = fully highlighted.
var shown: float = 0.0
var _box: StyleBoxTexture = null


func _init(label: String = "", min_width: int = 0) -> void:
	super(label, min_width)
	size_flags_horizontal = SIZE_SHRINK_BEGIN
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	_box = StyleBoxTexture.new()
	_box.texture = _strip_texture()
	_box.content_margin_top = PAD
	_box.content_margin_bottom = PAD
	_box.content_margin_right = 0
	for style: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"hover_pressed"]:
		add_theme_stylebox_override(style, _box)
	_show_part(0.0)


func _set_focused(on: bool) -> void:
	_focused = on
	for color: StringName in FONT_COLORS:
		if on:
			add_theme_color_override(color, GOLD)
		else:
			remove_theme_color_override(color)
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	var goal: float = 1.0 if _focused else 0.0
	_show_part(move_toward(shown, goal, delta / GLIDE))
	if is_equal_approx(shown, goal):
		set_process(false)


func _show_part(part: float) -> void:
	shown = part
	_box.modulate_color = Color(1.0, 1.0, 1.0, part)
	_box.content_margin_left = INDENT + roundi(STEP * part)
	queue_redraw()


func _draw() -> void:
	if not _focused:
		return
	var y: int = floori((size.y - POINTER_RIGHT.get_height()) / 2.0)
	draw_texture(POINTER_RIGHT, Vector2(roundi(STEP * shown), y))


static func _strip_texture() -> GradientTexture2D:
	if _strip == null:
		var gradient: Gradient = Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		gradient.colors = PackedColorArray([STRIP_COLOR, STRIP_COLOR, Color(STRIP_COLOR, 0.0)])
		_strip = GradientTexture2D.new()
		_strip.gradient = gradient
		_strip.width = 64
		_strip.height = 1
	return _strip

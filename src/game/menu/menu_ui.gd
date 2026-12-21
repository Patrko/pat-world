class_name MenuUi
extends RefCounted
## Small shared builders for the menu screens (task 21): themed labels, buttons and
## boxes, sizing a control to its contents and centring it in whole pixels. Static only.

const SCREEN: Vector2i = Vector2i(480, 270)
## Dim behind the pause menu and the confirm dialog: the bar track colour (#1e140d).
const DIM_COLOR: Color = Color(0.11764706, 0.078431375, 0.050980393, 0.6)


static func label(text: String, variation: StringName = &"") -> Label:
	var out: Label = Label.new()
	out.text = text
	out.theme_type_variation = variation
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


## A theme Button showing `text`, at least `min_width` px wide.
static func button(text: String, min_width: int = 0) -> Button:
	var out: Button = Button.new()
	out.text = text
	if not text.is_empty():
		out.name = text.replace(" ", "")
	out.custom_minimum_size = Vector2(min_width, 0)
	return out


static func vbox(separation: int) -> VBoxContainer:
	var out: VBoxContainer = VBoxContainer.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_theme_constant_override(&"separation", separation)
	return out


static func hbox(separation: int) -> HBoxContainer:
	var out: HBoxContainer = HBoxContainer.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_theme_constant_override(&"separation", separation)
	return out


## Sizes `control` to its minimum size (whole pixels) and returns that size.
static func fit(control: Control) -> Vector2i:
	var fitted: Vector2i = Vector2i(control.get_combined_minimum_size())
	control.size = Vector2(fitted)
	return fitted


## Fits `control` and places it centred horizontally on a `screen`: at `top` px from
## the top, or centred vertically when `top` < 0; never closer than `margin` px to the
## edges. Whole pixels.
static func place(control: Control, screen: Vector2i, top: int = -1, margin: int = 4) -> void:
	var fitted: Vector2i = fit(control)
	var x: int = maxi(floori((screen.x - fitted.x) / 2.0), margin)
	var y: int = top if top >= 0 else floori((screen.y - fitted.y) / 2.0)
	y = clampi(y, margin, maxi(screen.y - margin - fitted.y, margin))
	control.position = Vector2(x, y)


## The viewport size of `control`; the project's 480x270 outside the tree.
static func screen_of(control: Control) -> Vector2i:
	if control.is_inside_tree():
		return Vector2i(control.get_viewport_rect().size)
	return SCREEN

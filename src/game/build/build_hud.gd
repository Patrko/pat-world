class_name BuildHud
extends CanvasLayer
## What build mode writes on the screen (SPEC 11.5): a thin bar at the bottom, in the place
## of the hotbar, with the piece, how many the materials are good for and the keys; and a
## small label at the pointer with the price, or why the piece does not fit there. Purely
## visual: BuildMode says what to show.

const LAYER: int = 5
const MARGIN: int = 4
## The label's corner from the pointer: past the cursor and clear of the ghost's tile.
const POINTER_OFFSET: Vector2i = Vector2i(11, 12)
const KEYS: String = "{attack}: place   {secondary}: stop   {skill_1} {interact}: next   {build_menu}: menu"
const WARN_COLOR: Color = Color("ff4d4d")

var bar: PanelContainer = null
var label: PanelContainer = null
var piece_icon: TextureRect = null
var piece_name: Label = null
var piece_left: Label = null
var keys_label: KeyLabel = null
var reason_label: Label = null
var price_row: HBoxContainer = null

var _bar_shown: Array = []
var _label_shown: Array = []


func _init() -> void:
	name = "BuildHud"
	layer = LAYER
	visible = false
	bar = PanelContainer.new()
	bar.name = "Bar"
	bar.theme_type_variation = &"SmallPanel"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var row: HBoxContainer = _row(5)
	bar.add_child(row)
	piece_icon = _icon()
	row.add_child(piece_icon)
	piece_name = _text(&"LabelHighlight")
	row.add_child(piece_name)
	piece_left = _text(&"")
	row.add_child(piece_left)
	keys_label = KeyLabel.new(KEYS, &"LabelMuted")
	keys_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(keys_label)
	label = PanelContainer.new()
	label.name = "PointerLabel"
	label.theme_type_variation = &"SmallPanel"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 0)
	label.add_child(column)
	reason_label = _text(&"LabelWarning")
	column.add_child(reason_label)
	price_row = _row(2)
	column.add_child(price_row)


static func _row(gap: int) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", gap)
	return row


static func _icon() -> TextureRect:
	var icon: TextureRect = TextureRect.new()
	icon.custom_minimum_size = Vector2(16, 16)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


static func _text(variation: StringName) -> Label:
	var text: Label = Label.new()
	text.theme_type_variation = variation
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return text


## The bar for piece `id` with `left` more to place.
func show_bar(id: StringName, left: int) -> void:
	var now: Array = [id, left]
	if now != _bar_shown:
		_bar_shown = now
		piece_icon.texture = UiAssets.item_icon(icon_of(id))
		piece_name.text = BuildTexts.name_of(id)
		piece_left.text = left_text(left)
		piece_left.theme_type_variation = &"LabelWarning" if left <= 0 else &""
	var screen: Vector2i = _screen()
	var fitted: Vector2i = Vector2i(bar.get_combined_minimum_size())
	bar.size = Vector2(fitted)
	bar.position = Vector2(floori((screen.x - fitted.x) / 2.0), screen.y - MARGIN - fitted.y)


static func left_text(left: int) -> String:
	return "none left" if left <= 0 else ("999+ left" if left > 999 else "%d left" % left)


## The label at `pointer` (screen pixels): `reason` (player's words, "" = it fits) and the
## price, [{icon, need, missing}].
func show_label(pointer: Vector2i, reason: String, price: Array[Dictionary]) -> void:
	var now: Array = [reason, price]
	if now != _label_shown:
		_label_shown = now
		reason_label.text = reason
		reason_label.visible = not reason.is_empty()
		for child: Node in price_row.get_children():
			price_row.remove_child(child)
			child.queue_free()
		for cost: Dictionary in price:
			var icon: TextureRect = _icon()
			icon.texture = UiAssets.item_icon(SerialUtil.to_string_name(cost["icon"]))
			price_row.add_child(icon)
			var need: Label = _text(&"LabelWarning" if cost["missing"] else &"")
			need.text = str(cost["need"])
			price_row.add_child(need)
		price_row.visible = not price.is_empty()
	var fitted: Vector2i = Vector2i(label.get_combined_minimum_size())
	label.size = Vector2(fitted)
	label.position = Vector2(label_position(pointer, fitted, _screen(), int(bar.position.y)))
	label.visible = true


func hide_label() -> void:
	label.visible = false


## Where the label goes: right below the pointer, on its other side at the edges of the
## screen and above the bar.
static func label_position(pointer: Vector2i, fitted: Vector2i, screen: Vector2i, bar_top: int) -> Vector2i:
	var at: Vector2i = pointer + POINTER_OFFSET
	if at.x + fitted.x > screen.x - 2:
		at.x = pointer.x - POINTER_OFFSET.x + 4 - fitted.x
	if at.y + fitted.y > bar_top - 2:
		at.y = pointer.y - POINTER_OFFSET.y + 4 - fitted.y
	return Vector2i(clampi(at.x, 2, maxi(screen.x - fitted.x - 2, 2)), clampi(at.y, 2, maxi(screen.y - fitted.y - 2, 2)))


static func icon_of(id: StringName) -> StringName:
	var def: StructureDef = ContentDB.structure(id)
	return id if def == null else ItemInfo.icon_of(def.item_id)


func _screen() -> Vector2i:
	return Vector2i(get_viewport().get_visible_rect().size) if is_inside_tree() else Vector2i(480, 270)

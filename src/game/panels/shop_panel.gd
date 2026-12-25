class_name ShopPanel
extends GamePanel
## Trade window (task 19a, SPEC 4.11): buy from and sell to the NPC the local player
## talked to. View only: shows ShopModel.view() and asks for a TradeCommand
## (command_requested) when a button is pressed; PanelManager opens it on shop_opened
## and closes it when the NPC is gone or out of trade range.
##
## Layout: the NPC's portrait, its name as the title with the friendship hearts and what
## they are worth under it, and the player's coins (coin icon + count) on the right; two
## columns, Buy and Sell, each a scrolling list (LIST_ROWS rows tall) of
## rows: item icon, name (muted in Sell when none is held), in Sell the count held
## ("x7", muted), the price per item (coin icon + number; in Buy health red when the
## coins do not cover one; for a friend the normal price struck through before it), and the
## x1 / x5 buttons (ShopModel.COUNTS), disabled when
## Trading.check() fails. The muted hint line at the bottom tells what the hovered
## button does ("Buy 5 Arrows for 10 coins") or, when it is disabled, why ("Not enough
## coins"); disabled buttons carry the reason as their tooltip too.
## bind() runs every tick; rows are updated in place while the shop's entries stay the
## same (a purchase never rebuilds the lists or loses the hover). The Sell column starts with
## what the player holds; its order is made when the window opens (start()) and stays.

const COIN_ICON: Texture2D = preload("res://assets/placeholder/ui/icon_coin.png")
const LIST_ROWS: int = 8
const ROW_HEIGHT: int = 16
const ROW_GAP: int = 1
const ICON_SIZE: int = 16
const NAME_WIDTH: int = 86
const HAVE_WIDTH: int = 18
const PRICE_WIDTH: int = 18
## Buy rows: name and struck-through price share the room of the Sell rows' name and count.
const OLD_PRICE_WIDTH: int = 20
const COLUMN_GAP: int = 6
const HINT_IDLE: String = "Hover a button to see the trade"

var portrait: PortraitBox = null
var title_label: Label = null
var hearts: HeartsRow = null
var hearts_label: Label = null
var coins_label: Label = null
var hint_label: Label = null
## Per column (true = Buy): its rows container.
var lists: Dictionary[bool, VBoxContainer] = {}
## Row key ("b<entry>" / "s<entry>") -> {row: HBoxContainer, name, have, price: Label,
## buttons: Array[Button]}.
var row_widgets: Dictionary[String, Dictionary] = {}

var _npc: int = 0
var _view: Dictionary = {}
var _rows_key: Array = []
## Entries of the Sell column from top to bottom; made at the first bind() after start().
var _sell_order: Array[int] = []
var _is_new: bool = true
## Hovered button: [row key, count]; empty = none.
var _hover: Array = []


func _init() -> void:
	name = "ShopPanel"
	mouse_filter = MOUSE_FILTER_STOP
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 2)
	add_child(column)
	column.add_child(_build_header())
	var body: HBoxContainer = HBoxContainer.new()
	body.name = "Body"
	body.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_theme_constant_override(&"separation", COLUMN_GAP)
	column.add_child(body)
	body.add_child(_build_column(true))
	body.add_child(_build_column(false))
	hint_label = _label(HINT_IDLE, &"LabelMuted")
	hint_label.name = "Hint"
	hint_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
	column.add_child(hint_label)


func _build_header() -> Control:
	var header: HBoxContainer = HBoxContainer.new()
	header.name = "Header"
	header.mouse_filter = MOUSE_FILTER_IGNORE
	header.add_theme_constant_override(&"separation", COLUMN_GAP)
	portrait = PortraitBox.new()
	header.add_child(portrait)
	var who: VBoxContainer = VBoxContainer.new()
	who.name = "Who"
	who.mouse_filter = MOUSE_FILTER_IGNORE
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	who.size_flags_horizontal = SIZE_EXPAND_FILL
	who.add_theme_constant_override(&"separation", 1)
	header.add_child(who)
	title_label = _label("", &"LabelTitle")
	title_label.name = "Title"
	who.add_child(title_label)
	hearts = HeartsRow.new()
	hearts.size_flags_horizontal = SIZE_SHRINK_BEGIN
	who.add_child(hearts)
	hearts_label = _label("", &"LabelMuted")
	hearts_label.name = "HeartsText"
	who.add_child(hearts_label)
	var coins: HBoxContainer = HBoxContainer.new()
	coins.name = "CoinsBox"
	coins.mouse_filter = MOUSE_FILTER_IGNORE
	coins.size_flags_vertical = SIZE_SHRINK_BEGIN
	coins.add_theme_constant_override(&"separation", 2)
	header.add_child(coins)
	coins.add_child(_label("Coins", &"LabelMuted"))
	coins.add_child(_coin_icon())
	coins_label = _label("0", &"")
	coins_label.name = "Coins"
	coins.add_child(coins_label)
	return header


func _build_column(buy: bool) -> Control:
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Buy" if buy else "Sell"
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 1)
	column.add_child(_label("Buy" if buy else "Sell", &"LabelHighlight"))
	var well: PanelContainer = PanelContainer.new()
	well.name = "Well"
	well.theme_type_variation = &"InsetPanel"
	well.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(well)
	# The content sets the width (no horizontal scrolling); the bar always shows, so
	# both columns line up whether or not their list scrolls.
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll.focus_mode = FOCUS_NONE
	scroll.custom_minimum_size = Vector2(0, LIST_ROWS * ROW_HEIGHT + (LIST_ROWS - 1) * ROW_GAP)
	well.add_child(scroll)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override(&"separation", ROW_GAP)
	scroll.add_child(rows)
	lists[buy] = rows
	return column


## Shows the shop of NPC entity `npc_entity_id` (bind() fills it).
func set_npc(npc_entity_id: int) -> void:
	if npc_entity_id == _npc:
		return
	_npc = npc_entity_id
	_view = {}
	_rows_key = []
	_hover = []
	start()


## The window opens: the Sell column is put in order again, from its top.
func start() -> void:
	_is_new = true


## NPC entity whose shop is shown.
func npc() -> int:
	return _npc


## The view shown (ShopModel.view()).
func view() -> Dictionary:
	return _view


func bind(state: GameState) -> void:
	var shop_view: Dictionary = {} if state == null else ShopModel.view(state, player_id, _npc)
	if not shop_view.is_empty():
		if _is_new:
			_is_new = false
			_sell_order = ShopModel.sell_order(shop_view["sell"])
			(lists[false].get_parent() as ScrollContainer).scroll_vertical = 0
		shop_view["sell"] = ShopModel.ordered(shop_view["sell"], _sell_order)
	if shop_view == _view:
		return
	_view = shop_view
	portrait.show_face(SerialUtil.to_string_name(_view.get("npc_id")), SerialUtil.to_string_name(_view.get("mood")))
	hearts.set_friend(SerialUtil.to_string_name(_view.get("npc_id")), SerialUtil.to_int(_view.get("points"), 0))
	hearts_label.text = hearts.info()
	title_label.text = str(_view.get("title", ""))
	coins_label.text = str(SerialUtil.to_int(_view.get("coins"), 0))
	var key: Array = []
	for buy: bool in [true, false]:
		for shop_row: Dictionary in _view.get("buy" if buy else "sell", []):
			key.append(_row_key(shop_row))
	if key != _rows_key:
		_rows_key = key
		_rebuild_rows()
	for buy: bool in [true, false]:
		for shop_row: Dictionary in _view.get("buy" if buy else "sell", []):
			_update_row(shop_row)
	_update_hint()


## Moves the face and the hearts on by `delta` seconds (every frame).
func advance(delta: float) -> void:
	portrait.advance(delta, false)
	hearts.advance(delta)


## The button of row `row_key` for `count`, or null.
func button(row_key: String, count: int) -> Button:
	if not row_widgets.has(row_key):
		return null
	var buttons: Array = row_widgets[row_key]["buttons"]
	var index: int = ShopModel.COUNTS.find(count)
	return buttons[index] if index >= 0 and index < buttons.size() else null


## Row key of a ShopModel row: "b<entry>" in Buy, "s<entry>" in Sell.
static func _row_key(shop_row: Dictionary) -> String:
	return "%s%d" % ["b" if shop_row["buy"] else "s", shop_row["entry"]]


## The shown row of `row_key`, or {}.
func _row_of(row_key: String) -> Dictionary:
	for buy: bool in [true, false]:
		for shop_row: Dictionary in _view.get("buy" if buy else "sell", []):
			if _row_key(shop_row) == row_key:
				return shop_row
	return {}


func _rebuild_rows() -> void:
	for rows: VBoxContainer in lists.values():
		for child: Node in rows.get_children():
			rows.remove_child(child)
			child.queue_free()
	row_widgets.clear()
	_hover = []
	for buy: bool in [true, false]:
		for shop_row: Dictionary in _view.get("buy" if buy else "sell", []):
			lists[buy].add_child(_build_row(shop_row))


func _build_row(shop_row: Dictionary) -> Control:
	var row_key: String = _row_key(shop_row)
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Row_" + row_key
	row.mouse_filter = MOUSE_FILTER_PASS
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	row.add_theme_constant_override(&"separation", 2)
	var icon: TextureRect = TextureRect.new()
	icon.name = "Icon"
	icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	icon.texture = UiAssets.item_icon(SerialUtil.to_string_name(shop_row.get("icon")))
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(icon)
	# Buy rows have no held count: a friend's struck-through price and the name take its
	# room, so both columns match.
	var buy: bool = shop_row["buy"]
	var item_name: Label = _cell("", NAME_WIDTH if not buy else NAME_WIDTH + HAVE_WIDTH - OLD_PRICE_WIDTH)
	item_name.name = "Name"
	item_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
	row.add_child(item_name)
	var have: Label = _cell("", HAVE_WIDTH)
	have.name = "Have"
	have.theme_type_variation = &"LabelMuted"
	have.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	have.visible = not buy
	row.add_child(have)
	var coin: TextureRect = _coin_icon()
	row.add_child(coin)
	var old_price: OldPrice = OldPrice.new()
	old_price.custom_minimum_size = Vector2(OLD_PRICE_WIDTH, 0)
	old_price.size_flags_vertical = SIZE_SHRINK_CENTER
	old_price.visible = buy
	row.add_child(old_price)
	var price: Label = _cell("", PRICE_WIDTH)
	price.name = "Price"
	row.add_child(price)
	var buttons: Array[Button] = []
	for count: int in ShopModel.COUNTS:
		var trade: Button = Button.new()
		trade.name = "X%d" % count
		trade.text = "x%d" % count
		trade.theme_type_variation = &"SmallButton"
		trade.focus_mode = FOCUS_NONE
		trade.size_flags_vertical = SIZE_SHRINK_CENTER
		trade.pressed.connect(_on_trade_pressed.bind(row_key, count))
		trade.mouse_entered.connect(_on_button_hover.bind(row_key, count, true))
		trade.mouse_exited.connect(_on_button_hover.bind(row_key, count, false))
		row.add_child(trade)
		buttons.append(trade)
	row_widgets[row_key] = {"row": row, "name": item_name, "have": have, "price": price, "old_price": old_price,
			"buttons": buttons}
	return row


func _update_row(shop_row: Dictionary) -> void:
	var widgets: Dictionary = row_widgets.get(_row_key(shop_row), {})
	if widgets.is_empty():
		return
	var buy: bool = shop_row["buy"]
	var have: int = SerialUtil.to_int(shop_row.get("have"), 0)
	var price: int = SerialUtil.to_int(shop_row.get("price"), 0)
	var item_name: Label = widgets["name"]
	item_name.text = str(shop_row.get("name", ""))
	item_name.theme_type_variation = &"LabelMuted" if not buy and have <= 0 else &""
	(widgets["have"] as Label).text = "x%d" % have if have > 0 and not buy else ""
	var price_label: Label = widgets["price"]
	price_label.text = str(price)
	var full: int = SerialUtil.to_int(shop_row.get("full_price"), 0)
	(widgets["old_price"] as OldPrice).text = str(full) if full > price else ""
	var short: bool = buy and SerialUtil.to_int(_view.get("coins"), 0) < price
	price_label.theme_type_variation = &"LabelWarning" if short else &""
	var buttons: Array = widgets["buttons"]
	var states: Array = shop_row.get("buttons", [])
	for i: int in mini(buttons.size(), states.size()):
		var trade: Button = buttons[i]
		var state_of: Dictionary = states[i]
		trade.disabled = not SerialUtil.to_bool(state_of.get("enabled"), false)
		trade.tooltip_text = str(state_of.get("reason", ""))


func _update_hint() -> void:
	if _hover.is_empty():
		hint_label.text = HINT_IDLE
		return
	var shop_row: Dictionary = _row_of(_hover[0])
	var text: String = ShopModel.button_hint(shop_row, _hover[1]) if not shop_row.is_empty() else ""
	hint_label.text = text if not text.is_empty() else HINT_IDLE


## Shows the hint of row `row_key`'s button `count` as if hovered ("" = none).
func hover_button(row_key: String, count: int) -> void:
	_hover = [] if row_key.is_empty() else [row_key, count]
	_update_hint()


func _cell(text: String, width: int) -> Label:
	var label: Label = _label(text, &"")
	label.custom_minimum_size = Vector2(width, 0)
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	label.clip_text = true
	return label


func _coin_icon() -> TextureRect:
	var coin: TextureRect = TextureRect.new()
	coin.name = "Coin"
	coin.texture = COIN_ICON
	coin.custom_minimum_size = Vector2(8, 8)
	coin.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	coin.size_flags_vertical = SIZE_SHRINK_CENTER
	coin.mouse_filter = MOUSE_FILTER_IGNORE
	return coin


func _on_trade_pressed(row_key: String, count: int) -> void:
	var shop_row: Dictionary = _row_of(row_key)
	if shop_row.is_empty():
		return
	command_requested.emit(ShopModel.trade_command(shop_row, count, _npc, player_id))


func _on_button_hover(row_key: String, count: int, inside: bool) -> void:
	if inside:
		hover_button(row_key, count)
	elif not _hover.is_empty() and _hover[0] == row_key and _hover[1] == count:
		hover_button("", 0)

class_name FriendsPanel
extends PanelContainer
## The pause menu's co-op screen (task 27b), after GameServer.role:
## - offline "Open to friends": the own name, what opening does, Open world and Back;
## - host "Friends": the friend code (FriendCodeBox), the addresses for friends on the same
##   Wi-Fi (LanAddresses, each with Copy), the players (colour dot, name, "you" / ping / "joining", Remove), Close world and Back;
## - client "Friends": only the players and Back.
## Removing a friend, and closing the world while friends are inside, ask first through
## ask_requested; the pause menu owns the dialog and answers by calling the given Callable.
##
## Addresses come from IP.get_local_addresses() (this computer's own list; nothing is
## looked up or sent) and go to the clipboard only on a click on Copy. `address_source`,
## `clipboard`, `server` and `settings_node` are replaced in tests and previews. Names are
## other people's text: plain labels, cut to their column.

signal back_requested
## Ask `text` with a `confirm_text` button; call `on_yes` when the answer is yes.
signal ask_requested(text: String, confirm_text: String, on_yes: Callable)

const TITLE_CLOSED: String = "Open to friends"
const TITLE_OPEN: String = "Friends"
const NAME_LABEL: String = "Your name"
const OPEN_HINT: String = "Up to 3 friends can join while your world is open. Windows may ask for permission: choose Allow."
const NO_ADDRESS: String = "No network found."
const TRUST_HINT: String = "Only share this with people you trust."
const COPY_TEXT: String = "Copy"
const COPIED_TEXT: String = "Copied"
const REMOVE_TEXT: String = "Remove"
const CLOSE_QUESTION: String = "Close the world? Your friends will be disconnected."
const REMOVE_QUESTION: String = "Remove %s from the world?"
const TEXT_WIDTH: int = 212
const LABEL_WIDTH: int = 48
const BUTTON_WIDTH: int = 72
const ADDRESS_LABEL_WIDTH: int = 68
const SMALL_BUTTON_WIDTH: int = 42
const NOTE_WIDTH: int = 40
const COPIED_SECONDS: float = 1.2
const REFRESH_SECONDS: float = 1.0
## Every how many refreshes the addresses are read again (the Wi-Fi came meanwhile).
const ADDRESS_REFRESHES: int = 5


## One player line: colour dot, name, note, and Remove for the host's friends.
class PlayerLine:
	extends HBoxContainer
	var player_id: int = 0
	var dot: TextureRect = null
	var name_label: Label = null
	var note_label: Label = null
	var remove_button: Button = null

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		add_theme_constant_override(&"separation", 4)
		dot = TextureRect.new()
		dot.name = "Dot"
		dot.mouse_filter = MOUSE_FILTER_IGNORE
		dot.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		add_child(dot)
		name_label = MenuUi.label("")
		name_label.name = "Name"
		name_label.size_flags_horizontal = SIZE_EXPAND_FILL
		name_label.size_flags_vertical = SIZE_SHRINK_CENTER
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
		add_child(name_label)
		note_label = MenuUi.label("", &"LabelMuted")
		note_label.name = "Note"
		note_label.custom_minimum_size = Vector2(NOTE_WIDTH, 0)
		note_label.size_flags_vertical = SIZE_SHRINK_CENTER
		note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(note_label)
		remove_button = MenuUi.button(REMOVE_TEXT, SMALL_BUTTON_WIDTH)
		remove_button.theme_type_variation = &"SmallButton"
		add_child(remove_button)


## The game server (GameServer unless set), and GameSettings unless set.
var server: Node = null
var settings_node: Node = null
## () -> PackedStringArray: the addresses of this computer.
var address_source: Callable = IP.get_local_addresses
## (text: String) -> void
var clipboard: Callable = DisplayServer.clipboard_set

var title: Label = null
var closed_box: VBoxContainer = null
var name_field: LineEdit = null
var error_label: Label = null
var open_button: Button = null
var code_box: FriendCodeBox = null
var address_box: VBoxContainer = null
var address_rows: VBoxContainer = null
var no_address_label: Label = null
var player_rows: VBoxContainer = null
var trust_label: Label = null
var close_button: Button = null
var back_button: Button = null
## Shown addresses: LanAddresses.pick().
var addresses: Array[Dictionary] = []

var _role: StringName = &""
var _refresh_left: float = 0.0
var _refreshes: int = 0
## Copy buttons showing "Copied" -> seconds left.
var _copied: Dictionary[Button, float] = {}


func _init() -> void:
	name = "FriendsPanel"
	mouse_filter = MOUSE_FILTER_STOP
	var column: VBoxContainer = MenuUi.vbox(3)
	column.name = "Column"
	column.custom_minimum_size = Vector2(TEXT_WIDTH, 0)
	add_child(column)
	title = MenuUi.label(TITLE_CLOSED, &"LabelTitle")
	column.add_child(title)
	_build_closed(column)
	_build_open(column)
	var row: HBoxContainer = MenuUi.hbox(4)
	row.name = "Buttons"
	row.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(row)
	open_button = MenuUi.button("Open world", BUTTON_WIDTH)
	open_button.pressed.connect(_on_open)
	row.add_child(open_button)
	close_button = MenuUi.button("Close world", BUTTON_WIDTH)
	close_button.pressed.connect(_on_close)
	row.add_child(close_button)
	back_button = MenuUi.button("Back", BUTTON_WIDTH)
	back_button.pressed.connect(func() -> void: back_requested.emit())
	row.add_child(back_button)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	for button: Button in _copied.keys():
		_copied[button] -= delta
		if _copied[button] <= 0.0:
			_copied.erase(button)
			button.text = COPY_TEXT
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refreshes += 1
		refresh()


## Shows the screen for the current role from the start: the remembered name, no error.
func open() -> void:
	error_label.text = ""
	name_field.text = _remembered_name()
	_refreshes = 0
	refresh()


## Updates everything shown to the server's state now (role, addresses, players).
func refresh() -> void:
	_refresh_left = REFRESH_SECONDS
	var game: Node = _server()
	var role: StringName = GameServer.ROLE_OFFLINE if game == null else StringName(game.get(&"role"))
	var changed: bool = role != _role
	_role = role
	var hosting: bool = role == GameServer.ROLE_HOST
	title.text = TITLE_CLOSED if role == GameServer.ROLE_OFFLINE else TITLE_OPEN
	closed_box.visible = role == GameServer.ROLE_OFFLINE
	error_label.visible = closed_box.visible and not error_label.text.is_empty()
	open_button.visible = closed_box.visible
	var on_button: bool = code_box.button.is_inside_tree() and code_box.button.has_focus()
	code_box.show_status(game.call(&"friend_code_status") if hosting and game.has_method(&"friend_code_status") else {})
	if on_button and not code_box.button.is_visible_in_tree():
		_focus(back_button)
	address_box.visible = hosting
	trust_label.visible = hosting
	close_button.visible = hosting
	player_rows.visible = role != GameServer.ROLE_OFFLINE
	if hosting and (changed or _refreshes % ADDRESS_REFRESHES == 0):
		_show_addresses(LanAddresses.pick(address_source.call(), int(game.call(&"host_port"))))
	if player_rows.visible:
		_show_players(game)
	reset_size()


## The control to focus when the screen opens or the world was opened or closed.
func focus_target() -> Control:
	if _role == GameServer.ROLE_OFFLINE:
		return name_field if name_field.text.strip_edges().is_empty() else open_button
	if _role == GameServer.ROLE_HOST and code_box.visible:
		return code_box.button if code_box.button.visible else back_button
	if _role == GameServer.ROLE_HOST and address_rows.get_child_count() > 0:
		return copy_button(0)
	return back_button


## The Copy button of address row `index`; null for none.
func copy_button(index: int) -> Button:
	if index < 0 or index >= address_rows.get_child_count():
		return null
	return address_rows.get_child(index).get_node(^"Copy") as Button


## The line of player `player_id`; null for none.
func player_line(player_id: int) -> PlayerLine:
	for child: Node in player_rows.get_children():
		var line: PlayerLine = child as PlayerLine
		if line != null and line.player_id == player_id and not line.is_queued_for_deletion():
			return line
	return null


## Friends of the host in the world or on their way in.
static func friend_count(game: Node) -> int:
	if game == null or StringName(game.get(&"role")) != GameServer.ROLE_HOST:
		return 0
	var players: Array[Dictionary] = game.call(&"player_list")
	return maxi(players.size() - 1, 0)


func _build_closed(column: VBoxContainer) -> void:
	closed_box = MenuUi.vbox(3)
	closed_box.name = "Closed"
	column.add_child(closed_box)
	var row: HBoxContainer = MenuUi.hbox(4)
	closed_box.add_child(row)
	var caption: Label = MenuUi.label(NAME_LABEL)
	caption.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	caption.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(caption)
	name_field = LineEdit.new()
	name_field.name = "Name"
	name_field.size_flags_horizontal = SIZE_EXPAND_FILL
	PlayerNames.set_up_field(name_field)
	name_field.context_menu_enabled = false
	name_field.keep_editing_on_text_submit = true
	name_field.text_submitted.connect(func(_text: String) -> void: _on_open())
	row.add_child(name_field)
	closed_box.add_child(_wrapped(OPEN_HINT, &"LabelMuted"))
	error_label = MenuUi.label("", &"LabelWarning")
	error_label.name = "Error"
	column.add_child(error_label)


func _build_open(column: VBoxContainer) -> void:
	code_box = FriendCodeBox.new(TEXT_WIDTH)
	code_box.clipboard = func(text: String) -> void: clipboard.call(text)
	code_box.retry_requested.connect(_on_retry_code)
	column.add_child(code_box)
	address_box = MenuUi.vbox(2)
	address_box.name = "Addresses"
	column.add_child(address_box)
	address_rows = MenuUi.vbox(2)
	address_rows.name = "Rows"
	address_box.add_child(address_rows)
	no_address_label = MenuUi.label(NO_ADDRESS, &"LabelMuted")
	address_box.add_child(no_address_label)
	player_rows = MenuUi.vbox(2)
	player_rows.name = "Players"
	column.add_child(player_rows)
	trust_label = _wrapped(TRUST_HINT, &"LabelMuted")
	column.add_child(trust_label)


static func _wrapped(text: String, variation: StringName) -> Label:
	return MenuUi.label(TextWrap.wrap(text, TextWrap.theme_font(), TextWrap.theme_font_size(), TEXT_WIDTH), variation)


func _show_addresses(picked: Array[Dictionary]) -> void:
	no_address_label.visible = picked.is_empty()
	address_rows.visible = not picked.is_empty()
	if picked == addresses and address_rows.get_child_count() == picked.size():
		return
	addresses = picked
	_copied.clear()
	for old: Node in address_rows.get_children():
		address_rows.remove_child(old)
		old.queue_free()
	for entry: Dictionary in picked:
		var row: HBoxContainer = MenuUi.hbox(4)
		var caption: Label = MenuUi.label(str(entry["label"]), &"LabelMuted")
		caption.custom_minimum_size = Vector2(ADDRESS_LABEL_WIDTH, 0)
		caption.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(caption)
		var address: Label = MenuUi.label(str(entry["address"]), &"LabelHighlight")
		address.name = "Address"
		address.size_flags_horizontal = SIZE_EXPAND_FILL
		address.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(address)
		var copy: Button = MenuUi.button(COPY_TEXT, SMALL_BUTTON_WIDTH)
		copy.theme_type_variation = &"SmallButton"
		copy.pressed.connect(_on_copy.bind(copy, str(entry["address"])))
		row.add_child(copy)
		address_rows.add_child(row)


## Keeps the lines of players that stay, so the keyboard focus on a Remove button does too.
func _show_players(game: Node) -> void:
	var players: Array[Dictionary] = game.call(&"player_list")
	var state: GameState = game.get(&"state") as GameState
	var hosting: bool = _role == GameServer.ROLE_HOST
	var shown: Array[int] = []
	for i: int in players.size():
		var entry: Dictionary = players[i]
		var id: int = entry["id"]
		shown.append(id)
		var line: PlayerLine = player_line(id)
		if line == null:
			line = PlayerLine.new()
			line.player_id = id
			line.remove_button.pressed.connect(_on_remove.bind(id))
			player_rows.add_child(line)
		player_rows.move_child(line, i)
		var joining: bool = entry["stage"] == &"joining"
		line.dot.texture = UiAssets.map_marker(PlayerLook.marker(_color_of(state, id)))
		line.dot.self_modulate = Color(1.0, 1.0, 1.0, 0.5 if joining else 1.0)
		line.name_label.text = PlayerNames.shown(str(entry["name"]))
		line.note_label.text = CoopTexts.player_note(entry, hosting)
		line.remove_button.visible = hosting and not bool(entry["local"])
	for child: Node in player_rows.get_children():
		var line: PlayerLine = child as PlayerLine
		if line != null and not shown.has(line.player_id):
			_drop_line(line)


## Takes a player's line away; the focus on its button moves to Back.
func _drop_line(line: PlayerLine) -> void:
	var had_focus: bool = line.remove_button.is_inside_tree() and line.remove_button.has_focus()
	player_rows.remove_child(line)
	line.queue_free()
	if had_focus and back_button.is_visible_in_tree():
		back_button.grab_focus()


## The colour of player `id`; for one still joining, the one it will get.
static func _color_of(state: GameState, id: int) -> int:
	var ids: Array[int] = PlayerLook.ids_in(state)
	if not ids.has(id):
		ids.append(id)
	return PlayerLook.color_indices(ids).get(id, 0)


func _on_open() -> void:
	var game: Node = _server()
	if game == null or _role != GameServer.ROLE_OFFLINE:
		return
	var player_name: String = SettingsModel.valid_name(name_field.text)
	var reason: StringName = NetProtocol.REASON_NAME
	if not player_name.is_empty():
		reason = game.call(&"host_open", NetProtocol.DEFAULT_PORT, player_name)
	if reason.is_empty():
		var node: Node = _settings()
		if node != null:
			node.call(&"remember_coop", player_name, "")
	error_label.text = TextWrap.wrap(CoopTexts.open_error_text(reason), TextWrap.theme_font(),
			TextWrap.theme_font_size(), TEXT_WIDTH)
	_refreshes = 0
	refresh()
	_focus(name_field if player_name.is_empty() else focus_target())


func _on_retry_code() -> void:
	var game: Node = _server()
	if game != null:
		game.call(&"retry_friend_code")
	refresh()


func _on_close() -> void:
	if friend_count(_server()) > 0:
		ask_requested.emit(CLOSE_QUESTION, "Close", _close_world)
	else:
		_close_world()


func _close_world() -> void:
	var game: Node = _server()
	if game != null:
		game.call(&"host_close")
	refresh()
	_focus(focus_target())


func _on_remove(player_id: int) -> void:
	var line: PlayerLine = player_line(player_id)
	if line != null:
		ask_requested.emit(REMOVE_QUESTION % line.name_label.text, REMOVE_TEXT, _remove.bind(player_id))


func _remove(player_id: int) -> void:
	var game: Node = _server()
	if game != null:
		game.call(&"host_remove", player_id)
	refresh()
	_focus(back_button)


func _on_copy(button: Button, address: String) -> void:
	clipboard.call(address)
	button.text = COPIED_TEXT
	_copied[button] = COPIED_SECONDS


func _focus(control: Control) -> void:
	if control != null and control.is_inside_tree() and control.is_visible_in_tree():
		control.grab_focus()


## The name used last in co-op, else the player's in this world.
func _remembered_name() -> String:
	var node: Node = _settings()
	var settings: SettingsModel = null if node == null else node.get(&"settings") as SettingsModel
	if settings != null and not settings.coop_name.is_empty():
		return PlayerNames.typed(settings.coop_name)
	var game: Node = _server()
	var state: GameState = null if game == null else game.get(&"state") as GameState
	if state == null or not state.players.has(GameState.OWNER_ID):
		return ""
	return PlayerNames.typed(state.players[GameState.OWNER_ID].name)


func _server() -> Node:
	if server != null:
		return server
	return GameServer if is_instance_valid(GameServer) else null


func _settings() -> Node:
	if settings_node != null:
		return settings_node
	return GameSettings if is_instance_valid(GameSettings) else null

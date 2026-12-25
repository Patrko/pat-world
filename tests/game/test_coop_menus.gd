extends TestCase
## The co-op screens (task 27b) off the tree, on real servers over 127.0.0.1 (CoopFixture):
## the pause menu's items for each role and its questions, the Friends screen closed and
## open, Remove and Copy, and the Join Game screen while idle, joining and refused.

const GameSettingsScript: GDScript = preload("res://src/game/autoload/game_settings.gd")

var _coop: CoopFixture = null
var _menu: PauseMenu = null
var _settings: Node = null
var _copied: Array[String] = []
var _found: PackedStringArray = PackedStringArray()


func before_each() -> void:
	_coop = CoopFixture.new()
	_settings = GameSettingsScript.new()
	_settings.set("path", _coop.folder.path_join("settings.cfg"))
	_found = PackedStringArray(["127.0.0.1", "192.168.1.20", "100.101.102.103"])
	_copied.clear()


func after_each() -> void:
	if _menu != null:
		_menu.free()
	_settings.free()
	_coop.close()


## The pause menu of `server`, open.
func _open_menu(server: Node) -> FriendsPanel:
	_menu = PauseMenu.new()
	_menu.server = server
	_menu.settings_node = _settings
	var panel: FriendsPanel = _menu.friends_panel
	panel.address_source = func() -> PackedStringArray: return _found
	panel.clipboard = func(text: String) -> void: _copied.append(text)
	_menu.pause()
	return panel


## The texts of the items shown, top to bottom.
func _items() -> Array[String]:
	var out: Array[String] = []
	for action: StringName in PauseMenu.ACTIONS:
		if action == PauseMenu.ACTION_DIFFICULTY:
			if _menu.difficulty_row.visible:
				out.append("Difficulty: %s" % _menu.buttons[action].text)
		elif _menu.buttons[action].visible:
			out.append(_menu.buttons[action].text)
	return out


func _open_world(panel: FriendsPanel, player_name: String) -> void:
	_menu.handle_action(PauseMenu.ACTION_FRIENDS)
	panel.name_field.text = player_name
	panel.open_button.pressed.emit()


func test_items_of_a_client() -> void:
	var ann: Node = _coop.join("Ann")
	var panel: FriendsPanel = _open_menu(ann)
	assert_eq(_items(), ["Resume", "Friends", "Settings", "Leave game", "Quit game"] as Array[String], "no Save")
	assert_true(_menu.difficulty_label.visible, "a plain line: the friend's world has a difficulty too")
	assert_eq(_menu.difficulty_label.text, "Difficulty: Normal")
	_menu.handle_action(PauseMenu.ACTION_DIFFICULTY)
	_menu.difficulty_row.after_button.pressed.emit()
	assert_eq(_menu.buttons[PauseMenu.ACTION_DIFFICULTY].text, "Normal", "only the host changes it")
	CoopFixture.state_of(ann).world.events.difficulty = Difficulty.HARD
	_menu._process(0.0)
	assert_eq(_menu.difficulty_label.text, "Difficulty: Hard", "the host changed it while the menu is open")
	CoopFixture.state_of(ann).world.events.difficulty = Difficulty.NORMAL
	assert_eq(_menu.title_label.text, "Menu")
	assert_true(_menu.running_label.visible)
	assert_eq(_menu.running_label.text, "The world keeps running")
	var tick: int = CoopFixture.state_of(ann).tick
	_coop.pump(20)
	assert_true(CoopFixture.state_of(ann).tick > tick, "and it does")
	_menu.handle_action(PauseMenu.ACTION_FRIENDS)
	assert_eq(panel.title.text, "Friends")
	assert_true(panel.player_rows.visible and panel.back_button.visible)
	for hidden: Control in [panel.closed_box, panel.open_button, panel.close_button, panel.address_box, panel.trust_label]:
		assert_false(hidden.visible, "a client only sees the list: %s" % hidden.name)
	assert_eq(panel.player_line(2).note_label.text, "you")
	assert_eq(panel.player_line(1).name_label.text, "Host")
	assert_false(panel.player_line(1).remove_button.visible, "and removes nobody")


func test_items_alone_and_open() -> void:
	_coop.host.call("host_close")
	_coop.pump(2)
	var panel: FriendsPanel = _open_menu(_coop.host)
	assert_eq(_items(), ["Resume", "Save", "Open to friends", "Settings", "Difficulty: Normal", "Quit to menu", "Quit game"] as Array[String])
	assert_eq(_menu.title_label.text, "Paused")
	assert_false(_menu.running_label.visible, "alone the world stands still")
	_menu.handle_action(PauseMenu.ACTION_FRIENDS)
	assert_eq(panel.title.text, "Open to friends")
	assert_true(panel.closed_box.visible and panel.open_button.visible)
	assert_false(panel.player_rows.visible or panel.address_box.visible or panel.close_button.visible)
	_menu.handle_escape()
	assert_eq(_menu.screen, PauseMenu.SCREEN_PAUSE, "Esc goes back one screen")


func test_items_of_a_host() -> void:
	_open_menu(_coop.host)
	assert_eq(_items(), ["Resume", "Save", "Friends", "Settings", "Difficulty: Normal", "Quit to menu", "Quit game"] as Array[String])
	assert_eq(_menu.title_label.text, "Menu")
	assert_true(_menu.running_label.visible)
	var tick: int = CoopFixture.state_of(_coop.host).tick
	_coop.pump(5)
	assert_true(CoopFixture.state_of(_coop.host).tick > tick, "the open world runs behind the menu")


func test_open_the_world_and_close_it() -> void:
	_coop.host.call("host_close")
	_coop.pump(2)
	var panel: FriendsPanel = _open_menu(_coop.host)
	_open_world(panel, "   ")
	assert_eq(_coop.host.get("role"), GameServer.ROLE_OFFLINE)
	assert_eq(panel.error_label.text.replace("\n", " "), "Pick a name with 1 to 16 letters.")
	# The usual port may be taken by a running game, so only the outcome is checked against it.
	panel.name_field.text = " Pat "
	panel.open_button.pressed.emit()
	if _coop.host.get("role") == GameServer.ROLE_OFFLINE:
		assert_true(panel.error_label.visible and panel.error_label.text.begins_with("The world could not"))
		assert_eq(_coop.host.call("host_open", 0, "Pat", 4), &"")
		panel.refresh()
	assert_eq(panel.title.text, "Friends")
	assert_false(panel.error_label.visible)
	assert_true(panel.address_box.visible and panel.trust_label.visible and panel.close_button.visible)
	assert_false(panel.open_button.visible or panel.closed_box.visible)
	assert_eq(panel.address_rows.get_child_count(), 2, "Tailscale and same network")
	var port: int = _coop.host.call("host_port")
	assert_eq(panel.addresses[1], {"label": "Tailscale", "address": LanAddresses.with_port("100.101.102.103", port)})
	_coop.pump(2)
	assert_eq(CoopFixture.state_of(_coop.host).players[1].name, "Pat", "cleaned")
	panel.close_button.pressed.emit()
	assert_false(_menu.confirm.is_asking(), "nobody inside: no question")
	assert_eq(_coop.host.get("role"), GameServer.ROLE_OFFLINE)
	assert_eq(panel.title.text, "Open to friends")


func _all_text(node: Node) -> String:
	var out: String = "" if not (node is Label and (node as Label).visible) else (node as Label).text + "\n"
	for child: Node in node.get_children():
		out += _all_text(child)
	return out


func test_the_friend_code() -> void:
	var tunnel: FakeTunnel = FakeTunnel.new(ProjectSettings.globalize_path(_coop.folder))
	_coop.host.call("host_close")
	_coop.pump_until(func() -> bool: return _coop.host.get("_closing_host") == null)
	_coop.host.set("make_friend_codes", true)
	_coop.host.set("new_tunnel", func() -> TunnelProcess: return tunnel)
	assert_eq(_coop.host.call("host_open", 0, "Pat"), &"")
	var panel: FriendsPanel = _open_menu(_coop.host)
	_menu.handle_action(PauseMenu.ACTION_FRIENDS)
	var box: FriendCodeBox = panel.code_box
	assert_true(box.visible and not box.code_label.visible and not box.button.visible)
	assert_true(box.note_label.text.begins_with("Making your code... 0:0"), box.note_label.text)
	assert_eq(panel.focus_target(), panel.back_button)
	tunnel.way_in = (_coop.host.call("net_host") as NetHost).socket_port()
	assert_true(_coop.pump_until(func() -> bool: return tunnel.state == TunnelProcess.State.READY))
	panel.refresh()
	assert_eq(box.code_label.text.replace("\n", ""), "one-two-three-four")
	assert_eq([box.button.text, box.send_hint.visible, box.note_label.visible], ["Copy code", true, false])
	assert_eq(panel.focus_target(), box.button)
	assert_eq(_copied, [] as Array[String], "only on the click")
	box.button.pressed.emit()
	assert_eq([_copied, box.button.text], [["one-two-three-four"], "Copied"])
	# Nowhere else.
	_menu.show_screen(PauseMenu.SCREEN_PAUSE)
	assert_eq(_all_text(_menu).count("one-two"), 1)
	# It broke: no code, and Try again.
	tunnel.dies = true
	tunnel.lines = ["ERR quick tunnel provisioning failed with status 429"]
	OS.kill(tunnel.pid())
	assert_true(_coop.pump_until(func() -> bool: return tunnel.state == TunnelProcess.State.FAILED))
	panel.refresh()
	assert_eq([box.code_label.visible, box.button.visible, box.button.text], [false, true, "Try again"])
	assert_false(_all_text(_menu).contains("one-two"))
	var starts: int = tunnel.starts
	box.button.pressed.emit()
	assert_true(_coop.pump_until(func() -> bool: return tunnel.starts > starts, 1.5))
	panel.close_button.pressed.emit()
	assert_false(box.visible)
	_coop.pump_until(func() -> bool: return _coop.host.get("_closing_host") == null)
	assert_true(tunnel.is_stopped())


func test_codes_of_every_length_fit() -> void:
	var box: FriendCodeBox = FriendCodeBox.new(FriendsPanel.TEXT_WIDTH)
	for code: String in ["a-b-c-d", "northwest-classic-tested-forums", "representations-congratulations-pharmaceuticals-understanding",
			"x".repeat(63)]:
		box.show_status({"state": GameServer.CODE_READY, "code": code, "problem": &"", "seconds": 0.0})
		assert_eq(box.code_label.text.replace("\n", ""), code)
		assert_true(box.code_label.text.count("\n") < 4, box.code_label.text)
	box.show_status({"state": GameServer.CODE_FAILED, "code": "", "problem": TunnelProgram.MISSING, "seconds": 0.0})
	assert_false(box.button.visible, "trying again would not help")
	box.show_status({})
	assert_false(box.visible)
	box.free()


func test_no_network() -> void:
	_found = PackedStringArray(["127.0.0.1", "::1"])
	var panel: FriendsPanel = _open_menu(_coop.host)
	_menu.handle_action(PauseMenu.ACTION_FRIENDS)
	assert_true(panel.no_address_label.visible)
	assert_eq(panel.no_address_label.text, "No network found.")
	assert_null(panel.copy_button(0))


func test_copy_only_on_the_click() -> void:
	var panel: FriendsPanel = _open_menu(_coop.host)
	_menu.handle_action(PauseMenu.ACTION_FRIENDS)
	panel.refresh()
	assert_eq(_copied, [] as Array[String], "nothing is copied by itself")
	var button: Button = panel.copy_button(0)
	button.pressed.emit()
	assert_eq(_copied, [LanAddresses.with_port("192.168.1.20", _coop.host.call("host_port"))] as Array[String])
	assert_eq(button.text, "Copied")
	assert_eq(panel.copy_button(1).text, "Copy")


func test_host_list_and_questions_before_friends_are_cut_off() -> void:
	var ann: Node = _coop.join("Ann")
	var panel: FriendsPanel = _open_menu(_coop.host)
	_menu.handle_action(PauseMenu.ACTION_FRIENDS)
	var line: FriendsPanel.PlayerLine = panel.player_line(2)
	assert_eq(line.name_label.text, "Ann")
	assert_true(line.note_label.text.ends_with(" ms"), line.note_label.text)
	assert_true(line.remove_button.visible)
	assert_false(panel.player_line(1).remove_button.visible, "not oneself")
	assert_eq(panel.player_line(1).note_label.text, "you")
	assert_true(line.name_label.clip_text, "a long name is cut")
	# Closing asks; no leaves everything.
	panel.close_button.pressed.emit()
	assert_true(_menu.confirm.is_asking())
	assert_true(_menu.confirm.text_label.text.replace("\n", " ").contains("Your friends will be disconnected."))
	assert_eq(_menu.handle_escape(), PauseRules.BACK, "Esc is no")
	assert_false(_menu.confirm.is_asking())
	assert_eq(_coop.host.get("role"), GameServer.ROLE_HOST)
	assert_eq(_menu.screen, PauseMenu.SCREEN_FRIENDS, "back where the question came from")
	# Quitting asks too.
	_menu.show_screen(PauseMenu.SCREEN_PAUSE)
	_menu.handle_action(PauseMenu.ACTION_QUIT_TO_MENU)
	assert_true(_menu.confirm.is_asking())
	assert_eq(_menu.confirm.text_label.text.replace("\n", " "), "Your friends will be disconnected.")
	_menu.handle_escape()
	# And closing for real cuts Ann off with the reason.
	var reasons: Array[StringName] = []
	ann.connect("connection_lost", func(reason: StringName) -> void: reasons.append(reason))
	_menu.show_screen(PauseMenu.SCREEN_FRIENDS)
	panel.close_button.pressed.emit()
	_menu.confirm.answer(true)
	assert_eq(_coop.host.get("role"), GameServer.ROLE_OFFLINE)
	_coop.pump_until(func() -> bool: return not reasons.is_empty())
	assert_eq(reasons, [&"closed"] as Array[StringName])


func test_remove_asks_first() -> void:
	var ann: Node = _coop.join("Ann")
	var panel: FriendsPanel = _open_menu(_coop.host)
	_menu.handle_action(PauseMenu.ACTION_FRIENDS)
	panel.player_line(2).remove_button.pressed.emit()
	assert_true(_menu.confirm.is_asking())
	assert_eq(_menu.confirm.text_label.text.replace("\n", " "), "Remove Ann from the world?")
	_menu.confirm.answer(false)
	_coop.pump(5)
	assert_true(CoopFixture.state_of(_coop.host).players.has(2), "no: Ann stays")
	var reasons: Array[StringName] = []
	ann.connect("connection_lost", func(reason: StringName) -> void: reasons.append(reason))
	panel.player_line(2).remove_button.pressed.emit()
	_menu.confirm.answer(true)
	_coop.pump_until(func() -> bool: return not reasons.is_empty(), 3.0)
	assert_eq(reasons, [&"kicked"] as Array[StringName], "yes: she is told")
	assert_false(CoopFixture.state_of(_coop.host).players.has(2), "and gone")
	panel.refresh()
	assert_null(panel.player_line(2))


func test_a_list_line_stays_the_same_control() -> void:
	_coop.join("Ann")
	_coop.join("Ben")
	var panel: FriendsPanel = _open_menu(_coop.host)
	_menu.handle_action(PauseMenu.ACTION_FRIENDS)
	var ann: FriendsPanel.PlayerLine = panel.player_line(2)
	panel.refresh()
	assert_true(panel.player_line(2) == ann, "so the keyboard focus on Remove stays")
	assert_eq(panel.player_rows.get_child_count(), 3)
	_coop.friends[1].call("leave")
	_coop.pump_until(func() -> bool: return not CoopFixture.state_of(_coop.host).players.has(3), 3.0)
	panel.refresh()
	assert_eq(panel.player_rows.get_child_count(), 2, "Ben's line is gone")


func test_join_panel() -> void:
	var panel: JoinPanel = JoinPanel.new()
	var asked: Array[Array] = []
	var ends: Array[String] = []
	panel.join_requested.connect(func(player_name: String, address: String) -> void: asked.append([player_name, address]))
	panel.back_requested.connect(func() -> void: ends.append("back"))
	panel.cancel_requested.connect(func() -> void: ends.append("cancel"))
	panel.open("", "")
	assert_eq(panel.name_field.max_length, 16)
	panel.join_button.pressed.emit()
	assert_eq(panel.status_label.text.replace("\n", " "), "Pick a name with 1 to 16 letters.")
	panel.name_field.text = " Ann "
	panel.address_field.text = "not right!"
	panel.join_button.pressed.emit()
	assert_eq(panel.status_label.text.replace("\n", " "), "That does not look like a code or an address.")
	assert_eq(panel.status_label.theme_type_variation, &"LabelWarning")
	assert_eq(asked, [] as Array[Array])
	panel.address_field.text = " 192.168.1.20 "
	panel.address_field.text_submitted.emit(panel.address_field.text)
	assert_eq(asked, [["Ann", "192.168.1.20"]] as Array[Array], "Enter joins")
	panel.address_field.text = "come! https://One-two-three-four.trycloudflare.com/ " + "x".repeat(100)
	panel.join_button.pressed.emit()
	assert_eq(asked.pop_back(), ["Ann", "one-two-three-four"], "the code out of whatever was pasted")
	panel.address_field.text = " 192.168.1.20 "
	panel.set_joining(true)
	panel.set_progress(&"downloading", 0.5)
	assert_eq(panel.status_label.text, "Loading the world... 40%")
	assert_eq(panel.status_label.theme_type_variation, &"")
	assert_false(panel.name_field.editable or panel.address_field.editable)
	assert_true(panel.join_button.disabled)
	assert_eq(panel.back_button.text, "Cancel")
	panel.address_field.text_submitted.emit("x")
	assert_eq(asked.size(), 1, "no second join while one runs")
	panel.back_button.pressed.emit()
	panel.set_error("That world is full.")
	assert_true(panel.name_field.editable and panel.address_field.editable)
	assert_eq([panel.name_field.text, panel.address_field.text], [" Ann ", " 192.168.1.20 "], "as typed")
	assert_eq(panel.back_button.text, "Back")
	panel.back_button.pressed.emit()
	assert_eq(ends, ["cancel", "back"] as Array[String])
	panel.free()

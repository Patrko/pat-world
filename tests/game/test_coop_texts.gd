extends TestCase
## Co-op texts and addresses (task 27b): every reason code that reaches a player has its
## text and unknown ones a harmless one, the joining progress, the player list notes, and which addresses of this
## computer are shown, in which order and with which label.


func test_every_reason_has_a_text() -> void:
	var constants: Dictionary = (NetProtocol as GDScript).get_script_constant_map()
	var checked: int = 0
	for key: String in constants:
		# REASON_LEFT: the own leaving, which no signal reports (GameServer.connection_lost).
		if key.begins_with("REASON_") and key != "REASON_LEFT":
			checked += 1
			assert_true(CoopTexts.REASON_TEXTS.has(constants[key]), "%s (%s) has a text" % [key, constants[key]])
	assert_true(checked >= 12, "found the reason constants (%d)" % checked)
	for reason: StringName in CoopTexts.REASON_TEXTS:
		var text: String = CoopTexts.reason_text(reason)
		assert_true(text.ends_with(".") or text.ends_with("?"), text)


func test_reason_texts() -> void:
	var want: Dictionary[StringName, String] = {
		&"version_mismatch": "The host has a different version of the game.",
		&"content_mismatch": "Your game files differ from the host's.",
		&"full": "That world is full.",
		&"bad_name": "Pick a name with 1 to 16 letters.",
		&"already_connected": "You are already in that world.",
		&"closed": "The host closed the world.",
		&"timeout": "The host took too long to answer.",
		&"kicked": "The host removed you from the world.",
		&"lost": "The connection was lost.",
		&"bad_data": "The connection broke. Try again.",
		&"bad_address": "That does not look like a code or an address.",
		&"no_internet": "No internet. Check your connection and try again.",
		&"code_not_found": "No world has that code. Is it right, and is the world still open?",
		&"too_slow": "The connection was too slow.",
		&"unreachable": "Nobody answered. Is the world open?",
	}
	for reason: StringName in want:
		assert_eq(CoopTexts.reason_text(reason), want[reason], str(reason))
	for odd: StringName in [&"", &"from_a_newer_version", &"[b]x[/b]"]:
		assert_eq(CoopTexts.reason_text(odd), CoopTexts.REASON_DEFAULT, "unknown: a safe text, not the code")


func test_nobody_answered_explains_the_address() -> void:
	var home: String = "Nobody answered. That only works on the same Wi-Fi. Ask for the friend code."
	for address: String in ["192.168.8.30", " 10.0.0.5 ", "172.16.0.2:24600"]:
		assert_eq(CoopTexts.join_failed_text(&"unreachable", address), home, address)
	assert_eq(CoopTexts.join_failed_text(&"unreachable", "100.101.102.103"),
			"Nobody answered. Is the world open, and Tailscale on for you both?")
	for address: String in ["my-pc", "8.8.8.8", "[fd7a::1]:24565", ""]:
		assert_eq(CoopTexts.join_failed_text(&"unreachable", address), "Nobody answered. Is the world open?", address)
	assert_eq(CoopTexts.join_failed_text(&"full", "192.168.8.30"), "That world is full.", "other reasons stay")
	for text: String in CoopTexts.REASON_TEXTS.values() + [CoopTexts.UNREACHABLE_SAME_NETWORK, CoopTexts.UNREACHABLE_TAILSCALE]:
		var lines: String = TextWrap.wrap(text, TextWrap.theme_font(), TextWrap.theme_font_size(), JoinPanel.TEXT_WIDTH)
		assert_true(lines.count("\n") < JoinPanel.STATUS_LINES, "fits the status line: " + lines)


func test_open_errors() -> void:
	assert_eq(CoopTexts.open_error_text(&""), "", "opened")
	assert_eq(CoopTexts.open_error_text(&"bad_name"), "Pick a name with 1 to 16 letters.")
	for reason: StringName in [&"port_in_use", &"no_game", &"already_open", &"odd"]:
		assert_true(CoopTexts.open_error_text(reason).begins_with("The world could not be opened."), str(reason))


func test_joining_progress_counts_up_over_both_stages() -> void:
	assert_eq(CoopTexts.joining_text(&"connecting", 0.0), "Connecting...")
	assert_eq(CoopTexts.joining_text(&"downloading", 0.0), "Loading the world... 0%")
	assert_eq(CoopTexts.joining_text(&"downloading", 1.0), "Loading the world... 80%")
	assert_eq(CoopTexts.joining_text(&"loading", 0.0), "Loading the world... 80%")
	assert_eq(CoopTexts.joining_text(&"loading", 1.0), "Loading the world... 100%")
	assert_eq(CoopTexts.joining_text(&"downloading", NAN), "Loading the world... 0%")
	assert_eq(CoopTexts.joining_text(&"downloading", 7.0), "Loading the world... 80%")


func test_player_notes() -> void:
	assert_eq(CoopTexts.player_note({"local": true, "stage": &"playing", "ping_ms": 0}, true), "you")
	assert_eq(CoopTexts.player_note({"local": false, "stage": &"playing", "ping_ms": 42}, true), "42 ms")
	assert_eq(CoopTexts.player_note({"local": false, "stage": &"playing", "ping_ms": 0}, false), "",
			"a client does not know the others' ping")
	assert_eq(CoopTexts.player_note({"local": false, "stage": &"joining", "ping_ms": 42}, true), "joining")


func _addresses(rows: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in rows:
		out.append(row["address"])
	return out


func test_address_labels() -> void:
	for address: String in ["100.64.0.0", "100.101.102.103", "100.127.255.255"]:
		assert_eq(LanAddresses.label_of(address), "Tailscale", address)
	for address: String in ["10.0.0.1", "10.255.1.2", "172.16.0.1", "172.31.255.254", "192.168.1.20"]:
		assert_eq(LanAddresses.label_of(address), "Same Wi-Fi", address)
	for address: String in ["127.0.0.1", "169.254.10.1", "0.0.0.0", "8.8.8.8", "100.63.255.255", "100.128.0.1",
			"172.15.0.1", "172.32.0.1", "192.169.1.1", "11.0.0.1", "::1", "fe80::1", "fd7a:115c:a1e0::1",
			"0:0:0:0:0:0:0:1", "", "192.168.1", "192.168.1.20.5", "192.168.1.256", "192.168.1.-1", "192.168.a.1",
			"::ffff:192.168.1.20", " 10.0.0.1"]:
		assert_eq(LanAddresses.label_of(address), "", "\"%s\" is not shown" % address)


func test_friend_code_texts() -> void:
	assert_eq(CoopTexts.code_making_text(0.4), "Making your code... 0:00\nThis can take a few minutes. Play on!")
	assert_true(CoopTexts.code_making_text(683.0).begins_with("Making your code... 11:23"))
	for problem: StringName in [TunnelProcess.OFFLINE, TunnelProcess.BUSY, TunnelProgram.BLOCKED, TunnelProgram.DAMAGED,
			TunnelProgram.MISSING] as Array[StringName]:
		assert_true(CoopTexts.CODE_PROBLEMS.has(problem), str(problem))
	for odd: StringName in [TunnelProcess.FAILED, &"odd", &""]:
		assert_eq(CoopTexts.code_problem_text(odd), CoopTexts.CODE_PROBLEM_DEFAULT)
	assert_eq([CoopTexts.can_retry_code(TunnelProcess.OFFLINE), CoopTexts.can_retry_code(TunnelProgram.BLOCKED),
			CoopTexts.can_retry_code(TunnelProgram.MISSING)], [true, true, false])


func test_news_about_the_code_never_shows_it() -> void:
	var news: CoopNews = CoopNews.new()
	var status: Dictionary = {"state": GameServer.CODE_MAKING, "code": "", "problem": &"", "seconds": 0.0}
	news.friend_code_changed(status)
	assert_eq(news.lines(), [] as Array[String])
	news.friend_code_changed(status.merged({"state": GameServer.CODE_FAILED, "problem": TunnelProcess.OFFLINE}, true))
	news.friend_code_changed(status)
	news.friend_code_changed(status.merged({"state": GameServer.CODE_FAILED, "problem": TunnelProcess.OFFLINE}, true))
	assert_eq(news.lines(), ["Could not make a friend code"] as Array[String], "once, not at every try")
	news.friend_code_changed(status.merged({"state": GameServer.CODE_READY, "code": "a-b-c-d"}, true))
	news.friend_code_changed(status)
	news.friend_code_changed(status.merged({"state": GameServer.CODE_READY, "code": "e-f-g-h"}, true))
	assert_eq(news.lines().slice(1), ["Your friend code is ready", "Your friend code is a new one"] as Array[String])
	news.friend_code_changed({"state": GameServer.CODE_OFF})
	news.advance(10.0)
	news.friend_code_changed(status.merged({"state": GameServer.CODE_READY, "code": "a-b-c-d"}, true))
	assert_eq(news.lines(), ["Your friend code is ready"] as Array[String], "another evening")


func test_addresses_tailscale_last_no_doubles_two_at_most() -> void:
	var found: PackedStringArray = PackedStringArray(["127.0.0.1", "192.168.1.20", "fe80::1", "169.254.3.4",
			"100.101.102.103", "10.0.0.5", "192.168.1.20", "172.20.0.1"])
	var rows: Array[Dictionary] = LanAddresses.pick(found, NetProtocol.DEFAULT_PORT)
	assert_eq(_addresses(rows), ["192.168.1.20", "10.0.0.5"] as Array[String])
	rows = LanAddresses.pick(PackedStringArray(["100.101.102.103", "10.0.0.5"]), NetProtocol.DEFAULT_PORT)
	assert_eq(_addresses(rows), ["10.0.0.5", "100.101.102.103"] as Array[String])
	assert_eq([rows[0]["label"], rows[1]["label"]], ["Same Wi-Fi", "Tailscale"])
	assert_eq(LanAddresses.pick(PackedStringArray(["127.0.0.1", "::1"]), 24565).size(), 0, "nothing to show")


func test_the_port_shows_only_when_it_is_not_the_usual_one() -> void:
	assert_eq(NetProtocol.DEFAULT_PORT, 24565)
	var one: PackedStringArray = PackedStringArray(["192.168.1.20"])
	assert_eq(_addresses(LanAddresses.pick(one, 24565)), ["192.168.1.20"] as Array[String])
	assert_eq(_addresses(LanAddresses.pick(one, 24600)), ["192.168.1.20:24600"] as Array[String])


func test_names_are_shown_in_letters_the_font_has() -> void:
	assert_eq(PlayerNames.shown("Ann [b]_-~"), "Ann [b]_-~", "ASCII stays")
	assert_eq(PlayerNames.shown("Zo\u00eb \u0141ukasz"), "Zoe Lukasz")
	assert_eq(PlayerNames.shown("\u592a\u90ce"), "??", "no plain letter")
	assert_eq(PlayerNames.typed("\u0141uk\u592a"), "Luk", "a field drops what cannot be shown")
	assert_eq(PlayerNames.typed("\u00df".repeat(16)).length(), 16, "never too long")
	assert_eq(CoopTexts.joined_line("Zo\u00eb"), "Zoe joined")
	var font: FontFile = NpcNameLabel.FONT
	for plain: String in PlayerNames.PLAIN:
		for letter: String in plain:
			assert_true(font.has_char(letter.unicode_at(0)), "the font has %s" % letter)
		assert_eq(PlayerNames.shown(PlayerNames.PLAIN[plain][0]), plain)
	var field: LineEdit = LineEdit.new()
	PlayerNames.set_up_field(field)
	field.text = "P\u0142a"
	field.caret_column = 2
	field.text_changed.emit(field.text)
	assert_eq([field.text, field.caret_column], ["Pla", 2], "the cursor stays where one types")
	field.free()

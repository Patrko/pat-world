extends TestCase
## NewWorldModel (task 21): unique default names, name errors, seed parsing and the
## seed line.


static func _worlds(names: Array[String]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for n: String in names:
		out.append({"slug": n.to_lower(), "world_name": n, "error": ""})
	return out


func test_default_name_is_the_smallest_free_number() -> void:
	assert_eq(NewWorldModel.default_name([] as Array[Dictionary]), "World 1")
	assert_eq(NewWorldModel.default_name(_worlds(["World 1"] as Array[String])), "World 2")
	assert_eq(NewWorldModel.default_name(_worlds(["World 1", "World 3"] as Array[String])), "World 2",
			"fills gaps")
	assert_eq(NewWorldModel.default_name(_worlds([" world 1 ", "WORLD 2", "Island"] as Array[String])), "World 3",
			"trimmed, any case")
	var broken: Array[Dictionary] = [{"slug": "world-1", "error": "bad"}]
	assert_eq(NewWorldModel.default_name(broken), "World 1", "a broken save without a name takes no name")


func test_name_errors() -> void:
	var worlds: Array[Dictionary] = _worlds(["Home", "World 1"] as Array[String])
	assert_eq(NewWorldModel.name_error("Fresh", worlds), "")
	assert_eq(NewWorldModel.name_error("", worlds), NewWorldModel.ERROR_EMPTY)
	assert_eq(NewWorldModel.name_error("   ", worlds), NewWorldModel.ERROR_EMPTY)
	assert_eq(NewWorldModel.name_error("home", worlds), NewWorldModel.ERROR_TAKEN, "any case")
	assert_eq(NewWorldModel.name_error(" World 1  ", worlds), NewWorldModel.ERROR_TAKEN, "trimmed")


func test_seed_parsing() -> void:
	assert_eq(NewWorldModel.parse_seed("", 777), 777, "empty: the rolled seed")
	assert_eq(NewWorldModel.parse_seed("   ", 777), 777, "blank: the rolled seed")
	assert_eq(NewWorldModel.parse_seed("12345", 777), 12345)
	assert_eq(NewWorldModel.parse_seed(" 42 ", 777), 42, "trimmed")
	assert_eq(NewWorldModel.parse_seed("-8", 777), -8)
	assert_eq(NewWorldModel.parse_seed("+8", 777), 8)
	assert_eq(NewWorldModel.parse_seed("007", 777), 7)
	assert_eq(NewWorldModel.parse_seed("island", 1), "island".hash(), "text: its stable hash")
	assert_eq(NewWorldModel.parse_seed(" island ", 1), "island".hash(), "trimmed text")
	assert_eq(NewWorldModel.parse_seed("12a", 1), "12a".hash(), "not a number: text")
	assert_eq(NewWorldModel.parse_seed("-", 1), "-".hash(), "a lone sign is text")
	var long_digits: String = "1234567890123456789"
	assert_eq(NewWorldModel.parse_seed(long_digits, 1), long_digits.hash(), "19 digits could overflow: text")
	assert_eq(NewWorldModel.parse_seed("123456789012345678", 1), 123456789012345678, "18 digits: a number")


func test_random_seed() -> void:
	for t: int in [0, 1, 99, 123456789, -5]:
		var s: int = NewWorldModel.random_seed_from(t)
		assert_true(s >= 1 and s <= NewWorldModel.RANDOM_SEED_MAX, "in range for %d" % t)
		assert_eq(NewWorldModel.random_seed_from(t), s, "same time, same seed")
	assert_ne(NewWorldModel.random_seed_from(1), NewWorldModel.random_seed_from(2))
	var rolled: int = NewWorldModel.roll_seed()
	assert_true(rolled >= 1 and rolled <= NewWorldModel.RANDOM_SEED_MAX)


func test_seed_text() -> void:
	assert_eq(NewWorldModel.seed_text(123, true), "Seed 123 (random)")
	assert_eq(NewWorldModel.seed_text(-4, false), "Seed -4")


func test_panel_create_uses_the_parsed_seed() -> void:
	var panel: NewWorldPanel = NewWorldPanel.new()
	var created: Array = []
	panel.create_requested.connect(func(n: String, s: int, d: StringName) -> void: created.append([n, s, d]))
	panel.open(_worlds(["World 1"] as Array[String]), 555)
	assert_eq(panel.name_field.text, "World 2", "pre-filled with the default")
	assert_eq(panel.seed_label.text, "Seed 555 (random)")
	assert_false(panel.create_button.disabled)
	panel.seed_field.text = "99"
	panel.seed_field.text_changed.emit("99")
	assert_eq(panel.seed_label.text, "Seed 99")
	panel.name_field.text = "world 1"
	panel.name_field.text_changed.emit("world 1")
	assert_true(panel.create_button.disabled, "taken name: Create off")
	assert_eq(panel.error_label.text, NewWorldModel.ERROR_TAKEN)
	panel.create_button.pressed.emit()
	assert_eq(created, [], "nothing created with a taken name")
	panel.name_field.text = " Island "
	panel.name_field.text_changed.emit(" Island ")
	panel.create_button.pressed.emit()
	assert_eq(created, [["Island", 99, Difficulty.NORMAL]])
	assert_eq(panel.difficulty_button.text, "Normal")
	panel.difficulty_button.pressed.emit()
	assert_eq([panel.difficulty_button.text, panel.difficulty_label.text], ["Hard", Difficulty.text(Difficulty.HARD)])
	panel.create_button.pressed.emit()
	assert_eq(created[1][2], Difficulty.HARD)
	panel.open(_worlds([] as Array[String]), 5)
	assert_eq(panel.difficulty(), Difficulty.NORMAL, "from the start again")
	panel.free()

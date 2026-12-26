extends TestCase
## The page "What's New" (SPEC 11.2): its texts come with the game.


func test_newest_entry_is_this_version() -> void:
	assert_eq(WhatsNew.version(), str(ProjectSettings.get_setting("application/config/version")),
			"data/whats_new.json starts with the version in project.godot")


func test_every_entry_has_a_version_and_points() -> void:
	var entries: Array[Dictionary] = WhatsNew.entries()
	assert_true(entries.size() >= 2)
	var font: Font = TextWrap.theme_font()
	for entry: Dictionary in entries:
		assert_true(str(entry["version"]).split(".").size() == 3, "%s" % entry["version"])
		var notes: Array = entry["notes"]
		assert_false(notes.is_empty())
		for note: String in notes:
			assert_eq(note, note.strip_edges())
			for i: int in note.length():
				assert_true(font.has_char(note.unicode_at(i)), "the font has '%s'" % note[i])


func test_text_has_the_newest_first_and_the_earlier_ones_under_their_number() -> void:
	var text: String = WhatsNew.text()
	assert_true(text.begins_with(ReleaseNotes.BULLET), "the newest without a heading: it is the title")
	var entries: Array[Dictionary] = WhatsNew.entries()
	var at: int = -1
	for i: int in range(1, entries.size()):
		var heading: int = text.find("\n\n%s\n%s" % [WhatsNew.EARLIER % entries[i]["version"], ReleaseNotes.BULLET])
		assert_true(heading > at, "version %s" % entries[i]["version"])
		at = heading


func test_window_shows_it_with_one_button() -> void:
	var dialog: UpdateDialog = UpdateDialog.new()
	dialog.show_about(WhatsNew.version(), WhatsNew.text())
	assert_true(dialog.visible and dialog.well.visible)
	assert_eq(dialog.title_label.text, "What's new in %s" % WhatsNew.version())
	assert_false(dialog.update_button.visible, "nothing to update")
	assert_false(dialog.page_button.visible)
	assert_true(dialog.close_button.visible)
	var chosen: Array[StringName] = []
	dialog.chosen.connect(func(action: StringName) -> void: chosen.append(action))
	dialog.close_button.pressed.emit()
	assert_eq(chosen, [UpdateDialog.CLOSE] as Array[StringName])
	dialog.free()


func test_main_screen_has_the_item() -> void:
	var panel: MainMenuPanel = MainMenuPanel.new()
	var pressed: Array[StringName] = []
	panel.action_pressed.connect(func(action: StringName) -> void: pressed.append(action))
	var button: Button = panel.buttons[MainMenuPanel.ACTION_NEWS]
	assert_eq(button.text, "What's New")
	button.pressed.emit()
	assert_eq(pressed, [MainMenuPanel.ACTION_NEWS] as Array[StringName])
	panel.free()

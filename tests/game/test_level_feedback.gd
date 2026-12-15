extends TestCase
## HUD level feedback (task 17b): the level-up toast lines and their merging, the
## unspent-points hint and its quiet pulse, and the Q/R skill icon keys.


func test_level_up_toast_lines() -> void:
	var lines: Array[Dictionary] = HudModel.level_up_lines(6, 3, ["Spin Slash"] as Array[String])
	assert_eq(lines.size(), 3)
	assert_eq(lines[0], {"text": "Level 6!", "style": HudModel.STYLE_HIGHLIGHT})
	assert_eq(lines[1], {"text": "+3 stat points (K)", "style": HudModel.STYLE_MUTED})
	assert_eq(lines[2], {"text": "New skill: Spin Slash", "style": HudModel.STYLE_NORMAL})
	var plain: Array[Dictionary] = HudModel.level_up_lines(3, 3, [] as Array[String])
	assert_eq(plain.size(), 2, "no skill at level 3")
	assert_eq(HudModel.level_up_lines(0, 0, ["Lunge"] as Array[String]),
			[{"text": "New skill: Lunge", "style": HudModel.STYLE_NORMAL}] as Array[Dictionary],
			"a skill without a level-up")
	assert_eq(HudModel.level_up_lines(2, 1, [] as Array[String])[1]["text"], "+1 stat point (K)")
	assert_eq(HudModel.skill_unlocked_text("Second Wind"), "New skill: Second Wind")


func test_toast_merges_news_and_hides_after_its_time() -> void:
	var toast: LevelToast = LevelToast.new()
	assert_false(toast.visible)
	toast.add_level_up(5, Progression.STAT_POINTS_PER_LEVEL)
	toast.add_level_up(6, Progression.STAT_POINTS_PER_LEVEL)
	toast.add_skill("Spin Slash")
	assert_true(toast.visible)
	var texts: Array[String] = []
	for line: Dictionary in toast.lines():
		texts.append(str(line["text"]))
	assert_eq(texts, ["Level 6!", "+6 stat points (K)", "New skill: Spin Slash"] as Array[String],
			"two levels in one go: one toast")
	toast.advance(LevelToast.SECONDS - 0.1)
	assert_true(toast.visible, "still showing")
	toast.advance(0.2)
	assert_false(toast.visible, "gone after SECONDS")
	toast.add_level_up(7, 3)
	assert_eq(toast.lines().size(), 2, "the old news was forgotten")
	toast.free()


func test_points_hint_shows_unspent_points_and_pulses_quietly() -> void:
	var hint: PointsHint = PointsHint.new()
	hint.set_points(0)
	assert_false(hint.visible, "no points: hidden")
	hint.set_points(3)
	assert_true(hint.visible)
	assert_eq(hint.text_label.text, "3 stat points")
	assert_eq(hint.key_label.text, "[K]")
	assert_true(hint.is_lit(), "new points: the pulse starts lit")
	hint._process(PointsHint.PULSE_SECONDS + 0.01)
	assert_false(hint.is_lit(), "then off")
	hint._process(PointsHint.PULSES * 2 * PointsHint.PULSE_SECONDS)
	assert_false(hint.is_lit(), "still (muted) after PULSES blinks")
	hint.set_points(2)
	assert_false(hint.is_lit(), "spending a point does not pulse")
	assert_eq(hint.text_label.text, "2 stat points")
	hint.set_points(1)
	assert_eq(hint.text_label.text, "1 stat point")
	hint.set_points(0)
	assert_false(hint.visible)
	hint.free()


func test_skill_icon_keys_for_the_hud_slots() -> void:
	assert_eq(HudModel.skill_icon_key(&""), &"", "empty slot")
	assert_eq(HudModel.skill_icon_key(&"nope"), &"", "unknown skill")
	for skill_id: StringName in ContentDB.skill_ids():
		var key: StringName = HudModel.skill_icon_key(skill_id)
		assert_eq(key, ContentDB.skill(skill_id).icon)
		assert_not_null(UiAssets.skill_icon(key), "icon drawn for %s" % skill_id)

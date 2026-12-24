extends TestCase
## Every dialogue line fits the dialogue box (task 26c): its text wrapped the way
## DialogueBox does it, with the longest direction word in place of the {<place>_dir}
## tokens, and every choice on one line.

const MAX_LINES: int = 4
const LONGEST_DIRECTION: String = "south-west"


static func _lines(text: String, width: int) -> int:
	for place: StringName in QuestDef.REACH_PLACES:
		text = text.replace("{%s_dir}" % place, LONGEST_DIRECTION)
	return TextWrap.lines(text, TextWrap.theme_font(), TextWrap.theme_font_size(), width).size()


func test_every_line_fits() -> void:
	for dialogue_id: StringName in ContentDB.dialogue_ids():
		var longest: String = ""
		var most: int = 0
		for n: Dictionary in ContentDB.dialogue(dialogue_id).nodes:
			var texts: Array[String] = [DialogueDef.text_of(n)]
			for variant: Dictionary in DialogueDef.variants_of(n):
				texts.append(DialogueDef.text_of(variant))
			for text: String in texts:
				var count: int = _lines(text, DialogueBox.TEXT_WIDTH)
				assert_true(count <= MAX_LINES, "%s/%s: %d lines" % [dialogue_id, DialogueDef.node_id_of(n), count])
				most = maxi(most, count)
				if text.length() > longest.length():
					longest = text
			for choice: Dictionary in DialogueDef.choices_of(n):
				assert_eq(_lines(DialogueDef.choice_text(choice), DialogueBox.CHOICE_TEXT_WIDTH), 1,
						"%s: \"%s\"" % [dialogue_id, DialogueDef.choice_text(choice)])
		print("    %s: longest %d characters, %d lines; most lines %d: %s" % [dialogue_id, longest.length(),
				_lines(longest, DialogueBox.TEXT_WIDTH), most, longest])


## The name with the hearts and the longest thing they can tell (SPEC 11.8).
func test_every_name_fits_beside_its_hearts() -> void:
	var font: Font = TextWrap.theme_font()
	for npc_id: StringName in ContentDB.npc_ids():
		for points: int in [0, 60, 100]:
			var width: float = float(HeartsRow.row_width() + 2 * DialogueBox.HEAD_GAP)
			for text: String in [ContentDB.npc(npc_id).display_name, FriendInfo.text(npc_id, points)]:
				width += font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TextWrap.theme_font_size()).x
			assert_true(width <= DialogueBox.TEXT_WIDTH, "%s with %d points: %d px" % [npc_id, points, width])


## The whole window with the most lines, a choice on every number key and "Give a gift" (or
## its strip) stays on the screen, below the message about it, and as wide as it is.
func test_the_highest_window_fits_the_screen() -> void:
	for npc_id: StringName in ContentDB.npc_ids():
		var height: int = _window_height(npc_id, MAX_LINES, DialogueModel.MAX_KEYS)
		assert_true(height <= 270 - PanelRules.DIALOGUE_BOTTOM - 40, "%s: %d px high" % [npc_id, height])


func _window_height(npc_id: StringName, lines: int, choice_count: int) -> int:
	var box: DialogueBox = DialogueBox.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(box)
	var choices: Array[Dictionary] = []
	for i: int in choice_count:
		choices.append({"text": "Can you teach me to fish?", "number": i + 1, "index": i})
	var words: PackedStringArray = []
	words.resize(maxi(lines, 1))
	words.fill("A line of words.")
	box._view = {"speaker": ContentDB.npc(npc_id).display_name, "speaker_id": npc_id, "npc_id": npc_id,
			"mood": Portraits.NEUTRAL, "points": 100, "text": "\n".join(words), "choices": choices,
			"gift": {"shown": true, "enabled": false, "reason": GiftModel.GIVEN_TODAY}}
	box._rebuild()
	box.hearts.tell()
	var size: Vector2 = box.get_combined_minimum_size()
	# Outside a running tree the rows still count the margins of a whole panel.
	size.y -= (choice_count + 1) * box.gift_row.get_combined_minimum_size().y
	size.y += (choice_count + 1) * (box.gift_row.get_node(^"Line") as Control).get_combined_minimum_size().y
	assert_eq(int(size.x), DialogueBox.WIDTH, "%s: as wide as ever" % npc_id)
	var player: PlayerState = PlayerState.new(1)
	for i: int in player.inventory.slot_count():
		player.inventory.set_slot(i, ItemStack.new(&"berries", 20))
	box.gift_strip.start(player)
	var strip: Vector2 = box.gift_strip.get_combined_minimum_size()
	assert_true(int(strip.x) <= DialogueBox.TEXT_WIDTH, "the strip fits: %d" % int(strip.x))
	assert_true(strip.y <= (choice_count + 1) * 9.0, "no higher than the choices")
	box.free()
	return int(size.y)


## What the job nodes show in place of their tokens (Jobs.fill_text).
func test_every_job_text_fits() -> void:
	for job_id: StringName in ContentDB.job_ids():
		var def: JobDef = ContentDB.job(job_id)
		for text: String in [def.text, def.progress_text + " (10/15)", def.done_text]:
			var count: int = _lines(text, DialogueBox.TEXT_WIDTH)
			assert_true(count <= MAX_LINES, "%s: %d lines: %s" % [job_id, count, text])

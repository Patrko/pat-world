extends TestCase
## Dialogue box (task 19a): DialogueModel (offered choices only, numbered keys, token
## formatting, the typewriter count), TextWrap (word wrap inside a width) and the
## DialogueBox view (reveal, key picks, no double picks, size).

const GREET: StringName = &"greet"
const HAND: String = "Do you need a hand?"
const ACCEPT: String = "I'll do it."

var _fx: NpcFixture


func before_each() -> void:
	_fx = NpcFixture.new()
	_fx.freeze_npcs()


func _texts(view: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for choice: Dictionary in view.get("choices", []):
		out.append(str(choice["text"]))
	return out


func test_view_is_empty_when_talking_to_nobody() -> void:
	assert_eq(DialogueModel.view(_fx.state, 1), {})
	assert_eq(DialogueModel.view(_fx.state, 99), {}, "unknown player")


func test_view_shows_speaker_text_and_only_offered_choices() -> void:
	_fx.talk(&"hermit")
	var view: Dictionary = DialogueModel.view(_fx.state, 1)
	assert_eq(view["speaker"], "Hermit")
	assert_eq(view["sheet"], &"hermit")
	assert_eq(view["node"], GREET)
	assert_eq(view["npc"], _fx.npc(&"hermit").id)
	assert_eq(view["text"], "Oh! A visitor. Not many find their way out here.")
	assert_eq(_texts(view), _fx.offered_texts(), "exactly the choices the core offers")
	assert_true(_texts(view).has(HAND), "the first quest is offered")
	assert_false(_texts(view).has("Here is your wood."), "not offered before the quest")
	var choices: Array = view["choices"]
	for i: int in choices.size():
		assert_eq(choices[i]["number"], i + 1, "numbered 1..N in offer order")
		assert_eq(choices[i]["index"], NpcFixture.choice_index(&"hermit", GREET, str(choices[i]["text"])),
				"index in the node")


func test_number_keys_map_to_offered_choices() -> void:
	_fx.talk(&"hermit")
	var view: Dictionary = DialogueModel.view(_fx.state, 1)
	var choices: Array = view["choices"]
	assert_eq(DialogueModel.choice_for_key(view, 0), choices[0]["index"], "key 1 = first offered")
	assert_eq(DialogueModel.choice_for_key(view, choices.size() - 1), choices[choices.size() - 1]["index"])
	assert_eq(DialogueModel.choice_for_key(view, choices.size()), -1, "no choice behind the key")
	assert_eq(DialogueModel.choice_for_key(view, -1), -1)
	assert_eq(DialogueModel.choice_for_key({}, 0), -1, "no dialogue")
	var fake: Dictionary = {"choices": []}
	for i: int in 10:
		fake["choices"].append({"index": i, "number": i + 1, "text": "x"})
	assert_eq(DialogueModel.choice_for_key(fake, 7), 7, "key 8 picks the 8th")
	assert_eq(DialogueModel.choice_for_key(fake, 8), -1, "only the hotbar keys 1-8")
	assert_eq(DialogueModel.number_text(3), "3.")


func test_choice_command_takes_the_choice() -> void:
	_fx.talk(&"hermit")
	var view: Dictionary = DialogueModel.view(_fx.state, 1)
	var key: int = _texts(view).find(HAND)
	var cmd: DialogueChoiceCommand = DialogueModel.choice_command(view, key, 1)
	if not assert_not_null(cmd):
		return
	assert_eq(cmd.npc_entity_id, _fx.npc(&"hermit").id)
	assert_eq(cmd.node_id, GREET)
	assert_eq(cmd.choice_index, NpcFixture.choice_index(&"hermit", GREET, HAND))
	assert_eq(cmd.player_id, 1)
	assert_eq(NpcFixture.rejection(_fx.run(cmd)), "", "accepted")
	assert_eq(_fx.player.dialogue_node, &"firewood_offer")
	assert_null(DialogueModel.choice_command(view, 20, 1), "no choice, no command")


func test_text_and_choices_have_their_tokens_filled_in() -> void:
	_fx.talk(&"hermit")
	_fx.choose(HAND)
	var view: Dictionary = DialogueModel.view(_fx.state, 1)
	var text: String = view["text"]
	assert_false(text.contains("{"), "no raw tokens: %s" % text)
	var home: Vector2 = Vector2(NpcFixture.HERMIT_RECT.get_center())
	var smith: String = Dialogue.direction_word(home, Vector2(NpcFixture.SMITH_RECT.get_center()))
	assert_true(text.contains("the Smith works the hills to the %s" % smith), "directions from the Hermit's home")
	assert_eq(_texts(view), [ACCEPT, "Maybe later."] as Array[String])
	assert_eq(DialogueModel.directions_from(ContentDB.npc(&"smith")), &"smith", "measured from the speaker's home")
	assert_eq(DialogueModel.directions_from(ContentDB.npc(&"trader")), Dialogue.DIRECTIONS_FROM, "visitor")


func test_typewriter_count() -> void:
	assert_eq(DialogueModel.revealed_count(50, 0.0), 0)
	assert_eq(DialogueModel.revealed_count(50, -1.0), 0)
	assert_eq(DialogueModel.revealed_count(50, 0.1), floori(0.1 * DialogueModel.CHARS_PER_SECOND))
	assert_eq(DialogueModel.revealed_count(50, 10.0), 50, "capped at the length")
	assert_eq(DialogueModel.revealed_count(0, 1.0), 0)


func test_text_wrap_keeps_every_line_inside_the_width() -> void:
	var font: Font = TextWrap.theme_font()
	var size: int = TextWrap.theme_font_size()
	var text: String = "My old arms can't swing an axe like they used to. Could you bring me 10 wood?"
	var lines: PackedStringArray = TextWrap.lines(text, font, size, 120)
	assert_true(lines.size() > 1, "wraps")
	for line: String in lines:
		assert_true(TextWrap.text_width(line, font, size) <= 120, "'%s' fits" % line)
		assert_false(line.begins_with(" ") or line.ends_with(" "), "no edge spaces")
	assert_eq(" ".join(lines), text, "no word lost")
	assert_eq(TextWrap.wrap(text, font, size, 120), "\n".join(lines))
	var long_word: PackedStringArray = TextWrap.lines("Supercalifragilisticexpialidocious", font, size, 40)
	assert_true(long_word.size() > 1, "a word wider than the line is split")
	for line: String in long_word:
		assert_true(TextWrap.text_width(line, font, size) <= 40)
	assert_eq("".join(long_word), "Supercalifragilisticexpialidocious")
	assert_eq(TextWrap.lines("One\nTwo", font, size, 200), PackedStringArray(["One", "Two"]), "line breaks kept")
	assert_eq(TextWrap.lines("", font, size, 200), PackedStringArray([""]), "empty text: one empty line")


func test_box_types_out_then_takes_number_keys_once() -> void:
	_fx.talk(&"hermit")
	var box: DialogueBox = DialogueBox.new()
	var sent: Array[Command] = []
	box.command_requested.connect(func(cmd: Command) -> void: sent.append(cmd))
	box.bind(_fx.state)
	assert_eq(box.speaker_label.text, "Hermit")
	assert_false(box.is_revealed(), "starts typing")
	assert_eq(box.text_label.text, "")
	assert_eq(box.choice_rows.size(), _fx.offered_texts().size(), "one row per offered choice")
	assert_eq(box.choice_rows[0].modulate.a, 0.0, "choices hidden while typing")
	box.advance(0.1)
	assert_eq(box.text_label.text.length(), DialogueModel.revealed_count(box.full_text().length(), 0.1))
	assert_null(box.press_key(0), "a key while typing only completes the text")
	assert_true(box.is_revealed())
	assert_eq(box.text_label.text, box.full_text())
	assert_eq(box.choice_rows[0].modulate.a, 1.0, "choices shown")
	assert_eq(sent.size(), 0)
	var key: int = _fx.offered_texts().find(HAND)
	var cmd: Command = box.press_key(key)
	assert_true(cmd is DialogueChoiceCommand)
	assert_eq(sent.size(), 1, "sent")
	assert_null(box.press_key(key), "no second pick before the next node")
	assert_eq(sent.size(), 1)
	_fx.run(cmd)
	box.bind(_fx.state)
	assert_false(box.is_revealed(), "the next node types out again")
	box.skip_reveal()
	assert_not_null(box.press_key(0), "picks again on the new node")
	box.free()


func test_box_size_covers_the_hotbar_and_wraps_long_text() -> void:
	_fx.talk(&"hermit")
	_fx.choose(HAND)
	var box: DialogueBox = DialogueBox.new()
	box.bind(_fx.state)
	box.skip_reveal()
	var size: Vector2 = box.get_combined_minimum_size()
	assert_eq(size.x, float(DialogueBox.WIDTH), "fixed width")
	assert_true(size.y >= DialogueBox.MIN_HEIGHT and DialogueBox.MIN_HEIGHT >= 36, "covers the 36 px hotbar")
	assert_true(box.full_text().count("\n") >= 2, "the long offer wraps")
	assert_true(box.text_label.get_combined_minimum_size().x <= DialogueBox.TEXT_WIDTH, "inside its column")
	var typed: Vector2 = box.get_combined_minimum_size()
	box.restart()
	assert_eq(box.get_combined_minimum_size(), typed, "the size does not change while typing")
	box.hover_choice(1)
	assert_eq(box.hovered_choice(), 1)
	box.hover_choice(9)
	assert_eq(box.hovered_choice(), -1)
	assert_not_null(DialogueBox.portrait_texture(&"hermit"), "portrait from the sheet")
	assert_null(DialogueBox.portrait_texture(&"no_such_sheet"))
	box.free()

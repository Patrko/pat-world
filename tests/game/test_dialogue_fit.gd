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


## What the job nodes show in place of their tokens (Jobs.fill_text).
func test_every_job_text_fits() -> void:
	for job_id: StringName in ContentDB.job_ids():
		var def: JobDef = ContentDB.job(job_id)
		for text: String in [def.text, def.progress_text + " (10/15)", def.done_text]:
			var count: int = _lines(text, DialogueBox.TEXT_WIDTH)
			assert_true(count <= MAX_LINES, "%s: %d lines: %s" % [job_id, count, text])

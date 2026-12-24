extends TestCase
## Release notes from Markdown to plain text (SPEC 11.2), and their lines in the window.


func test_marks_are_removed() -> void:
	var cases: Dictionary[String, String] = {
		"# Pat World 2.1.0": "Pat World 2.1.0",
		"### New ###": "New",
		"**Bold**, __bold__, *thin*, _thin_ and ~~gone~~": "Bold, bold, thin, thin and gone",
		"***both***": "both",
		"Open `PatWorld.exe` now": "Open PatWorld.exe now",
		"See the [front page](https://example.org/a_b_c) please": "See the front page please",
		"[ref][1] text": "ref text",
		"![picture](https://example.org/x.png) after": "after",
		"<https://example.org/x>": "https://example.org/x",
		"a <b>big</b> thing<br/>": "a big thing",
		"> quoted": "quoted",
		"* one": "- one",
		"+ two": "- two",
		"- [x] done": "- done",
		"1. first": "1. first",
		"2 * 3 * 4": "2 * 3 * 4",
		"snake_case_name stays": "snake_case_name stays",
		"\\*not bold\\*": "*not bold*",
		"Tom &amp; Pat &lt;3": "Tom & Pat <3",
		"\u201cQuoted\u201d \u2013 it\u2019s\u2026": "\"Quoted\" - it's...",
		"[url=x]no bbcode[/url]": "[url=x]no bbcode[/url]",
		"a\u202eb\u200bc\u0007d": "abcd",
	}
	for markdown: String in cases:
		assert_eq(ReleaseNotes.plain(markdown), cases[markdown], markdown)


func test_lines() -> void:
	assert_eq(ReleaseNotes.plain("\r\n\r\n## New\r\n\r\n\r\n\r\n- a\r\n- b\r\n\r\n---\r\n\r\nend\r\n\r\n"), "New\n\n- a\n- b\n\nend")
	assert_eq(ReleaseNotes.plain("a\n```\n**kept** _as is_\n```\nb"), "a\n**kept** _as is_\nb")
	assert_eq(ReleaseNotes.plain("a\n<!-- hidden\nlines -->\nb"), "a\n\nb")
	assert_eq(ReleaseNotes.plain("| a | b |\n|---|:-:|\n| 1 | 2 |"), "| a | b |\n\n| 1 | 2 |")
	assert_eq(ReleaseNotes.plain(""), "")
	assert_eq(ReleaseNotes.plain("\n \n"), "")


func test_long_and_strange_text_is_quick_and_short() -> void:
	var before: int = Time.get_ticks_msec()
	for piece: String in ["*", "**a", "[", "![", "<", "`", "-", "_ ", "> ", "\\", "&amp;"]:
		assert_true(ReleaseNotes.plain(piece.repeat(20000)).length() <= ReleaseNotes.MAX_LENGTH, piece)
	assert_true(Time.get_ticks_msec() - before < 3000, "took %d ms" % (Time.get_ticks_msec() - before))


func test_the_window_wraps_and_drops_what_the_font_lacks() -> void:
	var text: String = UpdateDialog.notes_text("- one two three four five six seven\nend \U01f3a3", 60)
	var lines: PackedStringArray = text.split("\n")
	assert_true(lines.size() > 3, text)
	assert_true(lines[0].begins_with("- one"))
	assert_true(lines[1].begins_with(UpdateDialog.BULLET_INDENT), "the rest of a bullet is indented")
	assert_eq(lines[-1], "end")
	for line: String in lines:
		assert_true(TextWrap.text_width(line, TextWrap.theme_font(), TextWrap.theme_font_size()) <= 60, line)
	assert_eq(UpdateDialog.notes_text("", 200), UpdateTexts.NO_NOTES)

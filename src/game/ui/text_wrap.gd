class_name TextWrap
extends RefCounted
## Word wrapping for the pixel font (task 19a), so long dialogue lines, quest titles and
## descriptions break inside their box at a known width instead of relying on Label
## autowrap (whose height is only known after a layout pass). Static and pure: the
## result only depends on the text, the font, its size and the width.
##
## lines(): greedy wrap on spaces; explicit "\n" starts a new line; a word wider than
## the width alone is cut into pieces that fit. Widths come from Font.get_string_size()
## (proportional 5x7 font: letter spacing included), so every returned line is at most
## `width` px wide. Leading and trailing spaces of a line are dropped.


## `text` broken into lines no wider than `width` px in `font` at `font_size`.
static func lines(text: String, font: Font, font_size: int, width: int) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for paragraph: String in text.split("\n"):
		var line: String = ""
		for word: String in paragraph.split(" ", false):
			var candidate: String = word if line.is_empty() else line + " " + word
			if text_width(candidate, font, font_size) <= width:
				line = candidate
				continue
			if not line.is_empty():
				out.append(line)
				line = ""
			while text_width(word, font, font_size) > width and word.length() > 1:
				var cut: int = _fitting_prefix(word, font, font_size, width)
				out.append(word.left(cut))
				word = word.substr(cut)
			line = word
		out.append(line)
	return out


## lines() joined with "\n".
static func wrap(text: String, font: Font, font_size: int, width: int) -> String:
	return "\n".join(lines(text, font, font_size, width))


## Width of one line of `text` in px.
static func text_width(text: String, font: Font, font_size: int) -> int:
	if text.is_empty() or font == null:
		return 0
	return ceili(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)


## The project theme's default font and size (the 5x7 pixel font, 8), for callers
## outside the scene tree (models, tests).
static func theme_font() -> Font:
	var theme: Theme = ThemeDB.get_project_theme()
	if theme != null and theme.default_font != null:
		return theme.default_font
	return ThemeDB.fallback_font


static func theme_font_size() -> int:
	var theme: Theme = ThemeDB.get_project_theme()
	if theme != null and theme.default_font_size > 0:
		return theme.default_font_size
	return ThemeDB.fallback_font_size


## Characters of `word` (at least 1) that fit in `width`.
static func _fitting_prefix(word: String, font: Font, font_size: int, width: int) -> int:
	var count: int = 1
	while count < word.length() and text_width(word.left(count + 1), font, font_size) <= width:
		count += 1
	return count

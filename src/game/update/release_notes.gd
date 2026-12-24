class_name ReleaseNotes
extends RefCounted
## Turns the Markdown text of a release into plain text for a label (SPEC 11.2): headings,
## bold, code, quotes, links (the text stays, the address goes), pictures and HTML lose their
## marks, every kind of bullet becomes "- ". Static and pure; the result is never read as
## BBCode or Markdown again.

## Longest text read and kept, in characters.
const MAX_LENGTH: int = 6000
const BULLET: String = "- "
## Typographic characters the pixel font does not have, and what to show instead.
const REPLACED: Dictionary[int, String] = {
	0x00a0: " ", 0x2009: " ", 0x202f: " ",
	0x2018: "'", 0x2019: "'", 0x201c: "\"", 0x201d: "\"", 0x201e: "\"",
	0x2010: "-", 0x2011: "-", 0x2012: "-", 0x2013: "-", 0x2014: "-", 0x2212: "-",
	0x2022: "-", 0x2026: "...", 0x00d7: "x", 0x2192: "->",
}
## Marks that a backslash turns into ordinary characters.
const ESCAPED: String = "\\`*_{}[]()#+-.!|~<>"
const PRIVATE_USE: int = 0xe000
const RULE_MARKS: String = "-*_=|: "
const ENTITIES: Dictionary[String, String] = {
	"&nbsp;": " ", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&amp;": "&",
}

static var _patterns: Dictionary[String, RegEx] = {}


## `markdown` as plain text: at most one empty line in a row, none at either end.
static func plain(markdown: String) -> String:
	var text: String = markdown.left(MAX_LENGTH).replace("\r\n", "\n").replace("\r", "\n").replace("\t", " ")
	text = _sub(text, "(?s)<!--.*?-->", "")
	var out: PackedStringArray = PackedStringArray()
	var in_code: bool = false
	for raw: String in text.split("\n"):
		var line: String = raw.strip_edges()
		if line.begins_with("```") or line.begins_with("~~~"):
			in_code = not in_code
			continue
		if not in_code:
			line = _plain_line(line)
		line = _printable(line)
		if line.is_empty() and (out.is_empty() or out[-1].is_empty()):
			continue
		out.append(line)
	while not out.is_empty() and out[-1].is_empty():
		out.remove_at(out.size() - 1)
	return "\n".join(out)


static func _plain_line(source: String) -> String:
	var line: String = _sub(source, "^(>\\s?)+", "").strip_edges()
	# A rule, the line under a heading, or the line under a table head.
	if line.length() >= 3 and _only_marks(line):
		return ""
	var bullet: String = ""
	if _matches(line, "^[-*+]\\s+"):
		bullet = BULLET
		line = _sub(line, "^[-*+]\\s+(\\[[ xX]\\]\\s+)?", "")
	line = _sub(line, "^#{1,6}\\s+(.*?)\\s*#*$", "$1")
	# Escaped marks are kept out of the way until the real ones are gone.
	for i: int in ESCAPED.length():
		line = line.replace("\\" + ESCAPED[i], String.chr(PRIVATE_USE + i))
	line = _sub(line, "!\\[[^\\]]*\\](\\([^)]*\\)|\\[[^\\]]*\\])", "")
	line = _sub(line, "\\[([^\\]]*)\\](\\([^)]*\\)|\\[[^\\]]*\\])", "$1")
	line = _sub(line, "<(https?://[^>\\s]+)>", "$1")
	line = _sub(line, "</?[a-zA-Z][^>]*>", "")
	line = _sub(line, "(\\*\\*|__|~~)(?=\\S)(.+?)(?<=\\S)\\1", "$2")
	line = _sub(line, "\\*(?=\\S)([^*]+?)(?<=\\S)\\*", "$1")
	line = _sub(line, "(?<![\\w])_(?=\\S)([^_]+?)(?<=\\S)_(?![\\w])", "$1")
	line = _sub(line, "`+([^`]+)`+", "$1")
	for entity: String in ENTITIES:
		line = line.replace(entity, ENTITIES[entity])
	for i: int in ESCAPED.length():
		line = line.replace(String.chr(PRIVATE_USE + i), ESCAPED[i])
	line = line.strip_edges()
	return "" if line.is_empty() else bullet + line


## True for a line of nothing but rule and table marks.
static func _only_marks(line: String) -> bool:
	for i: int in line.length():
		if not RULE_MARKS.contains(line[i]):
			return false
	return true


## Without control, invisible and direction-changing characters, and with REPLACED.
static func _printable(line: String) -> String:
	var out: String = ""
	for i: int in line.length():
		var code: int = line.unicode_at(i)
		if REPLACED.has(code):
			out += REPLACED[code]
		elif code >= 0x20 and code != 0x7f and not (code >= 0x80 and code < 0xa0) \
				and not (code >= 0x200b and code <= 0x200f) and not (code >= 0x2028 and code <= 0x202e) \
				and not (code >= 0x2060 and code <= 0x206f) and not (code >= 0xe000 and code <= 0xf8ff) \
				and not (code >= 0xfe00 and code <= 0xfe0f) and code != 0xfeff:
			out += line[i]
	return _sub(out, " {2,}", " ").strip_edges()


static func _sub(text: String, pattern: String, replacement: String) -> String:
	return _regex(pattern).sub(text, replacement, true)


static func _matches(text: String, pattern: String) -> bool:
	return _regex(pattern).search(text) != null


static func _regex(pattern: String) -> RegEx:
	if not _patterns.has(pattern):
		_patterns[pattern] = RegEx.create_from_string(pattern)
	return _patterns[pattern]

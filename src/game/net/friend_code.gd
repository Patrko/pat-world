class_name FriendCode
extends RefCounted
## The friend code (SPEC 11.1): the words in the public name of the host's tunnel,
## "words-like-these-four" for words-like-these-four.trycloudflare.com. Pure and static.
##
## The code is a secret like a password: whoever has it can knock at the world. It is new every
## time the world opens. Never log it, never save it.
##
## An address is only ever built here, out of checked letters, and always under DOMAIN: a
## pasted link cannot lead anywhere else.

const DOMAIN: String = "trycloudflare.com"
const MAX_LENGTH: int = 63
## Longest pasted text that is looked at.
const MAX_TEXT: int = 400
## Words of a code typed without the domain; fewer are more likely the name of a computer.
const MIN_WORDS: int = 3
const MAX_WORDS: int = 8
## Names under DOMAIN that belong to the relay itself.
const RESERVED: Array[String] = ["api", "www"]
## Dashes that chat programs make out of "-", and spaces of every kind.
const DASHES: String = "\u2010\u2011\u2012\u2013\u2014\u2015\u2212"
const SPACES: String = "\t\r\n\u00a0\u2009\u200b\u202f\ufeff"


## The code in `text`, "" when there is none: capitals, spaces for dashes, a whole link and
## text around it are fine. An address of a computer (NetClient.is_address) is not a code.
static func parse(text: String) -> String:
	var clean: String = text.left(MAX_TEXT).to_lower()
	for i: int in DASHES.length():
		clean = clean.replace(DASHES[i], "-")
	for i: int in SPACES.length():
		clean = clean.replace(SPACES[i], " ")
	var link: RegExMatch = RegEx.create_from_string("([a-z0-9-]+)\\s*\\.\\s*trycloudflare\\s*\\.\\s*com").search(clean)
	if link != null:
		return _checked(link.get_string(1))
	# One group of words with dashes, wherever it is.
	var groups: Array[RegExMatch] = RegEx.create_from_string("(?<![a-z0-9.:/-])[a-z0-9]+(?:-[a-z0-9]+){%d,%d}(?![a-z0-9:/-]|\\.[a-z0-9])"
			% [MIN_WORDS - 1, MAX_WORDS - 1]).search_all(clean)
	if groups.size() == 1:
		return _checked(groups[0].get_string())
	if not groups.is_empty():
		return ""
	# Only words, with spaces between them; what stands before a colon is not part of it.
	var words: PackedStringArray = clean.get_slice(":", clean.get_slice_count(":") - 1) \
			.replace("-", " ").strip_edges().trim_suffix(".").split(" ", false)
	if words.size() < MIN_WORDS or words.size() > MAX_WORDS:
		return ""
	return _checked("-".join(words))


## `code` when it can be one, else "".
static func _checked(code: String) -> String:
	return code if is_code(code) else ""


## True for the bare words: a-z, 0-9 and single dashes between them.
static func is_code(code: String) -> bool:
	if code.is_empty() or code.length() > MAX_LENGTH or RESERVED.has(code) \
			or code.begins_with("-") or code.ends_with("-"):
		return false
	for i: int in code.length():
		var c: int = code.unicode_at(i)
		if not ((c >= 0x61 and c <= 0x7a) or (c >= 0x30 and c <= 0x39) or c == 0x2d):
			return false
	return true


## The full name of the relay's server for `code`; "" when it is not a code.
static func host_name(code: String) -> String:
	return "%s.%s" % [code, DOMAIN] if is_code(code) else ""


## The WebSocket address for `code`; "" when it is not a code.
static func url(code: String) -> String:
	return "wss://%s/" % host_name(code) if is_code(code) else ""

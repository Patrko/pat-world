class_name PlayerNames
extends RefCounted
## Player names as the screen can show them (task 27b). The game's pixel font only has the
## plain ASCII characters; anything else would be drawn as a box with a number in it. So a
## name is shown with the plain letter of each accented one ("Łukasz Zoë" -> "Lukasz Zoe")
## and "?" for what has none. Only for showing and for what is typed into a name field: the
## name in the state stays as it is. Static and pure.

## Plain letters -> the letters shown as them (Latin-1 and Latin Extended-A).
const PLAIN: Dictionary[String, String] = {
	"A": "ÀÁÂÃÄÅĀĂĄ", "AE": "Æ", "C": "ÇĆĈĊČ", "D": "ÐĎĐ", "E": "ÈÉÊËĒĔĖĘĚ", "G": "ĜĞĠĢ", "H": "ĤĦ",
	"I": "ÌÍÎÏĨĪĬĮİ", "J": "Ĵ", "K": "Ķ", "L": "ĹĻĽĿŁ", "N": "ÑŃŅŇŊ", "O": "ÒÓÔÕÖØŌŎŐ", "OE": "Œ",
	"R": "ŔŖŘ", "S": "ŚŜŞŠȘ", "T": "ŢŤŦȚ", "Th": "Þ", "U": "ÙÚÛÜŨŪŬŮŰŲ", "W": "Ŵ", "Y": "ÝŶŸ", "Z": "ŹŻŽ",
	"a": "àáâãäåāăą", "ae": "æ", "c": "çćĉċč", "d": "ðďđ", "e": "èéêëēĕėęě", "g": "ĝğġģ", "h": "ĥħ",
	"i": "ìíîïĩīĭįı", "j": "ĵ", "k": "ķ", "l": "ĺļľŀł", "n": "ñńņňŋ", "o": "òóôõöøōŏő", "oe": "œ",
	"r": "ŕŗř", "s": "śŝşšș", "ss": "ß", "t": "ţťŧț", "th": "þ", "u": "ùúûüũūŭůűų", "w": "ŵ", "y": "ýŷÿ",
	"z": "źżž", "'": "‘’´", "-": "‐‑‒–—",
}
const UNKNOWN: String = "?"

static var _plain_of: Dictionary[String, String] = {}


## `player_name` in characters the font has.
static func shown(player_name: String) -> String:
	return _convert(player_name, UNKNOWN)


## What a name field keeps of `text`: as shown(), but without the characters that cannot be
## shown at all, and not longer than a name may be.
static func typed(text: String) -> String:
	return _convert(text, "").left(Presence.NAME_MAX_LENGTH)


## Makes `field` a name field: at most as long as a name, only characters that can be shown.
static func set_up_field(field: LineEdit) -> void:
	field.max_length = Presence.NAME_MAX_LENGTH
	field.text_changed.connect(func(text: String) -> void:
		var kept: String = typed(text)
		if kept != text:
			var from_end: int = text.length() - field.caret_column
			field.text = kept
			field.caret_column = maxi(kept.length() - from_end, 0))


static func _convert(text: String, unknown: String) -> String:
	if _plain_of.is_empty():
		for plain: String in PLAIN:
			for letter: String in PLAIN[plain]:
				_plain_of[letter] = plain
	var out: String = ""
	for letter: String in text:
		var code: int = letter.unicode_at(0)
		out += letter if code >= 0x20 and code < 0x7f else String(_plain_of.get(letter, unknown))
	return out

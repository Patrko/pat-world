class_name AccessOptions
extends RefCounted
## The settings of the Access tab that many views ask about (SPEC 11.9). GameSettings
## writes them whenever it applies the settings; views only read them, when they draw or
## when something happens, so a change shows at once.
##
## - colour_blind_markers: things told apart by colour also get different shapes (friends,
##   quest marks on the map, the placement ghost);
## - reduce_flashing: no white hit flashes, no lightning over the whole screen, no blinking
##   warnings. An effect that lights up the screen or a sprite for a moment asks
##   allows_flashing() first and shows something calm instead;
## - big_messages: messages on the screen use message_font_size() (twice as big, still
##   whole pixels).

## Big messages break into lines of this many pixels.
const BIG_LINE_WIDTH: int = 400

static var colour_blind_markers: bool = false
static var reduce_flashing: bool = false
static var big_messages: bool = false


static func allows_flashing() -> bool:
	return not reduce_flashing


## Font size of messages: the theme's, or twice that.
static func message_font_size() -> int:
	return TextWrap.theme_font_size() * (2 if big_messages else 1)


## Writes the message `text` in `label` at message_font_size() (an override only while the
## text is big); a big one longer than `width` px gets more lines. Call it again when the
## message is shown again: the setting may have changed.
static func show_message(label: Label, text: String, width: int = BIG_LINE_WIDTH) -> void:
	label.text = TextWrap.wrap(text, TextWrap.theme_font(), message_font_size(), width) if big_messages else text
	if big_messages:
		label.add_theme_font_size_override(&"font_size", message_font_size())
	elif label.has_theme_font_size_override(&"font_size"):
		label.remove_theme_font_size_override(&"font_size")


static func take(settings: SettingsModel) -> void:
	colour_blind_markers = settings.colour_blind_markers
	reduce_flashing = settings.reduce_flashing
	big_messages = settings.big_messages

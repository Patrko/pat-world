class_name InteractionPrompt
extends PanelContainer
## HUD interaction prompt (SPEC 8): "[E] <verb>" in a small panel (theme SmallPanel),
## the key in the highlight colour and the verb in the text colour. Purely visual: the
## HUD sets the verb (HudModel.interaction_verb()) and places it above the target tile
## (HudModel.prompt_position()).

const KEY_TEXT: String = "[E]"

var key_label: Label = null
var verb_label: Label = null


func _init() -> void:
	name = "Prompt"
	theme_type_variation = &"SmallPanel"
	mouse_filter = MOUSE_FILTER_IGNORE
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 3)
	add_child(row)
	key_label = Label.new()
	key_label.name = "Key"
	key_label.text = KEY_TEXT
	key_label.theme_type_variation = &"LabelHighlight"
	key_label.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(key_label)
	verb_label = Label.new()
	verb_label.name = "Verb"
	verb_label.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(verb_label)


## Shows `verb` after the key; the panel shrinks or grows to fit.
func set_verb(verb: String) -> void:
	if verb_label.text == verb:
		return
	verb_label.text = verb
	reset_size()


func verb() -> String:
	return verb_label.text

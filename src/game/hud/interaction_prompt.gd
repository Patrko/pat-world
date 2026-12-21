class_name InteractionPrompt
extends PanelContainer
## HUD interaction prompt (SPEC 9.3): "[E] <verb>" in a small panel (theme SmallPanel),
## the key in the highlight colour (GOLD) and the verb in the text colour (CREAM), with
## a 3 px pointer (ui/prompt_pointer_*.png) on the panel's edge facing the target:
## under the panel when it sits above the target, over it below, at its left edge
## beside it. Purely visual: the HUD sets the verb (HudModel.interaction_verb()),
## places it off the target's bracket bounds (HudModel.prompt_position()) and aims the
## pointer (set_pointer(), HudModel.prompt_side() / prompt_pointer()).

const KEY_TEXT: String = "[E]"
const POINTER_DOWN: Texture2D = preload("res://assets/placeholder/ui/prompt_pointer_down.png")
const POINTER_UP: Texture2D = preload("res://assets/placeholder/ui/prompt_pointer_up.png")
const POINTER_LEFT: Texture2D = preload("res://assets/placeholder/ui/prompt_pointer_left.png")
## Column (row for the left pointer) of the pointer's tip in its texture.
const POINTER_TIP: int = 3

var key_label: Label = null
var verb_label: Label = null
## HudModel.PROMPT_ABOVE / PROMPT_BELOW / PROMPT_RIGHT.
var pointer_side: StringName = HudModel.PROMPT_ABOVE
## The pointer tip's position along the panel edge (HudModel.prompt_pointer()).
var pointer_at: int = HudModel.POINTER_INSET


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


## Puts the pointer on the edge facing the target (`side`, HudModel.PROMPT_*) with its
## tip `at` px along that edge.
func set_pointer(side: StringName, at: int) -> void:
	if side == pointer_side and at == pointer_at:
		return
	pointer_side = side
	pointer_at = at
	queue_redraw()


func _draw() -> void:
	match pointer_side:
		HudModel.PROMPT_BELOW:
			draw_texture(POINTER_UP, Vector2(pointer_at - POINTER_TIP, -HudModel.PROMPT_POINTER))
		HudModel.PROMPT_RIGHT:
			draw_texture(POINTER_LEFT, Vector2(-HudModel.PROMPT_POINTER, pointer_at - POINTER_TIP))
		_:
			draw_texture(POINTER_DOWN, Vector2(pointer_at - POINTER_TIP, size.y - 1))

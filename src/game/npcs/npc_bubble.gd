class_name NpcBubble
extends Node2D
## Quest bubble above an NPC (task 19b): "!" (a quest to offer) or "?" (one to turn
## in) in the 5x7 pixel font, highlight colour with the font's 1 px INK outline, as the
## enemy notice mark. A child of the NpcView (origin = the feet); the view sets
## `kind`, the glyph's centred baseline `anchor` and the 1 px bob (`bob`). Unshaded,
## so it reads at night. With colour-blind markers on (AccessOptions) the two are signs of
## different shapes: a gold diamond and a cream round. Redraws only when the glyph changes;
## the bob moves the node in whole pixels.
## View only.

const FONT: FontFile = preload("res://assets/placeholder/ui/font_5x7.fnt")
const FONT_SIZE: int = 8
## SPEC 9.1: GOLD highlight, UI_EDGE outline.
const HIGHLIGHT: Color = Color("ffd23f") # GOLD (SPEC 9.1)
const INK: Color = Color("0e0a1c") # UI_EDGE
const Z_INDEX: int = 15

## NpcRules.BUBBLE_*; BUBBLE_NONE hides it.
var kind: StringName = NpcRules.BUBBLE_NONE
## Baseline centre of the glyph (its bottom pixel row ends here; the outline adds 1 px
## around), relative to the NPC's feet, whole pixels.
var anchor: Vector2 = Vector2.ZERO
## Vertical bob in pixels (0 or -1).
var bob: int = 0
var _signs: bool = false


func _init() -> void:
	name = "Bubble"
	z_index = Z_INDEX
	visible = false
	var unshaded: CanvasItemMaterial = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


## Shows `p_kind` (BUBBLE_NONE hides) with its baseline centre at `p_anchor` and `p_bob`.
func show_kind(p_kind: StringName, p_anchor: Vector2, p_bob: int) -> void:
	if p_kind != kind or _signs != AccessOptions.colour_blind_markers:
		kind = p_kind
		_signs = AccessOptions.colour_blind_markers
		queue_redraw()
	visible = kind != NpcRules.BUBBLE_NONE
	anchor = p_anchor.round()
	bob = p_bob
	position = anchor + Vector2(0, bob)


## Glyph height above the baseline (7 for the 5x7 font), for stacking the label above.
static func glyph_ascent() -> int:
	if AccessOptions.colour_blind_markers:
		return UiAssets.MARKERS_CELL - 1
	return int(ceilf(FONT.get_ascent(FONT_SIZE)))


func _draw() -> void:
	var text: String = NpcRules.bubble_text(kind)
	if text.is_empty():
		return
	if _signs:
		var shape: Texture2D = UiAssets.shape_marker(&"quest_offer" if kind == NpcRules.BUBBLE_OFFER else &"quest_turn_in")
		draw_texture(shape, Vector2(-floorf(UiAssets.MARKERS_CELL * 0.5), 1 - UiAssets.MARKERS_CELL))
		return
	var size: Vector2 = FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var left: float = -roundf(ceilf(size.x) * 0.5)
	var baseline: Vector2 = Vector2(left, 0.0)
	draw_string_outline(FONT, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 1, INK)
	draw_string(FONT, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, HIGHLIGHT)

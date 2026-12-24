class_name EmoteBubble
extends TextureRect
## A small picture in a bubble over an NPC's head (SPEC 11.8), with a little pop: it comes up
## from below, one pixel too high, and settles. View only: PeopleBubbles places it.

## Npcs.EMOTES -> the picture (UiAssets.emote).
const PICTURES: Dictionary[StringName, StringName] = {
	&"wave": &"wave", &"alarm": &"exclaim", &"sleepy": &"sleep", &"heart": &"heart", &"happy": &"happy",
	&"unsure": &"question",
}
const SIZE: Vector2i = Vector2i(16, 16)
## The part BubbleLayout places: the picture without its tail.
const BOX: Vector2i = Vector2i(16, 12)
const SECONDS: float = 1.8
const FADE_SECONDS: float = 0.15
## [until second, pixels below its place].
const POP: Array[Array] = [[0.05, 4], [0.1, 1], [0.18, -2], [0.26, -1]]

var entity_id: int = 0
var emote: StringName = &""
var last: Rect2i = Rect2i()

var _age: float = 0.0
var _place: Vector2 = Vector2.ZERO


func _init(p_entity_id: int = 0, p_emote: StringName = &"") -> void:
	name = "Emote%d" % p_entity_id
	entity_id = p_entity_id
	emote = p_emote
	texture = UiAssets.emote(PICTURES.get(emote, &"exclaim"))
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(SIZE)
	visible = false


func show_at(rect: Rect2i, anchor: Vector2i) -> void:
	last = Rect2i(rect.position - anchor, rect.size)
	_place = Vector2(rect.position)
	position = _place + Vector2(0, pop_offset(_age))
	visible = true


func advance(delta: float) -> bool:
	_age += delta
	modulate.a = clampf((SECONDS - _age) / FADE_SECONDS, 0.0, 1.0)
	return _age < SECONDS


static func pop_offset(age: float) -> int:
	for step: Array in POP:
		if age < float(step[0]):
			return int(step[1])
	return 0

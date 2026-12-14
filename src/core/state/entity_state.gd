class_name EntityState
extends RefCounted
## A non-player thing that lives on the map: enemy, NPC, item on the ground, projectile.

const KIND_ENEMY: StringName = &"enemy"
const KIND_NPC: StringName = &"npc"
const KIND_GROUND_ITEM: StringName = &"ground_item"
const KIND_PROJECTILE: StringName = &"projectile"

var id: int = 0
## One of the KIND_* constants.
var kind: StringName = &""
## Id of the definition in data/ (enemy def, NPC def, item def...).
var def_id: StringName = &""
## World position in pixels.
var position: Vector2 = Vector2.ZERO
## Pixels per tick.
var velocity: Vector2 = Vector2.ZERO
var facing: Vector2i = Vector2i.DOWN
var hp: int = 0
var ai_state: StringName = &""
## Kind-specific extra data. Values must be JSON-native (String, float, bool, Array,
## Dictionary with String keys): numbers come back from a save as float.
var data: Dictionary = {}


func _init(p_id: int = 0, p_kind: StringName = &"", p_def_id: StringName = &"") -> void:
	id = p_id
	kind = p_kind
	def_id = p_def_id


func to_dict() -> Dictionary:
	return {
		"id": id,
		"kind": String(kind),
		"def_id": String(def_id),
		"position": SerialUtil.vec2_to(position),
		"velocity": SerialUtil.vec2_to(velocity),
		"facing": SerialUtil.vec2i_to(facing),
		"hp": hp,
		"ai_state": String(ai_state),
		"data": data.duplicate(true),
	}


static func from_dict(d: Dictionary) -> EntityState:
	var e: EntityState = EntityState.new(
			SerialUtil.to_int(d.get("id"), 0),
			SerialUtil.to_string_name(d.get("kind")),
			SerialUtil.to_string_name(d.get("def_id")))
	e.position = SerialUtil.vec2_from(d.get("position"))
	e.velocity = SerialUtil.vec2_from(d.get("velocity"))
	e.facing = SerialUtil.vec2i_from(d.get("facing"), Vector2i.DOWN)
	e.hp = SerialUtil.to_int(d.get("hp"), 0)
	e.ai_state = SerialUtil.to_string_name(d.get("ai_state"))
	e.data = SerialUtil.to_dict(d.get("data")).duplicate(true)
	return e

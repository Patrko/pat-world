class_name NpcState
extends RefCounted
## Bookkeeping for one NPC (NpcDef) in a world, kept in GameState.npcs by NPC id. Its
## body on the map is an EntityState (kind npc); this survives while the body is away
## (the wandering trader between visits).

## NpcDef id.
var def_id: StringName = &""
## Id of its EntityState on the map; 0 = not on the map.
var entity_id: int = 0
## Tile it wanders around (dwelling NPCs: in front of the door; the trader: where it
## arrived).
var home_tile: Vector2i = Vector2i.ZERO
## Wandering trader: the ClockState.day its visit was last decided (TraderSystem);
## -1 = never. Unused by dwelling NPCs.
var schedule_day: int = -1


func _init(p_def_id: StringName = &"") -> void:
	def_id = p_def_id


func to_dict() -> Dictionary:
	return {
		"def_id": String(def_id),
		"entity_id": entity_id,
		"home_tile": SerialUtil.vec2i_to(home_tile),
		"schedule_day": schedule_day,
	}


static func from_dict(d: Dictionary) -> NpcState:
	var n: NpcState = NpcState.new(SerialUtil.to_string_name(d.get("def_id")))
	n.entity_id = maxi(SerialUtil.to_int(d.get("entity_id"), 0), 0)
	n.home_tile = SerialUtil.vec2i_from(d.get("home_tile"), Vector2i.ZERO)
	n.schedule_day = SerialUtil.to_int(d.get("schedule_day"), -1)
	return n

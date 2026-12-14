class_name PlayerState
extends RefCounted
## One player's state. Default values are a new character (placeholders, tuned later).

const STAT_KEYS: Array[StringName] = [&"str", &"def", &"vit", &"agi"]
const DEFAULT_STAT: int = 5

var id: int = 0
## World position in pixels.
var position: Vector2 = Vector2.ZERO
## One of Vector2i.UP / DOWN / LEFT / RIGHT.
var facing: Vector2i = Vector2i.DOWN
var hp: int = 100
var max_hp: int = 100
## 0..100.
var hunger: float = 100.0
var stamina: float = 100.0
var max_stamina: float = 100.0
var level: int = 1
var xp: int = 0
## Stat key (STAT_KEYS) -> points.
var stats: Dictionary[StringName, int] = {&"str": DEFAULT_STAT, &"def": DEFAULT_STAT, &"vit": DEFAULT_STAT, &"agi": DEFAULT_STAT}
var inventory: Inventory = Inventory.new()
## Selected hotbar slot, 0..Inventory.HOTBAR_SIZE - 1.
var hotbar_index: int = 0
## Equipment slot -> item id.
var equipment: Dictionary[StringName, StringName] = {}
var spawn_point: Vector2 = Vector2.ZERO


func _init(p_id: int = 0) -> void:
	id = p_id


func to_dict() -> Dictionary:
	var stats_out: Dictionary = {}
	for key: StringName in stats:
		stats_out[String(key)] = stats[key]
	var equipment_out: Dictionary = {}
	for slot: StringName in equipment:
		equipment_out[String(slot)] = String(equipment[slot])
	return {
		"id": id,
		"position": SerialUtil.vec2_to(position),
		"facing": SerialUtil.vec2i_to(facing),
		"hp": hp,
		"max_hp": max_hp,
		"hunger": hunger,
		"stamina": stamina,
		"max_stamina": max_stamina,
		"level": level,
		"xp": xp,
		"stats": stats_out,
		"inventory": inventory.to_dict(),
		"hotbar_index": hotbar_index,
		"equipment": equipment_out,
		"spawn_point": SerialUtil.vec2_to(spawn_point),
	}


## Missing fields keep the new-character defaults.
static func from_dict(d: Dictionary) -> PlayerState:
	var p: PlayerState = PlayerState.new(SerialUtil.to_int(d.get("id"), 0))
	p.position = SerialUtil.vec2_from(d.get("position"), p.position)
	var saved_facing: Vector2i = SerialUtil.vec2i_from(d.get("facing"), p.facing)
	if absi(saved_facing.x) + absi(saved_facing.y) == 1:
		p.facing = saved_facing
	p.hp = SerialUtil.to_int(d.get("hp"), p.hp)
	p.max_hp = SerialUtil.to_int(d.get("max_hp"), p.max_hp)
	p.hunger = SerialUtil.to_float(d.get("hunger"), p.hunger)
	p.stamina = SerialUtil.to_float(d.get("stamina"), p.stamina)
	p.max_stamina = SerialUtil.to_float(d.get("max_stamina"), p.max_stamina)
	p.level = SerialUtil.to_int(d.get("level"), p.level)
	p.xp = SerialUtil.to_int(d.get("xp"), p.xp)
	var saved_stats: Dictionary = SerialUtil.to_dict(d.get("stats"))
	for key: Variant in saved_stats:
		var stat: StringName = SerialUtil.to_string_name(key)
		if not stat.is_empty():
			p.stats[stat] = SerialUtil.to_int(saved_stats[key], DEFAULT_STAT)
	p.inventory = Inventory.from_dict(SerialUtil.to_dict(d.get("inventory")))
	p.hotbar_index = clampi(SerialUtil.to_int(d.get("hotbar_index"), 0), 0, Inventory.HOTBAR_SIZE - 1)
	var saved_equipment: Dictionary = SerialUtil.to_dict(d.get("equipment"))
	for key: Variant in saved_equipment:
		var slot: StringName = SerialUtil.to_string_name(key)
		var item_id: StringName = SerialUtil.to_string_name(saved_equipment[key])
		if not slot.is_empty() and not item_id.is_empty():
			p.equipment[slot] = item_id
	p.spawn_point = SerialUtil.vec2_from(d.get("spawn_point"), p.spawn_point)
	return p

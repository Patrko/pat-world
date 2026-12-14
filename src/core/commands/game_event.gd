class_name GameEvent
extends RefCounted
## Something that happened in the simulation, produced by a Command or a System and
## broadcast by GameServer to views. Events describe changes; they never cause them.

var type: StringName = &""
var data: Dictionary = {}
## Player the event concerns; 0 = global (everyone).
var player_id: int = 0


func _init(p_type: StringName = &"", p_data: Dictionary = {}, p_player_id: int = 0) -> void:
	type = p_type
	data = p_data
	player_id = p_player_id

class_name StructureCracks
extends RefCounted
## Cracks on damaged structures (SPEC 11.5): light ones below two thirds of the health,
## heavy ones below one third. They are a material on the structure's own sprite
## (cracks.gdshader), so they move with it. One material per look, shared by every piece.
## View only.

const LEVEL_NONE: int = 0
const LEVEL_LIGHT: int = 1
const LEVEL_HEAVY: int = 2
const LIGHT_BELOW: float = 2.0 / 3.0
const HEAVY_BELOW: float = 1.0 / 3.0

const SHADER: Shader = preload("res://src/game/world/cracks.gdshader")
const WALL_ART: String = "res://assets/placeholder/structures/wall_cracks.png"
const DOOR_ART: String = "res://assets/placeholder/structures/door_cracks.png"
## Heavy frames after the light ones in each sheet.
const WALL_HEAVY: int = 16
const DOOR_HEAVY: int = 4

static var _materials: Dictionary[Vector3i, ShaderMaterial] = {}


## LEVEL_* of a structure with `hp` of `max_hp`.
static func level(hp: int, max_hp: int) -> int:
	if max_hp <= 0 or hp >= max_hp:
		return LEVEL_NONE
	var part: float = float(hp) / float(max_hp)
	if part < HEAVY_BELOW:
		return LEVEL_HEAVY
	return LEVEL_LIGHT if part < LIGHT_BELOW else LEVEL_NONE


## Frame of the crack sheet for structure `id` showing `sprite_frame` with autotile `mask`:
## doors follow their own frame, walls their mask, everything else the single piece.
static func frame_for(id: StringName, mask: int, sprite_frame: int, p_level: int) -> int:
	if StructureLooks.kind_of(id) == StructureLooks.KIND_DOOR:
		return sprite_frame + (DOOR_HEAVY if p_level == LEVEL_HEAVY else 0)
	var base: int = mask & 15 if StructureLooks.kind_of(id) == StructureLooks.KIND_AUTOTILE else 0
	return base + (WALL_HEAVY if p_level == LEVEL_HEAVY else 0)


## Puts the cracks for `p_level` on `sprite` (set up by StructureLooks.apply()), or takes
## them off.
static func dress(sprite: Sprite2D, id: StringName, mask: int, p_level: int) -> void:
	if p_level == LEVEL_NONE:
		sprite.material = null
		return
	var is_door: bool = StructureLooks.kind_of(id) == StructureLooks.KIND_DOOR
	var frame: int = frame_for(id, mask, sprite.frame, p_level)
	var key: Vector3i = Vector3i(1 if is_door else 0, frame, sprite.hframes)
	var material: ShaderMaterial = _materials.get(key, null)
	if material == null:
		material = ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter(&"cracks", StructureLooks.texture_at(DOOR_ART if is_door else WALL_ART))
		material.set_shader_parameter(&"crack_frame", frame)
		material.set_shader_parameter(&"columns", sprite.hframes)
		_materials[key] = material
	sprite.material = material

class_name PlacementGhost
extends Node2D
## Placement preview (SPEC 4.7): the structure the player holds, drawn on the target
## tile semi-transparent and tinted green when it can be placed there or red when not
## (Building.place_check(), the same rule PlaceStructureCommand validates). The shader is
## unshaded and keeps the art's INK outline dark, so the ghost reads the same by day, at
## night and in firelight (task 24b). With colour-blind markers on (AccessOptions) a sign in
## the tile's corner says the same: a round tick or a square cross. Walls and
## fences show the shape they would join into (WorldChanges.connect_mask()). View only:
## reads state, never changes it.
##
## The player controller drives it: call update_for(state, player_id, tile) each frame
## with the targeted tile (it hides itself when the held item is not placeable), hide()
## when not building. Add it as a child of the WorldView after the view's layers (e.g.
## world_view.add_child(ghost)), so it draws above the ground, floors and entities.

const SHADER: Shader = preload("res://src/game/world/ghost.gdshader")
## Tints (bar palette, SPEC 9.1): GREEN (stamina), RED (health).
const VALID_TINT: Color = Color("5de05a")
const INVALID_TINT: Color = Color("ff4d4d")
## Luminance (LUMA weights) below which the shader leaves a pixel alone as outline: INK
## (#1a1230) is 0.09, the darkest fill (UMBER #5a2e1a) 0.22.
const INK_LUMINANCE: float = 0.14
## Top-left of the sign from the tile's: over its lower right corner.
const SIGN_OFFSET: Vector2 = Vector2(9, 9)
const LUMA: Vector3 = Vector3(0.299, 0.587, 0.114)

## Whether the last shown placement is valid.
var valid: bool = false
## Building.place_check() reason of the last update_for() ("" when valid).
var reason: String = ""
## Tile and structure id last shown.
var tile: Vector2i = Vector2i.ZERO
var structure_id: StringName = &""

var _sprite: Sprite2D = null
var _material: ShaderMaterial = null
var _sign: Sprite2D = null


func _init() -> void:
	name = "PlacementGhost"
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"ink_luminance", INK_LUMINANCE)
	_material.set_shader_parameter(&"luma", LUMA)
	_sprite = Sprite2D.new()
	_sprite.name = "Sprite"
	_sprite.centered = false
	_sprite.material = _material
	add_child(_sprite)
	_sign = Sprite2D.new()
	_sign.name = "Sign"
	_sign.centered = false
	_sign.visible = false
	var unshaded: CanvasItemMaterial = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_sign.material = unshaded
	add_child(_sign)
	visible = false


## Shows the structure that `player_id` holds on `p_tile`, valid or not by
## Building.place_check(); hides when the player holds nothing placeable. Returns
## whether it is valid.
func update_for(state: GameState, player_id: int, p_tile: Vector2i) -> bool:
	var player: PlayerState = state.players.get(player_id, null)
	var def: StructureDef = null if player == null else Building.held_structure(player)
	if def == null:
		visible = false
		valid = false
		reason = "not placeable"
		return false
	reason = Building.place_check(state, player_id, p_tile)
	var mask: int = WorldChanges.connect_mask(state.world, p_tile, def.connect_group)
	show_structure(def.id, p_tile, reason.is_empty(), mask)
	return valid


## Shows structure `id` on `p_tile` tinted as `p_valid`, with autotile `mask` (walls,
## fences; for a door it picks the wall run). Floors show their tile. Hides for an id
## without art.
func show_structure(id: StringName, p_tile: Vector2i, p_valid: bool, mask: int = 0) -> void:
	structure_id = id
	tile = p_tile
	valid = p_valid
	if StructureLooks.has_look(id):
		StructureLooks.apply(_sprite, id, p_tile, StructureLooks.frame_for(id, mask, false, 0, p_tile))
	elif StructureLooks.FLOOR_ART.has(id):
		_sprite.texture = StructureLooks.texture_at(str(StructureLooks.FLOOR_ART[id]))
		_sprite.hframes = 1
		_sprite.frame = 0
		_sprite.position = Vector2(p_tile * WorldMap.TILE_SIZE)
		_sprite.offset = Vector2.ZERO
	else:
		visible = false
		return
	_material.set_shader_parameter(&"tint", VALID_TINT if p_valid else INVALID_TINT)
	_sign.visible = AccessOptions.colour_blind_markers
	if _sign.visible:
		_sign.texture = UiAssets.shape_marker(&"spot_free" if p_valid else &"spot_blocked")
		_sign.position = Vector2(p_tile * WorldMap.TILE_SIZE) + SIGN_OFFSET
	visible = true

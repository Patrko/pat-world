class_name TroddenLook
extends RefCounted
## A bush a giant has walked over lies flat on its tile, under everybody's feet
## (WorldState.is_trodden), until it grows back (WorldView.set_node_visual). View only.

const FLAT: float = 0.5
## Free pixels under the flat picture.
const GROUND_PX: int = 3


## Presses the node on `tile` flat when the state says so; true when it is flat now.
static func apply(world_view: WorldView, world: WorldState, tile: Vector2i) -> bool:
	if not world.is_trodden(tile):
		return false
	var sprite: Sprite2D = world_view.node_sprite(tile)
	if sprite == null or sprite.texture == null:
		return false
	if sprite.scale.y == FLAT:
		return true
	var tile_px: int = WorldMap.TILE_SIZE
	sprite.scale = Vector2(1.0, FLAT)
	# Sorted at the tile's top edge: the feet are drawn over it.
	sprite.position.y = float(tile.y * tile_px)
	sprite.offset.y = float(tile_px - GROUND_PX) / FLAT - sprite.texture.get_size().y
	return true

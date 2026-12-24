class_name WastesGround
extends Sprite2D
## Flat colours over the ash, basalt and lava of the Ember Wastes, drawn between the ground
## and everything on it, until they have their own terrain tiles (DualGrid shows rocky
## ground there). One texture with a pixel per tile. View only.

## SPEC 11.11: the ash ramp and the ember colour.
const COLORS: Dictionary[int, Color] = {
	Terrain.ASH: Color("4a4652"),
	Terrain.BASALT: Color("2c2a33"),
	Terrain.LAVA: Color("f0501e"),
}


static func create() -> WastesGround:
	var out: WastesGround = WastesGround.new()
	out.name = "WastesGround"
	out.centered = false
	out.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	out.scale = Vector2(WorldMap.TILE_SIZE, WorldMap.TILE_SIZE)
	return out


## Shows the wastes of `map`; nothing when it has none (null: clears).
func show_map(map: WorldMap) -> void:
	texture = null
	if map == null or not map.terrain.has(Terrain.ASH):
		return
	var image: Image = Image.create_empty(map.width, map.height, false, Image.FORMAT_RGBA8)
	for terrain: int in COLORS:
		var i: int = map.terrain.find(terrain)
		while i >= 0:
			@warning_ignore("integer_division")
			image.set_pixel(i % map.width, i / map.width, COLORS[terrain])
			i = map.terrain.find(terrain, i + 1)
	texture = ImageTexture.create_from_image(image)

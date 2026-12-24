class_name LightLayer
extends Node2D
## Glow of the light sources (task 7b): one PointLight2D (blend mode Add) per entry of
## WorldState.light_sources(), on the world canvas, so it brightens the world through
## the NightTint CanvasModulate while the HUD (own CanvasLayer) and unshaded items stay
## untouched, plus per light an unshaded `Glow` sprite that paints the warm orange pool
## on the ground (task 23c). The glows live in `glow_root`: main.gd puts it in the
## WorldView just under the y-sorted entities (place_glows_under()), so the pool colours
## the ground and floors while characters, trees and structures are lit by the light
## alone; left unplaced, it goes under the entities of a parent WorldView (the menu
## backdrop) or becomes this node's child (over everything) on entering the tree.
## Add it to the game scene next to NightTint; it builds itself from
## GameServer.state.world in _ready() and then redraws only the tile of each
## structure_placed / structure_removed (refresh_tile()). View only: reads state.
##
## Look:
## - Light texture: a radial GradientTexture2D generated once per radius (radius_tiles x
##   16 px, 1 texel = 1 world pixel), in LIGHT_BANDS stepped rings (constant
##   interpolation), each about half the one inside and dark from 0.55 of the radius on,
##   so it lifts the art near the flame and ends where the glow's rim starts to dither
##   (campfire: 2.75 tiles); farther out it would show as a pale disc on snow (task 26b).
## - Colour (task 23c): a 2D light multiplies its colour by the art's own colour, so an
##   amber light on green grass under the blue night tint read green. So the
##   PointLight2D is a modest warm light that brings back the art's colours and
##   contrast, and the Glow paints the orange: blend Mix (normal alpha), unshaded
##   (neither the tint nor the lights touch it), its modulate the look's "glow" orange
##   at "glow_alpha". Mixing toward a fixed orange caps overlapping pools: two pools give
##   1 - (1 - a)(1 - b) of the same orange, so they read as one brighter pool and can
##   never pass that orange into red (additive glows stacked into saturated red). Glow
##   reach per look ("glow_tiles"): campfire 3.25 tiles, torch 2.5, furnace 2, lantern 4.
## - Falloff (task 24b): a thin orange over dark green grass mixes to olive (over blue
##   rocky ground to mauve), so the pool never gets thin: GLOW_BANDS keep every lit pixel
##   at a high alpha with a slightly deeper orange outward, and the pool fades by dither
##   density instead (4x4 Bayer, make_glow_image(), whole pixels, no blur): fewer and
##   fewer orange pixels towards the rim, bare ground between them. For the same reason it
##   does not fade in at dusk: it grows from the flame outward (glow.gdshader `growth`).
## - Energy follows darkness_at(): 0 in full daylight (lights hidden), full at night,
##   smooth through dusk and dawn, so lights never wash out the day; the glow's growth
##   (the part of its reach that is lit) is the same value.
## - Flicker: campfire and torch light energy and scale, and glow alpha, wobble by a few
##   per cent (two sines with frequencies and phases seeded from the tile: deterministic
##   per light, view only); furnace and lantern glow steadily. The glow is never scaled (its
##   dither stays on whole pixels).

const TILE: int = 16
## Light falloff: [offset (0 = centre, 1 = rim), brightness], constant interpolation.
const LIGHT_BANDS: Array[Array] = [[0.0, 1.0], [0.3, 0.5], [0.45, 0.25], [0.55, 0.0]]
## Glow falloff: [start offset (0 = centre, 1 = glow_tiles), alpha, green factor (below 1
## = deeper orange), width of the dithered fade into the next band (RIM_FADE after the
## last) at the band's outer end, fraction of the reach].
const GLOW_BANDS: Array[Array] = [[0.0, 1.0, 1.0, 0.12], [0.5, 0.9, 0.95, 0.12], [0.7, 0.82, 0.9, RIM_FADE]]
## Width of the dithered front of the pool (its rim when fully grown), fraction of the reach.
const RIM_FADE: float = 0.22
const GLOW_SHADER: Shader = preload("res://src/game/lighting/glow.gdshader")
const GROWTH: StringName = &"growth"
## 4x4 ordered dither matrix, rows of 0..15.
const BAYER: PackedInt32Array = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
## Look per structure id: light colour, peak light energy at full darkness, glow orange,
## its peak alpha at the centre at full darkness, glow reach in tiles, flicker on/off,
## light centre offset from the tile's top-left (the flame of the sprite). The lantern (SPEC
## 10.2) is paler than fire, burns steadily and reaches farther than the torch.
const LOOKS: Dictionary = {
	&"campfire": {"color": Color(1.0, 0.4, 0.2), "energy": 0.5, "glow": Color(1.0, 0.47, 0.02),
		"glow_alpha": 0.64, "glow_tiles": 3.25, "flicker": true, "offset": Vector2(8, 10)},
	&"torch": {"color": Color(1.0, 0.42, 0.22), "energy": 0.45, "glow": Color(1.0, 0.48, 0.03),
		"glow_alpha": 0.64, "glow_tiles": 2.5, "flicker": true, "offset": Vector2(8, 6)},
	&"furnace": {"color": Color(1.0, 0.34, 0.16), "energy": 0.45, "glow": Color(1.0, 0.42, 0.02),
		"glow_alpha": 0.6, "glow_tiles": 2.0, "flicker": false, "offset": Vector2(8, 10)},
	&"lantern": {"color": Color(1.0, 0.5, 0.25), "energy": 0.5, "glow": Color(1.0, 0.54, 0.14),
		"glow_alpha": 0.7, "glow_tiles": 4.0, "flicker": false, "offset": Vector2(8, 9)},
	&"wall_torch": {"color": Color(1.0, 0.42, 0.22), "energy": 0.45, "glow": Color(1.0, 0.48, 0.03),
		"glow_alpha": 0.64, "glow_tiles": 2.5, "flicker": true, "offset": Vector2(8, 4)},
	&"brazier": {"color": Color(1.0, 0.4, 0.2), "energy": 0.5, "glow": Color(1.0, 0.47, 0.02),
		"glow_alpha": 0.64, "glow_tiles": 3.25, "flicker": true, "offset": Vector2(8, 8)},
	&"street_lamp": {"color": Color(1.0, 0.55, 0.28), "energy": 0.5, "glow": Color(1.0, 0.6, 0.2),
		"glow_alpha": 0.66, "glow_tiles": 4.0, "flicker": false, "offset": Vector2(8, 9)},
	&"star_lamp": {"color": Color(0.5, 0.45, 1.0), "energy": 0.5, "glow": Color(0.5, 0.4, 0.92),
		"glow_alpha": 0.42, "glow_tiles": 4.5, "flicker": false, "offset": Vector2(8, 9)},
	&"cauldron": {"color": Color(1.0, 0.42, 0.22), "energy": 0.4, "glow": Color(1.0, 0.47, 0.02),
		"glow_alpha": 0.6, "glow_tiles": 1.5, "flicker": true, "offset": Vector2(8, 13)},
	&"teleporter": {"color": Color(0.44, 0.82, 1.0), "energy": 0.4, "glow": Color(0.44, 0.82, 1.0),
		"glow_alpha": 0.5, "glow_tiles": 1.5, "flicker": false, "offset": Vector2(8, 9)},
}
## For a light source id missing from LOOKS.
const DEFAULT_LOOK: Dictionary = {"color": Color(1.0, 0.42, 0.22), "energy": 0.45, "glow": Color(1.0, 0.48, 0.03),
		"glow_alpha": 0.64, "glow_tiles": 2.5, "flicker": true, "offset": Vector2(8, 8)}
## Flicker amplitude (fraction, +-) of energy and of texture scale.
const ENERGY_FLICKER: float = 0.06
const SCALE_FLICKER: float = 0.03
## Flicker frequency ranges, rad/s, of the slow and the fast sine.
const SLOW_FREQ: Vector2 = Vector2(4.0, 7.0)
const FAST_FREQ: Vector2 = Vector2(11.0, 17.0)

## One light on the map.
class Entry:
	var light: PointLight2D
	## Orange pool on the ground, in glow_root (shown with the light).
	var glow: Sprite2D
	var glow_color: Color
	var glow_alpha: float
	var energy: float
	var flicker: bool
	## [slow freq, slow phase, fast freq, fast phase].
	var params: PackedFloat32Array

var _entries: Dictionary[Vector2i, Entry] = {}
## Radius in px -> texture, shared by every light (glow) of that radius.
var _textures: Dictionary[int, Texture2D] = {}
var _glow_textures: Dictionary[int, Texture2D] = {}
var _time: float = 0.0
var _darkness: float = 0.0
## Shared by every glow (GLOW_SHADER: mix, unshaded).
var _glow_mat: ShaderMaterial = null
## Parent of every Glow sprite (world coordinates, as this node's).
var glow_root: Node2D = null


func _init() -> void:
	name = "LightLayer"
	glow_root = Node2D.new()
	glow_root.name = "LightGlows"


func _notification(what: int) -> void:
	# Not in _ready(): subclasses (the menu backdrop's MenuLights) override it.
	if what == NOTIFICATION_ENTER_TREE and glow_root.get_parent() == null:
		_attach_glows.call_deferred()
	if what == NOTIFICATION_PREDELETE and is_instance_valid(glow_root) and not glow_root.is_queued_for_deletion():
		if glow_root.get_parent() == null:
			glow_root.free()
		elif glow_root.get_parent() != self:
			glow_root.queue_free()


## Puts the glows into `parent` just before its child `before` (WorldView, its entities
## root): drawn over the ground and floors, under everything that stands.
func place_glows_under(parent: Node, before: Node) -> void:
	var old: Node = glow_root.get_parent()
	if old != null:
		old.remove_child(glow_root)
	parent.add_child(glow_root)
	parent.move_child(glow_root, before.get_index())


## Glows not placed by place_glows_under(): under the entities of a parent WorldView
## (the menu backdrop), else this node's child (over everything).
func _attach_glows() -> void:
	if glow_root.get_parent() != null or not is_inside_tree():
		return
	var view: WorldView = get_parent() as WorldView
	if view != null and view.entities_root != null:
		place_glows_under(view, view.entities_root)
	else:
		add_child(glow_root)


func _ready() -> void:
	var state: GameState = GameServer.state
	if state != null:
		build(state.world)
	GameServer.structure_placed.connect(_on_structure_changed)
	GameServer.structure_removed.connect(_on_structure_changed)
	GameServer.event.connect(_on_event)


func _exit_tree() -> void:
	if GameServer.structure_placed.is_connected(_on_structure_changed):
		GameServer.structure_placed.disconnect(_on_structure_changed)
		GameServer.structure_removed.disconnect(_on_structure_changed)
		GameServer.event.disconnect(_on_event)


func _process(delta: float) -> void:
	_time += delta
	var state: GameState = GameServer.state
	if state == null:
		return
	update_lights(darkness_at(float(state.clock.tick_in_day) + GameServer.tick_fraction()), _time)


## Replaces every light with those of `world`.
func build(world: WorldState) -> void:
	for tile: Vector2i in _entries.keys():
		_remove(tile)
	for source: Dictionary in world.light_sources():
		var tile: Vector2i = source["tile"]
		var radius: int = source["radius_tiles"]
		_add(tile, world.structure_id_at(tile), radius)
		_tint(world, tile)


## Makes the light on `tile` match `world` (added, removed or changed).
func refresh_tile(world: WorldState, tile: Vector2i) -> void:
	var def: StructureDef = world.structure_def_at(tile)
	_remove(tile)
	if def != null and def.light_radius_tiles > 0 and not Campfires.is_out(world, tile):
		_add(tile, def.id, def.light_radius_tiles)
		_tint(world, tile)
		_apply(_entries[tile], _darkness, _time)


## Sets energy, scale and visibility of every light for `darkness` (0..1) at `time` s.
func update_lights(darkness: float, time: float) -> void:
	_darkness = darkness
	for entry: Entry in _entries.values():
		_apply(entry, darkness, time)


func light_at(tile: Vector2i) -> PointLight2D:
	var entry: Entry = _entries.get(tile)
	return null if entry == null else entry.light


func light_count() -> int:
	return _entries.size()


func tiles() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(_entries.keys())
	out.sort()
	return out


## Darkness 0..1 of a NightTint colour: 0 for NightTint.DAY, 1 for NightTint.NIGHT,
## by luminance (the dusk orange and dawn pink sit in between).
static func darkness_of(tint: Color) -> float:
	var day: float = NightTint.DAY.get_luminance()
	var night: float = NightTint.NIGHT.get_luminance()
	return clampf((day - tint.get_luminance()) / (day - night), 0.0, 1.0)


## Darkness for a (fractional) ClockState.tick_in_day; as smooth as NightTint.color_at().
static func darkness_at(tick_in_day: float) -> float:
	return darkness_of(NightTint.color_at(tick_in_day))


## Flicker parameters for the light on `tile`, seeded from the tile (deterministic).
static func flicker_params(tile: Vector2i) -> PackedFloat32Array:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(tile.x * 73856093, tile.y * 19349663)) & 0x7fffffff
	return PackedFloat32Array([rng.randf_range(SLOW_FREQ.x, SLOW_FREQ.y), rng.randf_range(0.0, TAU),
			rng.randf_range(FAST_FREQ.x, FAST_FREQ.y), rng.randf_range(0.0, TAU)])


## Flicker factor at `time` s: 1 +- `amplitude` at most.
static func flicker(params: PackedFloat32Array, time: float, amplitude: float) -> float:
	var wave: float = 0.6 * sin(params[0] * time + params[1]) + 0.4 * sin(params[2] * time + params[3])
	return 1.0 + amplitude * wave


static func look_for(id: StringName) -> Dictionary:
	return LOOKS.get(id, DEFAULT_LOOK)


## Radial light texture for `radius_px`: 2 * radius_px square, LIGHT_BANDS stepped rings.
static func make_texture(radius_px: int) -> GradientTexture2D:
	var gradient: Gradient = Gradient.new()
	gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var offsets: PackedFloat32Array = PackedFloat32Array()
	var colors: PackedColorArray = PackedColorArray()
	for band: Array in LIGHT_BANDS:
		var v: float = band[1]
		offsets.append(band[0])
		colors.append(Color(v, v, v, 1.0))
	gradient.offsets = offsets
	gradient.colors = colors
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = radius_px * 2
	texture.height = radius_px * 2
	return texture


## Bayer threshold (0..1, exclusive) of pixel (x, y).
static func dither_at(x: int, y: int) -> float:
	return (float(BAYER[(y & 3) * 4 + (x & 3)]) + 0.5) / 16.0


## GLOW_BANDS index at `t` (distance from the centre / reach) at pixel (x, y). In the
## fade at a band's outer end the share of pixels that already take the next band rises
## from 0 to 1, picked by the Bayer matrix.
static func glow_band_at(t: float, x: int, y: int) -> int:
	var index: int = 0
	for i: int in GLOW_BANDS.size():
		var start: float = GLOW_BANDS[i][0]
		if t >= start:
			index = i
	if index == GLOW_BANDS.size() - 1:
		return index
	var edge: float = GLOW_BANDS[index + 1][0]
	var fade: float = GLOW_BANDS[index][3]
	return index + 1 if (t - (edge - fade)) / fade > dither_at(x, y) else index


## Growth (0..1) from which on the pixel (x, y) at `t` is lit; above 1 = never. The same
## fade as between the bands, RIM_FADE wide, ending at the grown reach.
static func glow_key_at(t: float, x: int, y: int) -> float:
	return t + RIM_FADE * (1.0 - dither_at(x, y))


## Glow data for GLOW_SHADER at `radius_px`: 2 * radius_px square; per pixel red =
## glow_key_at(), green and alpha = the band's green factor and strength, blue 1;
## transparent where never lit.
static func make_glow_image(radius_px: int) -> Image:
	var radius: int = maxi(radius_px, 1)
	var size: int = radius * 2
	var image: Image = Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	for y: int in size:
		for x: int in size:
			var t: float = Vector2(float(x - radius) + 0.5, float(y - radius) + 0.5).length() / float(radius)
			var key: float = glow_key_at(t, x, y)
			if key <= 1.0:
				var band: Array = GLOW_BANDS[glow_band_at(t, x, y)]
				var alpha: float = band[1]
				var green: float = band[2]
				image.set_pixel(x, y, Color(key, green, 1.0, alpha))
	return image


## Glow radius in px of `look` (whole pixels).
static func glow_radius_px(look: Dictionary) -> int:
	return roundi(float(look["glow_tiles"]) * float(TILE))


func _glow_texture(radius_px: int) -> Texture2D:
	if not _glow_textures.has(radius_px):
		_glow_textures[radius_px] = ImageTexture.create_from_image(make_glow_image(radius_px))
	return _glow_textures[radius_px]


func _texture(radius_px: int) -> Texture2D:
	if not _textures.has(radius_px):
		_textures[radius_px] = make_texture(radius_px)
	return _textures[radius_px]


func _add(tile: Vector2i, id: StringName, radius_tiles: int) -> void:
	var look: Dictionary = look_for(id)
	var light: PointLight2D = PointLight2D.new()
	light.name = "Light_%d_%d" % [tile.x, tile.y]
	light.texture = _texture(radius_tiles * TILE)
	light.color = look["color"]
	light.blend_mode = Light2D.BLEND_MODE_ADD
	var offset: Vector2 = look["offset"]
	light.position = Vector2(tile * TILE) + offset
	light.visible = false
	var glow: Sprite2D = Sprite2D.new()
	glow.name = "Glow"
	glow.texture = _glow_texture(glow_radius_px(look))
	glow.material = _glow_material()
	glow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	glow.position = light.position
	glow.visible = false
	glow_root.add_child(glow)
	add_child(light)
	var entry: Entry = Entry.new()
	entry.light = light
	entry.glow = glow
	entry.glow_color = look["glow"]
	entry.glow_alpha = look["glow_alpha"]
	entry.energy = look["energy"]
	entry.flicker = look["flicker"]
	entry.params = flicker_params(tile)
	_entries[tile] = entry


## A teleporter glows in the colour of its pad.
func _tint(world: WorldState, tile: Vector2i) -> void:
	if world.structure_id_at(tile) != &"teleporter":
		return
	var color: Color = StructureFrames.link_color(world, tile)
	_entries[tile].light.color = color
	_entries[tile].glow_color = color


func _remove(tile: Vector2i) -> void:
	var entry: Entry = _entries.get(tile)
	if entry == null:
		return
	_entries.erase(tile)
	remove_child(entry.light)
	entry.light.free()
	glow_root.remove_child(entry.glow)
	entry.glow.free()


func _glow_material() -> ShaderMaterial:
	if _glow_mat == null:
		_glow_mat = ShaderMaterial.new()
		_glow_mat.shader = GLOW_SHADER
	return _glow_mat


static func _apply(entry: Entry, darkness: float, time: float) -> void:
	var light: PointLight2D = entry.light
	light.visible = darkness > 0.0
	var strength: float = darkness
	var scale_factor: float = 1.0
	if entry.flicker:
		strength *= flicker(entry.params, time, ENERGY_FLICKER)
		scale_factor = flicker(entry.params, time * 0.7 + 1.3, SCALE_FLICKER)
	light.energy = entry.energy * strength
	light.texture_scale = scale_factor
	entry.glow.visible = light.visible
	entry.glow.set_instance_shader_parameter(GROWTH, darkness)
	var alpha: float = entry.glow_alpha
	if entry.flicker:
		alpha *= flicker(entry.params, time, ENERGY_FLICKER)
	entry.glow.modulate = Color(entry.glow_color, alpha)


func _on_structure_changed(_player_id: int, tile: Vector2i, _id: StringName) -> void:
	var state: GameState = GameServer.state
	if state != null:
		refresh_tile(state.world, tile)


func _on_event(e: GameEvent) -> void:
	var tile: Variant = e.data.get("tile")
	var is_changed: bool = e.type == &"teleporter_linked" or e.type == &"campfire_out" or e.type == &"campfire_lit"
	if is_changed and tile is Vector2i and GameServer.state != null:
		refresh_tile(GameServer.state.world, tile)

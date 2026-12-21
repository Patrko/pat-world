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
##   interpolation), each about half the one inside and dark from 0.65 of the radius on,
##   so it lifts the art near the flame and ends inside the glow (campfire: 3.25 tiles).
## - Colour (task 23c): a 2D light multiplies its colour by the art's own colour, so an
##   amber light on green grass under the blue night tint read green. So the
##   PointLight2D is a modest warm light that brings back the art's colours and
##   contrast, and the Glow paints the orange: blend Mix (normal alpha), unshaded
##   (neither the tint nor the lights touch it), its texture white with alpha in
##   GLOW_BANDS (small strong core, then each band half the previous) with a 1 px
##   checker dither on every band edge (make_glow_image(), whole pixels, no blur), its
##   modulate the look's "glow" orange at "glow_alpha". Mixing toward one fixed orange
##   caps overlapping pools: two pools give 1 - (1 - a)(1 - b) of the same orange, so
##   they read as one brighter pool and can never pass that orange into red (additive
##   glows stacked into saturated red). Glow reach per look ("glow_tiles"): campfire 3.25
##   tiles, torch 2.5, furnace 2.
## - Energy follows darkness_at(): 0 in full daylight (lights hidden), full at night,
##   smooth through dusk and dawn, so lights never wash out the day; the glow's strength
##   (its modulate alpha) is glow_strength() of it.
## - Flicker: campfire and torch light energy and scale, and glow alpha, wobble by a few
##   per cent (two sines with frequencies and phases seeded from the tile: deterministic
##   per light, view only); the furnace glows steadily. The glow is never scaled (its
##   dither stays on whole pixels).

const TILE: int = 16
## Light falloff: [offset (0 = centre, 1 = rim), brightness], constant interpolation.
const LIGHT_BANDS: Array[Array] = [[0.0, 1.0], [0.3, 0.5], [0.48, 0.25], [0.65, 0.0]]
## Glow falloff: [start offset (0 = centre, 1 = glow_tiles), alpha]; 0 from 1 on.
const GLOW_BANDS: Array[Array] = [[0.0, 1.0], [0.55, 0.5], [0.78, 0.25]]
## Look per structure id: light colour, peak light energy at full darkness, glow orange,
## its peak alpha at the centre at full darkness, glow reach in tiles, flicker on/off,
## light centre offset from the tile's top-left (the flame of the sprite).
const LOOKS: Dictionary = {
	&"campfire": {"color": Color(1.0, 0.4, 0.2), "energy": 0.5, "glow": Color(1.0, 0.5, 0.14),
		"glow_alpha": 0.6, "glow_tiles": 3.25, "flicker": true, "offset": Vector2(8, 10)},
	&"torch": {"color": Color(1.0, 0.42, 0.22), "energy": 0.45, "glow": Color(1.0, 0.52, 0.16),
		"glow_alpha": 0.6, "glow_tiles": 2.5, "flicker": true, "offset": Vector2(8, 6)},
	&"furnace": {"color": Color(1.0, 0.34, 0.16), "energy": 0.45, "glow": Color(1.0, 0.4, 0.1),
		"glow_alpha": 0.55, "glow_tiles": 2.0, "flicker": false, "offset": Vector2(8, 10)},
}
## For a light source id missing from LOOKS.
const DEFAULT_LOOK: Dictionary = {"color": Color(1.0, 0.42, 0.22), "energy": 0.45, "glow": Color(1.0, 0.52, 0.16),
		"glow_alpha": 0.6, "glow_tiles": 2.5, "flicker": true, "offset": Vector2(8, 8)}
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
## Shared by every glow (mix, unshaded).
var _glow_mat: CanvasItemMaterial = null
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


func _exit_tree() -> void:
	if GameServer.structure_placed.is_connected(_on_structure_changed):
		GameServer.structure_placed.disconnect(_on_structure_changed)
		GameServer.structure_removed.disconnect(_on_structure_changed)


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


## Makes the light on `tile` match `world` (added, removed or changed).
func refresh_tile(world: WorldState, tile: Vector2i) -> void:
	var def: StructureDef = world.structure_def_at(tile)
	_remove(tile)
	if def != null and def.light_radius_tiles > 0:
		_add(tile, def.id, def.light_radius_tiles)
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


## Strength 0..1 of the orange glow at `darkness`: darkness squared (faint at dusk and
## dawn, full at night).
static func glow_strength(darkness: float) -> float:
	var d: float = clampf(darkness, 0.0, 1.0)
	return d * d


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


## Glow alpha at a pixel centre `dist` px from the centre of a `radius_px` glow, at
## pixel (x, y): the GLOW_BANDS value, except on the 1 px ring just inside each band
## edge, where odd checker pixels ((x + y) odd) take the next band's value.
static func glow_alpha_at(dist: float, radius_px: int, x: int, y: int) -> float:
	var r: float = float(radius_px)
	if dist >= r:
		return 0.0
	var index: int = 0
	for i: int in GLOW_BANDS.size():
		var start: float = GLOW_BANDS[i][0]
		if dist >= start * r:
			index = i
	var last: bool = index == GLOW_BANDS.size() - 1
	var edge: float = r if last else float(GLOW_BANDS[index + 1][0]) * r
	if dist >= edge - 1.0 and (x + y) % 2 == 1:
		return 0.0 if last else float(GLOW_BANDS[index + 1][1])
	return float(GLOW_BANDS[index][1])


## Glow image for `radius_px`: 2 * radius_px square, white, alpha glow_alpha_at() of each
## pixel centre's distance from the centre.
static func make_glow_image(radius_px: int) -> Image:
	var size: int = maxi(radius_px, 1) * 2
	var image: Image = Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var c: float = float(size) * 0.5
	for y: int in size:
		for x: int in size:
			var dist: float = Vector2(float(x) + 0.5 - c, float(y) + 0.5 - c).length()
			var a: float = glow_alpha_at(dist, radius_px, x, y)
			if a > 0.0:
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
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


func _remove(tile: Vector2i) -> void:
	var entry: Entry = _entries.get(tile)
	if entry == null:
		return
	_entries.erase(tile)
	remove_child(entry.light)
	entry.light.free()
	glow_root.remove_child(entry.glow)
	entry.glow.free()


## Material of the glows: normal (mix) blending toward their orange, unshaded.
static func make_glow_material() -> CanvasItemMaterial:
	var mat: CanvasItemMaterial = CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_MIX
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return mat


func _glow_material() -> CanvasItemMaterial:
	if _glow_mat == null:
		_glow_mat = make_glow_material()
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
	# Mix toward the glow orange at glow_alpha x glow_strength() (it comes in later than
	# the light, so dusk pools stay faint over the bright rose ground).
	entry.glow.visible = light.visible
	var glow: float = entry.glow_alpha * glow_strength(darkness)
	if entry.flicker:
		glow *= flicker(entry.params, time, ENERGY_FLICKER)
	entry.glow.modulate = Color(entry.glow_color, clampf(glow, 0.0, 1.0))


func _on_structure_changed(_player_id: int, tile: Vector2i, _id: StringName) -> void:
	var state: GameState = GameServer.state
	if state != null:
		refresh_tile(state.world, tile)

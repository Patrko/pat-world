class_name LightLayer
extends Node2D
## Glow of the light sources (task 7b): one PointLight2D (blend mode Mix) per entry of
## WorldState.light_sources(), on the world canvas, so it brightens the world through
## the NightTint CanvasModulate while the HUD (own CanvasLayer) and unshaded items stay
## untouched, plus per light a `Glow` sprite: the bloom on the ground around the flame. The glows live in `glow_root`: main.gd puts it in the
## WorldView just under the y-sorted entities (place_glows_under()), so the pool colours
## the ground and floors while characters, trees and structures are lit by the light
## alone; left unplaced, it goes under the entities of a parent WorldView (the menu
## backdrop) or becomes this node's child (over everything) on entering the tree.
## Add it to the game scene next to NightTint; it builds itself from
## GameServer.state.world in _ready() and then redraws only the tile of each
## structure_placed / structure_removed (refresh_tile()). View only: reads state.
##
## Look (SPEC 9.2): soft light, no rings and no dots.
## - The PointLight2D does the work: it takes the art from the blue of the night towards a
##   warm daylight, so the ground near a fire gets its colours and details back with a golden
##   tone. Its texture falls off in one smooth curve (falloff()) from the flame to exactly
##   nothing at the radius of the structure (radius_tiles), so no edge shows, on snow neither.
## - It blends (BLEND_MODE_MIX) and does not add: where lights overlap the art gets closer to
##   that warm daylight and never past it, so many torches side by side do not burn out.
## - The Glow is the heart of it: a small soft orange bloom around the flame, neither tinted
##   nor lit (GLOW_FALLOFF: steeper than the light).
## - Both follow darkness_at(): 0 in full daylight (hidden), full at night, smooth through
##   dusk and dawn. In between, the light aims between the tint of that moment and its own
##   colour, so it never darkens or washes out the day.
## - Flicker: fires breathe slowly, by a few per cent in strength and reach (two sines with
##   frequencies and phases seeded from the tile: deterministic per light, view only);
##   furnace, lamps and lantern are steady, and so is everything with "less flashing".

const TILE: int = 16
## How steep the light and the bloom fall off: exponents of falloff().
const LIGHT_FALLOFF: float = 1.6
const GLOW_FALLOFF: float = 2.6
## Points of the light's gradient, straight between them.
const LIGHT_STEPS: int = 24
## Look per structure id: the light that the art is seen in at
## the flame (colour x energy), colour of the bloom, its peak strength at the centre at full darkness, its reach in tiles, flicker
## on/off, light centre offset from the tile's top-left (the flame of the sprite). The lantern
## (SPEC 10.2) is paler than fire, burns steadily and reaches farther than the torch.
const LOOKS: Dictionary = {
	&"campfire": {"color": Color(1.0, 0.76, 0.46), "energy": 1.32, "glow": Color(1.0, 0.62, 0.14),
		"glow_alpha": 0.42, "glow_tiles": 3.25, "flicker": true, "offset": Vector2(8, 10)},
	&"torch": {"color": Color(1.0, 0.77, 0.48), "energy": 1.24, "glow": Color(1.0, 0.64, 0.18),
		"glow_alpha": 0.36, "glow_tiles": 2.5, "flicker": true, "offset": Vector2(8, 6)},
	&"furnace": {"color": Color(1.0, 0.68, 0.4), "energy": 1.26, "glow": Color(1.0, 0.5, 0.1),
		"glow_alpha": 0.42, "glow_tiles": 2.0, "flicker": false, "offset": Vector2(8, 10)},
	&"lantern": {"color": Color(1.0, 0.82, 0.55), "energy": 1.22, "glow": Color(1.0, 0.74, 0.32),
		"glow_alpha": 0.32, "glow_tiles": 3.0, "flicker": false, "offset": Vector2(8, 9)},
	&"wall_torch": {"color": Color(1.0, 0.77, 0.48), "energy": 1.24, "glow": Color(1.0, 0.64, 0.18),
		"glow_alpha": 0.36, "glow_tiles": 2.5, "flicker": true, "offset": Vector2(8, 4)},
	&"brazier": {"color": Color(1.0, 0.76, 0.46), "energy": 1.32, "glow": Color(1.0, 0.62, 0.14),
		"glow_alpha": 0.42, "glow_tiles": 3.25, "flicker": true, "offset": Vector2(8, 8)},
	&"street_lamp": {"color": Color(1.0, 0.86, 0.62), "energy": 1.2, "glow": Color(1.0, 0.78, 0.42),
		"glow_alpha": 0.3, "glow_tiles": 3.0, "flicker": false, "offset": Vector2(8, 9)},
	&"star_lamp": {"color": Color(0.8, 0.66, 1.0), "energy": 1.15, "glow": Color(0.56, 0.4, 1.0),
		"glow_alpha": 0.34, "glow_tiles": 3.5, "flicker": false, "offset": Vector2(8, 9)},
	&"cauldron": {"color": Color(1.0, 0.74, 0.45), "energy": 1.15, "glow": Color(1.0, 0.6, 0.14),
		"glow_alpha": 0.34, "glow_tiles": 1.5, "flicker": true, "offset": Vector2(8, 13)},
	&"teleporter": {"color": Color(0.44, 0.82, 1.0), "energy": 1.1, "glow": Color(0.44, 0.82, 1.0),
		"glow_alpha": 0.32, "glow_tiles": 1.75, "flicker": false, "offset": Vector2(8, 9)},
}
## For a light source id missing from LOOKS.
const DEFAULT_LOOK: Dictionary = {"color": Color(1.0, 0.77, 0.48), "energy": 1.24, "glow": Color(1.0, 0.64, 0.18),
		"glow_alpha": 0.36, "glow_tiles": 2.5, "flicker": true, "offset": Vector2(8, 8)}
## Flicker amplitude (fraction, +-) of energy and of texture scale.
const ENERGY_FLICKER: float = 0.06
const SCALE_FLICKER: float = 0.03
## Flicker frequency ranges, rad/s, of the slow and the fast sine.
const SLOW_FREQ: Vector2 = Vector2(1.8, 3.0)
const FAST_FREQ: Vector2 = Vector2(5.0, 8.0)

## One light on the map.
class Entry:
	var light: PointLight2D
	## Orange pool on the ground, in glow_root (shown with the light).
	var glow: Sprite2D
	var glow_color: Color
	var glow_alpha: float
	var color: Color
	var energy: float
	var flicker: bool
	## [slow freq, slow phase, fast freq, fast phase].
	var params: PackedFloat32Array

var _entries: Dictionary[Vector2i, Entry] = {}
## Radius in px -> texture, shared by every light (glow) of that radius.
var _textures: Dictionary[int, Texture2D] = {}
var _glow_textures: Dictionary[int, Texture2D] = {}
static var _glow_mat: CanvasItemMaterial = null
var _time: float = 0.0
var _darkness: float = 0.0
var _ambient: Color = NightTint.NIGHT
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
	var ambient: Color = NightTint.color_at(float(state.clock.tick_in_day) + GameServer.tick_fraction())
	update_lights(darkness_of(ambient), _time, ambient)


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
		_apply(_entries[tile], _darkness, _time, _ambient)


## Sets strength, scale and visibility of every light for `darkness` (0..1) at `time` s, in a
## world tinted with `ambient`.
func update_lights(darkness: float, time: float, ambient: Color = NightTint.NIGHT) -> void:
	_darkness = darkness
	_ambient = ambient
	for entry: Entry in _entries.values():
		_apply(entry, darkness, time, ambient)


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


## Strength 0..1 of a light at `t` (0 = its centre, 1 = its rim): flat at the centre, no
## strength and no slope left at the rim.
static func falloff(t: float, steepness: float) -> float:
	return pow(maxf(1.0 - t * t, 0.0), steepness)


## Round light texture, 2 * radius_px square: white, falloff() with LIGHT_FALLOFF in alpha.
static func make_texture(radius_px: int) -> GradientTexture2D:
	return _round_texture(radius_px, LIGHT_FALLOFF)


## The same for the bloom, with GLOW_FALLOFF.
static func make_glow_texture(radius_px: int) -> GradientTexture2D:
	return _round_texture(radius_px, GLOW_FALLOFF)


static func _round_texture(radius_px: int, steepness: float) -> GradientTexture2D:
	var offsets: PackedFloat32Array = PackedFloat32Array()
	var colors: PackedColorArray = PackedColorArray()
	for i: int in LIGHT_STEPS + 1:
		var t: float = float(i) / float(LIGHT_STEPS)
		offsets.append(t)
		colors.append(Color(1.0, 1.0, 1.0, falloff(t, steepness)))
	var gradient: Gradient = Gradient.new()
	gradient.offsets = offsets
	gradient.colors = colors
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = maxi(radius_px, 1) * 2
	texture.height = maxi(radius_px, 1) * 2
	return texture


## What every bloom is drawn with: neither tinted nor lit.
static func glow_material() -> CanvasItemMaterial:
	if _glow_mat == null:
		_glow_mat = CanvasItemMaterial.new()
		_glow_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _glow_mat


## Glow radius in px of `look` (whole pixels).
static func glow_radius_px(look: Dictionary) -> int:
	return roundi(float(look["glow_tiles"]) * float(TILE))


func _glow_texture(radius_px: int) -> Texture2D:
	if not _glow_textures.has(radius_px):
		_glow_textures[radius_px] = make_glow_texture(radius_px)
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
	light.blend_mode = Light2D.BLEND_MODE_MIX
	var offset: Vector2 = look["offset"]
	light.position = Vector2(tile * TILE) + offset
	light.visible = false
	var glow: Sprite2D = Sprite2D.new()
	glow.name = "Glow"
	glow.texture = _glow_texture(glow_radius_px(look))
	glow.material = glow_material()
	glow.position = light.position
	glow.visible = false
	glow_root.add_child(glow)
	add_child(light)
	var entry: Entry = Entry.new()
	entry.light = light
	entry.glow = glow
	entry.glow_color = look["glow"]
	entry.glow_alpha = look["glow_alpha"]
	entry.color = look["color"]
	entry.energy = look["energy"]
	entry.flicker = look["flicker"]
	entry.params = flicker_params(tile)
	_entries[tile] = entry


## A teleporter glows in the colour of its pad.
func _tint(world: WorldState, tile: Vector2i) -> void:
	if world.structure_id_at(tile) != &"teleporter":
		return
	var color: Color = StructureFrames.link_color(world, tile)
	_entries[tile].color = color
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


static func _apply(entry: Entry, darkness: float, time: float, ambient: Color) -> void:
	var light: PointLight2D = entry.light
	light.visible = darkness > 0.0
	var strength: float = darkness
	var scale_factor: float = 1.0
	if entry.flicker and AccessOptions.allows_flashing():
		strength *= flicker(entry.params, time, ENERGY_FLICKER)
		scale_factor = flicker(entry.params, time * 0.7 + 1.3, SCALE_FLICKER)
	light.energy = lerpf(1.0, entry.energy, strength)
	light.color = Color(ambient.lerp(entry.color * entry.energy, strength) / light.energy, 1.0)
	light.texture_scale = scale_factor
	entry.glow.visible = light.visible
	entry.glow.modulate = Color(entry.glow_color, entry.glow_alpha * strength)


func _on_structure_changed(_player_id: int, tile: Vector2i, _id: StringName) -> void:
	var state: GameState = GameServer.state
	if state != null:
		refresh_tile(state.world, tile)


func _on_event(e: GameEvent) -> void:
	var tile: Variant = e.data.get("tile")
	var is_changed: bool = e.type == &"teleporter_linked" or e.type == &"campfire_out" or e.type == &"campfire_lit"
	if is_changed and tile is Vector2i and GameServer.state != null:
		refresh_tile(GameServer.state.world, tile)

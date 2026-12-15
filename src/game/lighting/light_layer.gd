class_name LightLayer
extends Node2D
## Glow of the light sources (task 7b): one PointLight2D (blend mode Add) per entry of
## WorldState.light_sources(), on the world canvas, so it brightens the world through
## the NightTint CanvasModulate while the HUD (own CanvasLayer) and unshaded items stay
## untouched. Add it to the game scene next to NightTint; it builds itself from
## GameServer.state.world in _ready() and then redraws only the tile of each
## structure_placed / structure_removed (refresh_tile()). View only: reads state.
##
## Look:
## - Texture: a radial GradientTexture2D generated once per radius (radius_tiles x 16 px,
##   1 texel = 1 world pixel), in BANDS stepped rings with constant interpolation: at
##   480x270 a smooth gradient shows as an even blur with no pixel structure, the stepped
##   rings read as pixel-art light pools and still fade out without a hard rim (the last
##   band is faint).
## - Colour: campfire and torch warm amber, furnace orange-red (LOOKS).
## - Energy follows darkness_at(): 0 in full daylight (lights hidden), full at night,
##   smooth through dusk and dawn, so lights never wash out the day.
## - Flicker: campfire and torch energy and scale wobble by a few per cent (two sines
##   with frequencies and phases seeded from the tile: deterministic per light, view
##   only); the furnace glows steadily.

const TILE: int = 16
## Stepped falloff: [offset (0 = centre, 1 = rim), brightness], constant interpolation.
const BANDS: Array[Array] = [[0.0, 1.0], [0.32, 0.6], [0.6, 0.32], [0.84, 0.12], [1.0, 0.0]]
## Look per structure id: colour, peak energy at full darkness, flicker on/off, light
## centre offset from the tile's top-left (the flame of the sprite).
const LOOKS: Dictionary = {
	&"campfire": {"color": Color(1.0, 0.64, 0.32), "energy": 0.75, "flicker": true, "offset": Vector2(8, 10)},
	&"torch": {"color": Color(1.0, 0.68, 0.36), "energy": 0.65, "flicker": true, "offset": Vector2(8, 6)},
	&"furnace": {"color": Color(1.0, 0.42, 0.2), "energy": 0.75, "flicker": false, "offset": Vector2(8, 10)},
}
## For a light source id missing from LOOKS.
const DEFAULT_LOOK: Dictionary = {"color": Color(1.0, 0.74, 0.42), "energy": 0.8, "flicker": true,
		"offset": Vector2(8, 8)}
## Flicker amplitude (fraction, +-) of energy and of texture scale.
const ENERGY_FLICKER: float = 0.06
const SCALE_FLICKER: float = 0.03
## Flicker frequency ranges, rad/s, of the slow and the fast sine.
const SLOW_FREQ: Vector2 = Vector2(4.0, 7.0)
const FAST_FREQ: Vector2 = Vector2(11.0, 17.0)

## One light on the map.
class Entry:
	var light: PointLight2D
	var energy: float
	var flicker: bool
	## [slow freq, slow phase, fast freq, fast phase].
	var params: PackedFloat32Array

var _entries: Dictionary[Vector2i, Entry] = {}
## Radius in px -> texture, shared by every light of that radius.
var _textures: Dictionary[int, Texture2D] = {}
var _time: float = 0.0
var _darkness: float = 0.0


func _init() -> void:
	name = "LightLayer"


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


## Radial light texture for `radius_px`: 2 * radius_px square, BANDS stepped rings.
static func make_texture(radius_px: int) -> GradientTexture2D:
	var gradient: Gradient = Gradient.new()
	gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var offsets: PackedFloat32Array = PackedFloat32Array()
	var colors: PackedColorArray = PackedColorArray()
	for band: Array in BANDS:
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
	add_child(light)
	var entry: Entry = Entry.new()
	entry.light = light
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


static func _apply(entry: Entry, darkness: float, time: float) -> void:
	var light: PointLight2D = entry.light
	light.visible = darkness > 0.0
	var energy: float = entry.energy * darkness
	var scale_factor: float = 1.0
	if entry.flicker:
		energy *= flicker(entry.params, time, ENERGY_FLICKER)
		scale_factor = flicker(entry.params, time * 0.7 + 1.3, SCALE_FLICKER)
	light.energy = energy
	light.texture_scale = scale_factor


func _on_structure_changed(_player_id: int, tile: Vector2i, _id: StringName) -> void:
	var state: GameState = GameServer.state
	if state != null:
		refresh_tile(state.world, tile)

class_name MenuBackdrop
extends Node2D
## Main menu backdrop (task 21): a still night scene by a campfire, drawn with the game's
## own views so it looks like the game: a small hand-built WorldState (MAP_ROWS terrain,
## NODE_ROWS resource nodes and structures; no worldgen, no simulation, built in a few
## ms) in a WorldView, the player and the wandering trader idling by the fire
## (AnimatedCharacter), a fixed night tint (NightTint.color_at(TINT_TICK)), the
## campfire and torch light pools (LightLayer, flickering) and rising embers. The water,
## flames, breathing and flicker animate; nothing moves the view.
##
## The map is MAP_SIZE tiles drawn from ORIGIN, one tile beyond the 480x270 screen on
## every side, so the ocean the dual grid assumes outside a map never shows. The title
## and the menu panel cover the middle; the pond sits lower left, the camp lower right.
## View only: never reads or changes GameServer state.

const WORLD_VIEW_SCENE: PackedScene = preload("res://src/game/world/world_view.tscn")
const CHARACTER_SCENE: PackedScene = preload("res://src/game/anim/animated_character.tscn")
const TILE: int = WorldMap.TILE_SIZE
## Screen position of tile (0, 0): the outer ring of tiles is off screen.
const ORIGIN: Vector2 = Vector2(-16, -16)
const MAP_SIZE: Vector2i = Vector2i(32, 19)
## Terrain per tile: f forest, g grass, d dirt, s sand, w shallow water, W deep water,
## r rocky.
const MAP_ROWS: PackedStringArray = [
	"ffffffffffffggggggggggffffffffff",
	"fffffffffgggggggggggggggggffffff",
	"ffffffgggggggggggggggggggggggfff",
	"fffffgggggggggggggggggggggggggff",
	"ffffggggggggggggggggggggggggggff",
	"fffgggggggggggggggggggggggggggff",
	"ffgggggggggggggggggggggggggggggf",
	"ffgggggggggggggggggggggggggggggf",
	"fgggggggggggggggggggggggggggggrf",
	"fggggggggggggggggggggddddgggggrr",
	"fgggggssssgggggggggddddddddggggr",
	"fggggsswwssgggggggdddddddddggggf",
	"fgggsswwwwsgggggggdddddddddgggff",
	"fgggswwWWwwsgggggggddddddddgggff",
	"fgggswwWWwwsggggggggdddddggggfff",
	"fggggswwwwssggggggggggggggggffff",
	"ffgggsssssggggggggggggggggggffff",
	"fffggggggggggggggggggggggggfffff",
	"ffffggggggggggggggggggggggffffff",
]
## Resource nodes and structures per tile: P pine, O oak, b berry bush, v fiber grass,
## c clay, k rock; C campfire, T torch, H chest, B bed. "." = nothing.
const NODE_ROWS: PackedStringArray = [
	"P.P.P.P.P...........P.P.P.P.P.P.",
	".P.P.P.................P...P.P..",
	"P.P.O......................O.P.P",
	".P............................P.",
	"P.O..........................O..",
	".P..v.........................P.",
	"P.............................P.",
	"..O...b......................O..",
	"P.............................kP",
	".......................H.......k",
	"P.v..........................v..",
	"........................C.....P.",
	"P..............v...........B....",
	"..O.........................O...",
	"P...........b.......T........P..",
	"..............................P.",
	"P.P...........c...............P.",
	".P.P.O......................P.P.",
	"P.P.P.P.P.P...........P.P.P.P.P.",
]
const TERRAIN_KEYS: Dictionary[String, int] = {
	"f": Terrain.FOREST, "g": Terrain.GRASS, "d": Terrain.DIRT, "s": Terrain.SAND,
	"w": Terrain.WATER_SHALLOW, "W": Terrain.WATER_DEEP, "r": Terrain.ROCKY,
}
const NODE_KEYS: Dictionary[String, StringName] = {
	"P": &"pine_tree", "O": &"oak_tree", "b": &"berry_bush", "v": &"fiber_grass", "c": &"clay", "k": &"rock",
}
const STRUCTURE_KEYS: Dictionary[String, StringName] = {
	"C": &"campfire", "T": &"torch", "H": &"chest", "B": &"bed",
}
## Characters by the fire: [sheet id, feet tile, facing]; feet at the tile's lower part.
const CHARACTERS: Array[Array] = [
	[&"player", Vector2i(22, 11), Vector2i.RIGHT],
	[&"trader", Vector2i(26, 11), Vector2i.LEFT],
]
## Feet point inside a character's tile (px from its top-left).
const FEET_IN_TILE: Vector2 = Vector2(8, 13)
## Tint and light strength of the scene: 21:30.
const TINT_TICK: float = (21 - ClockState.DAWN_HOUR) * ClockState.TICKS_PER_HOUR + 300
const EMBER_CAP: int = 24
const EMBER_INTERVAL: Vector2 = Vector2(0.22, 0.5)

var world: WorldState = null
var world_view: WorldView = null
var lights: MenuLights = null
var tint: CanvasModulate = null
var embers: ChipParticles = null
var characters: Array[AnimatedCharacter] = []

var _campfires: Array[Vector2i] = []
var _ember_left: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## LightLayer without the game: built from the backdrop's world, lit at a fixed
## darkness, flickering with its own clock (no GameServer).
class MenuLights:
	extends LightLayer

	var darkness: float = 1.0
	var clock: float = 0.0

	func _ready() -> void:
		pass

	func _process(delta: float) -> void:
		clock += delta
		update_lights(darkness, clock)


func _init() -> void:
	name = "Backdrop"
	_rng.seed = 21


func _ready() -> void:
	world = build_world()
	world_view = WORLD_VIEW_SCENE.instantiate() as WorldView
	world_view.position = ORIGIN
	add_child(world_view)
	world_view.build_world(world)
	for entry: Array in CHARACTERS:
		var character: AnimatedCharacter = CHARACTER_SCENE.instantiate() as AnimatedCharacter
		if not character.setup(entry[0]):
			character.free()
			continue
		var tile: Vector2i = entry[1]
		character.position = Vector2(tile * TILE) + FEET_IN_TILE
		character.set_facing(entry[2])
		character.set_loop_phase(0.9 * float(characters.size()))
		world_view.entities_root.add_child(character)
		characters.append(character)
	tint = CanvasModulate.new()
	tint.name = "Tint"
	tint.color = NightTint.color_at(TINT_TICK)
	add_child(tint)
	lights = MenuLights.new()
	lights.darkness = LightLayer.darkness_at(TINT_TICK)
	world_view.add_child(lights)
	lights.build(world)
	lights.update_lights(lights.darkness, 0.0)
	embers = ChipParticles.new(EMBER_CAP, true)
	embers.name = "Embers"
	embers.set_process(false)
	world_view.add_child(embers)
	for tile: Vector2i in world.structures:
		if world.structure_id_at(tile) == &"campfire":
			_campfires.append(tile)


func _process(delta: float) -> void:
	embers.advance(delta)
	_ember_left -= delta
	if _ember_left > 0.0 or _campfires.is_empty():
		return
	_ember_left = _rng.randf_range(EMBER_INTERVAL.x, EMBER_INTERVAL.y)
	var colors: Array = WorldFeedback.CHIP_COLORS[FeedbackRules.CHIP_EMBER]
	for tile: Vector2i in _campfires:
		if embers.alive >= EMBER_CAP:
			return
		var at: Vector2 = Vector2(tile.x * TILE + 8 + _rng.randi_range(-3, 3), (tile.y + 1) * TILE - 8)
		var vel: Vector2 = Vector2(_rng.randf_range(-5.0, 5.0), -_rng.randf_range(12.0, 22.0))
		embers.spawn(at, vel, _rng.randf_range(0.6, 1.0), -6.0, ChipParticles.NO_FLOOR,
				colors[_rng.randi_range(0, colors.size() - 1)], Vector2.ONE)


## The backdrop's world: MAP_ROWS terrain, NODE_ROWS nodes and structures.
static func build_world() -> WorldState:
	var state: WorldState = WorldState.new(0)
	state.enemy_spawning = false
	state.width = MAP_SIZE.x
	state.height = MAP_SIZE.y
	var map: WorldMap = WorldMap.new(MAP_SIZE.x, MAP_SIZE.y)
	map.terrain.fill(Terrain.GRASS)
	for y: int in mini(MAP_ROWS.size(), MAP_SIZE.y):
		var row: String = MAP_ROWS[y]
		for x: int in mini(row.length(), MAP_SIZE.x):
			var terrain_id: int = TERRAIN_KEYS.get(row[x], Terrain.GRASS)
			map.terrain[map.index_of(Vector2i(x, y))] = terrain_id
	for y: int in mini(NODE_ROWS.size(), MAP_SIZE.y):
		var row: String = NODE_ROWS[y]
		for x: int in mini(row.length(), MAP_SIZE.x):
			var key: String = row[x]
			var tile: Vector2i = Vector2i(x, y)
			if NODE_KEYS.has(key):
				map.nodes[tile] = NODE_KEYS[key]
			elif STRUCTURE_KEYS.has(key):
				state.structures[tile] = WorldState.make_structure_entry(STRUCTURE_KEYS[key])
	state.map = map
	return state

extends Node
## Dev scene for the building pictures (docs/screenshots/build_*.png): a homestead, or a base
## under attack at night, written straight into a fresh GameState, then main.tscn on top. One
## SHOT per scene file (build_*.tscn). Run windowed with the capture tool, e.g.
##   tools/godot.sh --path . -s tools/capture_scene.gd -- --scene=res://src/game/dev/build_house_outside.tscn --out=docs/screenshots/build_house_outside.png --delay=0.8
## Run normally it is a playable test bed: B opens the menu, the materials are in the bag.
## Dev only: views never write state like this.

const MAIN_SCENE: String = "res://main.tscn"
## Letters of the plans -> structure id.
const KEYS: Dictionary[String, StringName] = {
	"a": &"stone_wall", "b": &"brick_wall", "B": &"brick_window", "c": &"wall", "w": &"window_wall", "I": &"iron_wall",
	"h": &"hedge", "f": &"fence", "g": &"fence_gate", "D": &"stone_door", "d": &"door", "E": &"iron_door",
	"T": &"table", "C": &"chair", "K": &"bookshelf", "F": &"flower_pot", "P": &"painting", "R": &"banner_red",
	"U": &"banner_blue", "G": &"big_chest", "L": &"barrel", "S": &"armor_stand", "X": &"trophy_troll", "s": &"scarecrow",
	"k": &"sprinkler", "H": &"beehive", "W": &"well", "v": &"feeding_trough", "^": &"spike_trap", "q": &"ballista",
	"n": &"cannon", "l": &"alarm_bell", "i": &"wall_torch", "o": &"street_lamp", "y": &"brazier", "*": &"star_lamp",
	"@": &"teleporter", "u": &"cauldron", "t": &"torch", "M": &"workbench", "O": &"furnace", "e": &"bed",
	"1": &"stone_floor", "2": &"brick_floor", "3": &"checker_floor", "4": &"gravel_path", "5": &"carpet_red",
	"6": &"carpet_blue", "7": &"floor", "8": &"thatch_roof", "9": &"tile_roof",
}
## The homestead.
const HOME_FLOORS: PackedStringArray = [
	"",
	"",
	"    77777777       333333",
	"    77555577       333333",
	"    77555577       366663",
	"    77777777       333333",
	"         4           4",
	"    44444444444444444444",
	"         4",
	"         4",
]
const HOME: PackedStringArray = [
	"",
	"   aaaaaaaaaa     bbbbbbbb",
	"   aePiKKiGOa     bUXiXRSb",
	"   a    C   a     b      b",
	"   a   CT  Ma     bF    Fb",
	"   a        a     b      b",
	"   awwaaaDawa     bBbdbbBb",
	"  h    o    ff        o  h",
	"  hkk     W  gfffff      h",
	"  h    H     f    f  @   h",
	"  h  s       f  v f      h",
	"  hhhhh   hhhffffffhhhhhhh",
]
const HOME_ROOFS: PackedStringArray = [
	"",
	"   9999999999     88888888",
	"   9999999999     88888888",
	"   9999999999     88888888",
	"   9999999999     88888888",
	"   9999999999     88888888",
	"   9999999999     88888888",
]
## The base under attack: from the wall eastwards.
const FORT_FLOORS: PackedStringArray = [
	"",
	"",
	"     1111111",
	"     1111111",
	"     1111111",
	"     1111111",
	"",
	"         4444444444",
]
const FORT: PackedStringArray = [
	"  IIIIIIIIIIIIIIIIIIIIIIIII",
	"  I y         q        q  I",
	"  I  aaaaaaaaa    l      nI",
	"  I  aeiGGiKMa            I",
	"  I  a       a   u        a",
	"  I  aaaaDaaaa            a ^",
	"  I                       a^",
	"  I  o           *        E ^",
	"  I                       a^^",
	"  I                       a",
	"  I y     t       q     q I",
	"  IIIIIIIIIIIIIIIIIIIIIIIII",
]
const FORT_ROOFS: PackedStringArray = [
	"",
	"",
	"     999999999",
	"     999999999",
	"     999999999",
	"     999999999",
]
const AREA: Vector2i = Vector2i(44, 30)
## Materials in the bag: [item id, count].
const BAG: Array[Array] = [[&"hammer", 1], [&"wood", 60], [&"stone", 40], [&"brick", 26], [&"iron_bar", 3], [&"nails", 14],
		[&"fiber", 12], [&"clay", 5], [&"glass", 4], [&"wool", 2], [&"coal", 6], [&"stone_wall", 3], [&"torch", 5],
		[&"sand", 9], [&"arrow", 20]]
const SHOT_NONE: String = ""

@export_enum("play", "menu", "mode", "house", "fort", "container") var shot: String = "play"
## The tab of "menu", the piece of "menu", "mode" and "container" (put beside the player).
@export var tab: StringName = &"walls"
@export var piece: StringName = &""
## Feet of the player, tile from the plan's corner.
@export var stand: Vector2i = Vector2i(9, 9)
@export var facing: Vector2i = Vector2i.DOWN
## Where "mode" points, tile from the player's.
@export var point_at: Vector2i = Vector2i(2, 0)
## "mode": pieces standing in a line from the player's side already, tiles from the player's.
@export var line: Array[Vector2i] = []
@export var clock_time: String = "12:00"
@export_range(1.0, 2.0, 0.5) var zoom: float = 1.0

var _main: Node = null
var _origin: Vector2i = Vector2i.ZERO
var _staged: bool = false


func _ready() -> void:
	GameServer.make_friend_codes = false
	var state: GameState = GameServer.state
	if state == null or not state.players.has(1):
		push_error("build_stage: no game running")
		return
	_origin = _find_origin(state.world.map)
	_clear(state)
	var is_fort: bool = shot == "fort"
	for rows: PackedStringArray in [FORT_FLOORS, FORT, FORT_ROOFS] if is_fort else [HOME_FLOORS, HOME, HOME_ROOFS]:
		_put_rows(state, rows)
	var player: PlayerState = state.players[1]
	player.position = DevPaths.stand_position(_origin + stand)
	player.spawn_point = player.position
	player.facing = facing
	for i: int in player.inventory.slots.size():
		player.inventory.set_slot(i, null)
	for i: int in BAG.size():
		player.inventory.set_slot(i, ItemStack.new(BAG[i][0], BAG[i][1]))
	if shot == "container":
		state.world.put_structure(_origin + stand + facing, WorldState.make_structure_entry(piece))
	for tile: Vector2i in line:
		state.world.put_structure(_origin + stand + tile, WorldState.make_structure_entry(piece))
	var parts: PackedStringArray = clock_time.split(":")
	state.clock.tick_in_day = ClockState.ticks_at(parts[0].to_int(), parts[1].to_int())
	_furnish(state)
	if is_fort:
		_attack(state)
	var packed: PackedScene = load(MAIN_SCENE) as PackedScene
	_main = packed.instantiate()
	add_child(_main)
	var camera: Camera2D = _main.get("camera") as Camera2D
	camera.zoom = Vector2.ONE * zoom


func _process(_delta: float) -> void:
	if _main == null:
		return
	var panels: PanelManager = _main.get("panels") as PanelManager
	if shot == "mode":
		_stage_mode(panels)
	if _staged:
		return
	_staged = true
	if shot == "container":
		panels.open_chest(_origin + stand + facing)
	if shot == "menu":
		panels.open(PanelRules.BUILD)
		panels.build_panel.open_tab(tab)
		if not piece.is_empty():
			panels.build_panel.select(piece)


## Build mode with the pointer on `point_at`.
func _stage_mode(panels: PanelManager) -> void:
	var mode: BuildMode = _main.get("build_mode") as BuildMode
	if not mode.is_active():
		mode.start(piece)
	var at: Vector2 = Vector2((_origin + stand + point_at) * WorldMap.TILE_SIZE) + Vector2(9, 9)
	var pointer: Vector2 = (get_viewport().get_canvas_transform() * at).round()
	mode.stage_pointer(pointer)
	panels.stage_mouse(pointer)


## A corner near the spawn whose AREA is on the map and holds no dwelling or lair.
func _find_origin(map: WorldMap) -> Vector2i:
	for ring: int in 60:
		for offset: Vector2i in [Vector2i(ring, 0), Vector2i(-ring, 0), Vector2i(0, ring), Vector2i(0, -ring)]:
			var corner: Vector2i = map.spawn_tile + offset - AREA / 2 + Vector2i(8, 8)
			if _is_free(map, Rect2i(corner - Vector2i(8, 8), AREA)):
				return corner
	return map.spawn_tile


static func _is_free(map: WorldMap, area: Rect2i) -> bool:
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			var tile: Vector2i = Vector2i(x, y)
			if not map.in_bounds(tile) or map.is_footprint(tile):
				return false
	return true


## Grass without anything on it.
func _clear(state: GameState) -> void:
	var map: WorldMap = state.world.map
	for y: int in AREA.y:
		for x: int in AREA.x:
			var tile: Vector2i = _origin - Vector2i(8, 8) + Vector2i(x, y)
			var is_rim: bool = x < 3 or y < 3 or x >= AREA.x - 3 or y >= AREA.y - 3
			if not is_rim:
				map.terrain[map.index_of(tile)] = Terrain.GRASS
			var inside: bool = x > 8 and y > 7 and x < AREA.x - 6 and y < AREA.y - 9
			if not state.world.node_id_at(tile).is_empty() and (inside or (x * 7 + y * 5) % 3 != 0):
				state.world.remove_node(tile)


func _put_rows(state: GameState, rows: PackedStringArray) -> void:
	for y: int in rows.size():
		for x: int in rows[y].length():
			var id: StringName = KEYS.get(rows[y][x], &"")
			if id.is_empty():
				continue
			var tile: Vector2i = _origin + Vector2i(x, y)
			var def: StructureDef = ContentDB.structure(id)
			if not state.world.node_id_at(tile).is_empty():
				state.world.remove_node(tile)
			if def.is_roof():
				state.world.roofs[tile] = id
			elif def.is_floor():
				state.world.floors[tile] = id
			else:
				state.world.put_structure(tile, WorldState.make_structure_entry(id))


## What is in the working pieces, the crops by the sprinklers, a partner for the teleporter.
func _furnish(state: GameState) -> void:
	var world: WorldState = state.world
	for tile: Vector2i in world.structures:
		match world.structure_id_at(tile):
			&"ballista":
				world.container_at(tile).add(&"arrow", 20)
			&"cannon":
				world.container_at(tile).add(&"bomb", 8)
			&"feeding_trough":
				world.container_at(tile).add(&"wheat", 5)
			&"beehive":
				world.structures[tile][WorldState.KEY_STOCK] = 2
			&"teleporter":
				world.structures[tile][WorldState.KEY_LINK] = 3
				var other: Vector2i = _origin + Vector2i(30, 16)
				var partner: Dictionary = WorldState.make_structure_entry(&"teleporter")
				partner[WorldState.KEY_LINK] = 3
				world.put_structure.call_deferred(other, partner)
			&"sprinkler":
				for x: int in range(-1, 2):
					var soil: Vector2i = tile + Vector2i(x, 1)
					if not world.structures.has(soil):
						world.tile_overrides[soil] = Terrain.TILLED_WET
						world.crops[soil] = WorldState.make_crop_entry(&"carrot" if x == 0 else &"wheat", 2, 0, true)


## Damaged walls and slimes at the gate.
func _attack(state: GameState) -> void:
	var gate: Vector2i = _origin + Vector2i(26, 7)
	for i: int in 5:
		var tile: Vector2i = gate + Vector2i(0, i - 3)
		if state.world.structures.has(tile):
			var most: int = Structures.max_hp_of(state.world, tile)
			state.world.structures[tile][WorldState.KEY_HP] = roundi(float(most) * [0.6, 0.28, 0.5, 0.2, 0.62][i])
	for offset: Vector2i in [Vector2i(2, 0), Vector2i(3, -2), Vector2i(4, 1), Vector2i(2, 2)]:
		var id: StringName = [&"slime", &"goblin", &"skeleton", &"slime"][(offset.x + offset.y) % 4]
		if ContentDB.enemy(id) != null:
			Enemies.spawn(state, id, WorldState.tile_center(gate + offset))

extends Node2D
## Dev scene: the art of version 2.0 staged at 480x270, one PAGE_* per scene file
## (art_preview_*.tscn). Uses the real lookups (StructureLooks, AnimatedCharacter,
## UiAssets), so it also shows that they fit the sheets.
##
## tools/godot.sh --path . -s tools/capture_scene.gd -- --scene=res://src/game/dev/art_preview_base.tscn --out=docs/screenshots/art2_base.png

const PAGE_BASE: int = 0
const PAGE_ANIMALS: int = 1
const PAGE_PEOPLE: int = 2
const ART: String = "res://assets/placeholder/"
const TILE: int = 16

## Letters of the base plan; [structure id, frame] or [structure id] for autotiles.
const PLAN_KEYS: Dictionary[String, Array] = {
	"a": [&"stone_wall"], "b": [&"brick_wall"], "B": [&"brick_window"], "w": [&"window_wall"], "h": [&"hedge"],
	"D": [&"stone_door", 1], "E": [&"iron_door", 0], "f": [&"fence"], "g": [&"fence_gate", 0],
	"T": [&"table", 0], "C": [&"chair", 0], "K": [&"bookshelf", 0], "F": [&"flower_pot", 0], "P": [&"painting", 0],
	"R": [&"banner_red", 0], "U": [&"banner_blue", 1], "G": [&"big_chest", 0], "L": [&"barrel", 0], "S": [&"armor_stand", 0],
	"X": [&"trophy_troll", 0], "Y": [&"trophy_yeti", 0], "Z": [&"trophy_dragon", 0], "s": [&"scarecrow", 0], "k": [&"sprinkler", 2],
	"H": [&"beehive", 1], "W": [&"well", 0], "v": [&"feeding_trough", 1], "^": [&"spike_trap", 1], "_": [&"spike_trap", 0],
	"q": [&"ballista", 3], "n": [&"cannon", 0], "l": [&"alarm_bell", 0], "i": [&"wall_torch", 0], "j": [&"wall_torch", 3], "J": [&"wall_torch", 6],
	"o": [&"street_lamp", 0], "y": [&"brazier", 1], "*": [&"star_lamp", 0], "@": [&"teleporter", 2], "&": [&"teleporter", 17],
	"u": [&"cauldron", 2], "m": [&"moon_chest", 0], "e": [&"dragon_egg", 0], "t": [&"thatch_roof"], "r": [&"tile_roof"],
	"1": [&"stone_floor", 0], "2": [&"brick_floor", 0], "3": [&"checker_floor", 0], "4": [&"gravel_path"], "5": [&"carpet_red"], "6": [&"carpet_blue"],
	"7": [&"floor", 0],
}
## Letters that connect to each other.
const RUNS: PackedStringArray = ["aD", "bBE", "fg", "h", "t", "r", "4", "5", "6"]
const FLOORS: PackedStringArray = [
	"",
	" 7777777777  333333333",
	" 7755557777  333333333",
	" 7755557777  333666333",
	" 7777777777  333666333",
	"    4            4",
	"    4            4",
	"    44444444444444",
	"         4",
	"         4",
]
const OBJECTS: PackedStringArray = [
	"aaaaaaaaaaaabbbbbbbbbbb",
	"aKPi iG GLSabKiR U iK b  tttt",
	"a  C       ab  X Y Z  b  tttt",
	"aj T     J abF      *Fb  tttt",
	"a  C  u    ab         b",
	"aaaaDaaaaaaabbbbBEBbbbb  rrrr",
	"  o             o      h rrrr",
	"                       h rrrr",
	"      l        s   ffgffh",
	" q  n   y  H  k    f    h",
	"                   f  v h",
	" @ & * m e W       f    h",
	"                   fffffh",
	" _^",
]
const ANIMALS: Array[StringName] = [&"chicken", &"chicken_baby", &"pig", &"pig_baby", &"sheep", &"sheep_shorn", &"sheep_baby", &"rabbit",
	&"penguin", &"cow", &"cow_baby", &"deer", &"horse", &"horse_baby", &"wolf_tame", &"baby_dragon"]
const PEOPLE: Array[StringName] = [&"hermit", &"smith", &"farmer", &"ranger", &"trader", &"alchemist", &"fisher"]

@export var page: int = PAGE_BASE


func _ready() -> void:
	var ground: ColorRect = ColorRect.new()
	ground.color = Color("58b848") if page != PAGE_PEOPLE else Color("4a3a6a")
	ground.size = Vector2(480, 270)
	add_child(ground)
	match page:
		PAGE_BASE:
			_base()
		PAGE_ANIMALS:
			_animals()
		PAGE_PEOPLE:
			_people()


# --- Base --------------------------------------------------------------------------

func _base() -> void:
	_plan(FLOORS, Vector2(8, 16))
	_plan(OBJECTS, Vector2(8, 16))
	_character(&"player", Vector2(112, 76), Vector2i.DOWN)
	_character(&"cow", Vector2(352, 190), Vector2i.LEFT)
	_character(&"chicken", Vector2(336, 206), Vector2i.DOWN)


func _plan(rows: PackedStringArray, at: Vector2) -> void:
	for y: int in rows.size():
		for x: int in rows[y].length():
			var key: String = rows[y][x]
			if not PLAN_KEYS.has(key):
				continue
			var entry: Array = PLAN_KEYS[key]
			var id: StringName = entry[0]
			var tile: Vector2i = Vector2i(x, y)
			var frame: int = entry[1] if entry.size() > 1 else _mask(rows, tile)
			var sprite: Sprite2D = Sprite2D.new()
			if StructureLooks.has_look(id):
				StructureLooks.apply(sprite, id, tile, frame)
			else:
				_floor(sprite, id, tile, frame)
			sprite.position += at
			if key in ["t", "r"]:
				sprite.position.y -= 8.0
			add_child(sprite)


func _floor(sprite: Sprite2D, id: StringName, tile: Vector2i, frame: int) -> void:
	sprite.texture = StructureLooks.texture_at(str(StructureLooks.FLOOR_ART[id]))
	@warning_ignore("integer_division")
	sprite.hframes = sprite.texture.get_width() / TILE
	sprite.frame = frame
	sprite.centered = false
	sprite.position = Vector2(tile * TILE)


func _mask(rows: PackedStringArray, tile: Vector2i) -> int:
	var run: String = rows[tile.y][tile.x]
	for r: String in RUNS:
		if r.contains(run):
			run = r
	var mask: int = 0
	var bit: int = 1
	for d: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var q: Vector2i = tile + d
		if q.y >= 0 and q.y < rows.size() and q.x >= 0 and q.x < rows[q.y].length() and run.contains(rows[q.y][q.x]):
			mask |= bit
		bit *= 2
	return mask


# --- Animals -----------------------------------------------------------------------

func _animals() -> void:
	for i: int in ANIMALS.size():
		@warning_ignore("integer_division")
		var row: int = i / 6
		var at: Vector2 = Vector2(22 + (i % 6) * 78, 40 + row * 40)
		_character(ANIMALS[i], at, Vector2i.DOWN)
		_character(ANIMALS[i], at + Vector2(32, 0), Vector2i.LEFT if i % 2 == 0 else Vector2i.RIGHT, true)
	_character(&"player", Vector2(430, 120), Vector2i.DOWN)
	var x: int = 40
	for dir: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
		_rider(Vector2(x, 186), dir)
		x += 56
	for i: int in 8:
		var icon: Sprite2D = Sprite2D.new()
		icon.texture = UiAssets.item_icon([&"egg", &"milk", &"wool", &"raw_beef", &"steak", &"cooked_fish", &"saddle", &"dragon_egg"][i])
		icon.position = Vector2(270 + i * 24, 176)
		add_child(icon)


## The player on a horse, put together as chars/horse_saddled.json "rider" says: mount,
## player without the lowest rows, the over sheet.
func _rider(feet: Vector2, dir: Vector2i) -> void:
	var mount: AnimatedCharacter.Sheet = AnimatedCharacter.load_sheet(&"horse_saddled")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ART + "chars/horse_saddled.json"))
	var rider: Dictionary = data["rider"]
	var dir_name: String = {Vector2i.DOWN: "down", Vector2i.LEFT: "left", Vector2i.RIGHT: "right", Vector2i.UP: "up"}[dir]
	var row: int = (data["rows"] as Array).find(dir_name)
	var offset: Array = rider["offset"][dir_name][0]
	var cell: Vector2i = Vector2i(32, 32)
	assert(mount != null)
	_cell(ART + "chars/horse_saddled.png", Rect2i(Vector2i(0, row) * cell, cell), feet)
	var hidden: int = rider["hide_bottom_rows"]
	var seat: Vector2 = feet + Vector2(float(offset[0]), float(offset[1]) - float(hidden))
	_cell(ART + "chars/player.png", Rect2i(0, row * 24, 16, 24 - hidden), seat)
	_cell(ART + str(rider["over"]), Rect2i(Vector2i(0, row) * cell, cell), feet)


## A piece of a sheet, bottom-centred on `feet`.
func _cell(path: String, region: Rect2i, feet: Vector2) -> void:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = load(path) as Texture2D
	sprite.region_enabled = true
	sprite.region_rect = Rect2(region)
	sprite.centered = false
	@warning_ignore("integer_division")
	sprite.position = feet - Vector2(region.size.x / 2, region.size.y)
	add_child(sprite)


func _character(id: StringName, feet: Vector2, dir: Vector2i, moving: bool = false) -> void:
	var who: AnimatedCharacter = AnimatedCharacter.new()
	add_child(who)
	who.setup(id)
	who.position = feet
	who.set_facing(dir)
	who.set_moving(moving)


# --- People and interface ----------------------------------------------------------

func _people() -> void:
	for i: int in PEOPLE.size():
		for f: int in 5:
			_cell("%sportraits/%s.png" % [ART, PEOPLE[i]], Rect2i(f * 32, 0, 32, 32), Vector2(24 + i * 38, 40 + f * 36))
		_character(PEOPLE[i], Vector2(24 + i * 38, 212), Vector2i.DOWN)
	_cell(ART + "structures/alchemist_tower.png", Rect2i(0, 0, 48, 64), Vector2(320, 76))
	_cell(ART + "structures/fisher_hut.png", Rect2i(0, 0, 48, 48), Vector2(380, 76))
	var y: int = 100
	for sheet: String in ["build_tabs", "effects", "weather", "emotes", "hearts", "map_markers", "skill_icons"]:
		var texture: Texture2D = load("%sui/%s.png" % [ART, sheet]) as Texture2D
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture = texture
		sprite.centered = false
		sprite.position = Vector2(290, y) if sheet != "map_markers" else Vector2(200, 240)
		add_child(sprite)
		if sheet != "map_markers":
			y += texture.get_height() + 6

extends Node2D
## Dev scene: the second half of the art of version 2.0 staged at 480x270, one scene file per
## topic (art_preview_wastes, _dragon, _fx.tscn). Each topic has several pages and turns to
## the next one every PAGE_SECONDS, so one capture run gets them all:
##
## tools/godot.sh --path . --fixed-fps 60 -s tools/capture_scene.gd -- --scene=res://src/game/dev/art_preview_dragon.tscn --out=docs/screenshots/art3_dragon.png --delay=0.5 --frames=4 --interval=1
##
## The ground is laid here from terrain.json, also the layers ash, basalt and lava that
## DualGrid does not know yet: LAYERS and CODES are what it needs. The effects are read from
## fx/fx.json as the views should.

const TOPIC_WASTES: int = 0
const TOPIC_DRAGON: int = 1
const TOPIC_FX: int = 2
const PAGE_SECONDS: float = 1.0
const ART: String = "res://assets/placeholder/"
const TILE: int = 16

## Transition sets in draw order, the bit of a layer = its place here.
const LAYERS: PackedStringArray = ["deep_over_shallow", "sand_over_water", "grass_over_sand", "dirt_over_grass", "forest_over_grass", "rocky_over_grass",
	"snow_over_grass", "ash_over_grass", "basalt_over_ash", "lava_over_basalt"]
## Map letter -> [material, tile code].
const GROUND: Dictionary[String, Array] = {
	"w": ["water_shallow", 0], "s": ["sand", 0b0000000010], "g": ["grass", 0b0000000110], "d": ["dirt", 0b0000001110],
	"f": ["forest_floor", 0b0000010110], "r": ["rocky", 0b0000100110], "n": ["snow", 0b0001000110],
	"a": ["ash", 0b0010000110], "b": ["basalt", 0b0110000110], "l": ["lava", 0b1110000110],
}
const LAND: PackedStringArray = [
	"ffggggggwwwwssaaaaaaaaaaaaaaaa",
	"ffgggggggwwwssaaaaaaaaaabbbbbb",
	"gggggggggssssaaaaaaaaabbbbbbbb",
	"ggggddggggssaaaaaaaaabbbblllbb",
	"gggdddggggaaaaaaaaaaabbblllllb",
	"ggggddgggaaaaaaaaaaaabbblllllb",
	"ggggggggaaaaaabbbbaaaabbbblllb",
	"gggggggaaaaaabbllbbaaaabbbbbbb",
	"rrgggaaaaaaabblllbbaaaaaaabbba",
	"rrrgaaaaaaaabbllbbaaaaaaaaaaaa",
	"rrrraaaaaaaaabbbbaaaaaaaaaaaaa",
	"rraaaaaaaaaaaaaaaaaaaaaaaaaaaa",
	"aaaaaaaaaaaaaaaaaaaaaaaabbbbba",
	"abbbbaaaaaaaaaaaaaaaaabbbllbbb",
	"bblllbbaaaaaaaaaaaaaabbbllllbb",
	"blllllbbaaaaaaaaaaaaabbbblllbb",
	"bblllbbaaaaaaaaaaaaaaabbbbbbbb",
]
## Pictures of LAND: [path, feet x, feet y, frames, column].
const THINGS: Array[Array] = [
	["nodes/oak_tree", 34, 46, 1], ["nodes/pine_tree", 72, 40, 1], ["nodes/stump_oak", 56, 72, 1], ["nodes/stump_pine", 104, 88, 1], ["nodes/cactus", 196, 30, 1],
	["nodes/cactus", 184, 62, 1], ["nodes/charred_tree", 232, 46, 1], ["nodes/charred_tree", 296, 60, 1], ["nodes/charred_tree", 154, 118, 1],
	["nodes/stump_charred", 262, 54, 1], ["nodes/charred_tree", 38, 214, 1], ["nodes/obsidian_rock", 344, 48, 1], ["nodes/obsidian_rock", 440, 126, 1],
	["nodes/obsidian_rock", 24, 208, 1], ["nodes/sulfur_vent_steam", 312, 100, 4], ["nodes/sulfur_vent_steam", 120, 232, 4], ["nodes/fire_flower", 168, 176, 1],
	["nodes/fire_flower", 330, 190, 1], ["nodes/fire_flower_picked", 184, 184, 1], ["nodes/meteor_rock_glow", 88, 168, 4], ["structures/dragon_nest", 444, 180, 1],
	["nodes/ore_iron", 24, 160, 1], ["nodes/berry_bush", 120, 56, 1],
]

@export var topic: int = TOPIC_WASTES

var _page: Node2D = null
var _page_no: int = -1
var _time: float = 0.0
## [sprite, first frame, frame count, fps, time offset] of everything that moves.
var _moving: Array[Array] = []
var _fx: Dictionary = {}
var _font: Font = null


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ART + "fx/fx.json"))
	_fx = info["fx"]
	_font = load(ART + "ui/font_5x7.fnt") as Font
	_turn()


func _process(delta: float) -> void:
	_time += delta
	if int(_time / PAGE_SECONDS) != _page_no:
		_turn()
	for m: Array in _moving:
		var sprite: Sprite2D = m[0]
		sprite.frame = int(m[1]) + int((_time + float(m[4])) * float(m[3])) % int(m[2])


func _turn() -> void:
	_page_no = int(_time / PAGE_SECONDS)
	_moving.clear()
	if _page != null:
		_page.queue_free()
	_page = Node2D.new()
	add_child(_page)
	var pages: Array[Callable] = [_land, _line_up]
	if topic == TOPIC_DRAGON:
		pages = [_dragon_row.bind("down"), _dragon_row.bind("left"), _dragon_row.bind("up"), _dragon_fight]
	elif topic == TOPIC_FX:
		pages = [_fx_small, _fx_bursts, _fx_rings, _fx_warnings, _fx_bodies, _fx_storm]
	pages[_page_no % pages.size()].call()


# --- Building blocks ---------------------------------------------------------------

func _back(color: String) -> void:
	var ground: ColorRect = ColorRect.new()
	ground.color = Color(color)
	ground.size = Vector2(480, 270)
	_page.add_child(ground)


func _label(text: String, at: Vector2) -> void:
	var label: Label = Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_color_override("font_color", Color("fff6e0"))
	_page.add_child(label)


func _sprite(texture: Texture2D, at: Vector2, anchor: Vector2, columns: int, rows: int, frame: int) -> Sprite2D:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	sprite.hframes = columns
	sprite.vframes = rows
	sprite.frame = frame
	sprite.offset = -anchor
	sprite.position = at.round()
	_page.add_child(sprite)
	return sprite


## Effect `id` with its anchor at `at`: frame `frame`, or running when it is -1.
func _effect(id: String, at: Vector2, frame: int = -1, offset: float = 0.0) -> Sprite2D:
	var e: Dictionary = _fx[id]
	var frames: int = int(e["frames"])
	var columns: int = int(e.get("columns", frames))
	var sprite: Sprite2D = _sprite(load(ART + str(e["image"])) as Texture2D, at, Vector2(float(e["anchor"][0]), float(e["anchor"][1])),
			columns, int(e.get("rows", 1)), maxi(frame, 0))
	if frame < 0:
		_moving.append([sprite, 0, frames, maxf(float(e["fps"]), 1.0), offset])
	return sprite


## All frames of effect `id` side by side, the first anchor at `at`.
func _row(id: String, at: Vector2, step: float) -> void:
	for i: int in int(_fx[id]["frames"]):
		_effect(id, at + Vector2(step * float(i), 0), i)


## Character `id`, feet at `at`; `frame` -1 = the action runs.
func _body(id: String, at: Vector2, dir: String, action: String, frame: int = -1) -> Sprite2D:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%schars/%s.json" % [ART, id]))
	var rows: Array = info["rows"]
	var columns: int = int(info["columns"])
	var row: int = maxi(rows.find(dir), 0)
	var cells: Array = info["actions"][action]
	var sprite: Sprite2D = _sprite(load("%schars/%s.png" % [ART, id]) as Texture2D, at + Vector2(0, 1), Vector2(float(info["anchor"][0]), float(info["anchor"][1]) + 1.0),
			columns, rows.size(), row * columns + int(cells[0]) + maxi(frame, 0))
	if frame < 0:
		_moving.append([sprite, row * columns + int(cells[0]), int(cells[1]), 6.0, 0.0])
	return sprite


func _shadow(at: Vector2, half: Vector2) -> void:
	var image: Image = Image.create_empty(int(half.x) * 2, int(half.y) * 2, false, Image.FORMAT_RGBA8)
	for y: int in image.get_height():
		for x: int in image.get_width():
			if ((Vector2(float(x) + 0.5, float(y) + 0.5) - half) / half).length() <= 1.0:
				image.set_pixel(x, y, Color(0.1, 0.07, 0.19, 0.35))
	_sprite(ImageTexture.create_from_image(image), at, half, 1, 1, 0)


# --- Ground ------------------------------------------------------------------------

## `rows` of GROUND letters as one picture: base tiles inside, the transition layers of the
## dual grid over every border.
func _ground(rows: PackedStringArray, tick: int = 0) -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TerrainTiles.TERRAIN_JSON))
	var atlas: Image = (load(ART + "terrain/terrain.png") as Texture2D).get_image()
	var size: Vector2i = Vector2i(rows[0].length(), rows.size())
	var out: Image = Image.create_empty(size.x * TILE, size.y * TILE, false, atlas.get_format())
	for y: int in size.y:
		for x: int in size.x:
			var tile: Vector2i = Vector2i(x, y)
			out.blend_rect(atlas, Rect2i(_base(info, rows, tile, tick) * TILE, Vector2i(TILE, TILE)), tile * TILE)
	for layer: int in LAYERS.size():
		var set_name: String = LAYERS[layer]
		for y: int in size.y + 1:
			for x: int in size.x + 1:
				var mask: int = 0
				for i: int in 4:
					@warning_ignore("integer_division")
					var corner: Vector2i = Vector2i(x - 1 + i % 2, y - 1 + i / 2)
					mask |= ((_code(rows, corner) >> layer) & 1) << i
				if mask == 0 or not _touches_border(rows, Vector2i(x, y)):
					continue
				var name_of: String = "%s_%d" % [set_name, mask]
				var at: Vector2i = _tile(info, name_of, tick)
				if mask == 15:
					at = _pick(info, str(info["transitions"][set_name]["upper"]), Vector2i(x, y), tick)
				@warning_ignore("integer_division")
				out.blend_rect(atlas, Rect2i(at * TILE, Vector2i(TILE, TILE)), Vector2i(x, y) * TILE - Vector2i(TILE, TILE) / 2)
	_sprite(ImageTexture.create_from_image(out), Vector2.ZERO, Vector2.ZERO, 1, 1, 0)


func _letter(rows: PackedStringArray, tile: Vector2i) -> String:
	return rows[clampi(tile.y, 0, rows.size() - 1)][clampi(tile.x, 0, rows[0].length() - 1)]


func _code(rows: PackedStringArray, tile: Vector2i) -> int:
	return GROUND[_letter(rows, tile)][1]


func _is_border(rows: PackedStringArray, tile: Vector2i) -> bool:
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if _letter(rows, tile + Vector2i(dx, dy)) != _letter(rows, tile):
				return true
	return false


func _touches_border(rows: PackedStringArray, cell: Vector2i) -> bool:
	for i: int in 4:
		@warning_ignore("integer_division")
		if _is_border(rows, cell + Vector2i(i % 2 - 1, i / 2 - 1)):
			return true
	return false


func _base(info: Dictionary, rows: PackedStringArray, tile: Vector2i, tick: int) -> Vector2i:
	return _pick(info, "water_shallow" if _is_border(rows, tile) else str(GROUND[_letter(rows, tile)][0]), tile, tick)


## Atlas cell of `material` on `tile`: its pattern, else one of its weighted variants.
func _pick(info: Dictionary, material: String, tile: Vector2i, tick: int) -> Vector2i:
	if (info["patterns"] as Dictionary).has(material):
		var p: Dictionary = info["patterns"][material]
		var size: Vector2i = Vector2i(int(p["size"][0]), int(p["size"][1]))
		var x: int = tile.x - floori(float(tile.y) / float(size.y)) * int(p["row_shift"])
		return Vector2i(int(p["origin"][0]) + posmod(x, size.x), int(p["origin"][1]) + posmod(tile.y, size.y))
	if not (info["variants"] as Dictionary).has(material):
		return _tile(info, material, tick)
	var choices: PackedStringArray = PackedStringArray()
	for i: int in (info["variants"][material] as Array).size():
		for n: int in int(info["variant_weights"][material][i]):
			choices.append(str(info["variants"][material][i]))
	return _tile(info, choices[TerrainTiles.variant_index(tile, choices.size())], tick)


## Cell of tile `tile_name`, in an animation the one of step `tick`.
func _tile(info: Dictionary, tile_name: String, tick: int) -> Vector2i:
	var shown: String = tile_name
	for key: String in info["animations"]:
		var frames: Array = info["animations"][key]
		if frames[0] == tile_name:
			shown = str(frames[tick % frames.size()])
	var cell: Array = info["tiles"][shown]
	return Vector2i(int(cell[0]), int(cell[1]))


# --- Wastes ------------------------------------------------------------------------

func _land() -> void:
	_ground(LAND)
	_effect("crater", Vector2(88, 164), 1)
	var things: Array[Array] = THINGS.duplicate()
	things.sort_custom(func(a: Array, b: Array) -> bool: return int(a[2]) < int(b[2]))
	for t: Array in things:
		var texture: Texture2D = load("%s%s.png" % [ART, t[0]]) as Texture2D
		var frames: int = t[3]
		var size: Vector2 = Vector2(float(texture.get_width()) / float(frames), float(texture.get_height()))
		var sprite: Sprite2D = _sprite(texture, Vector2(float(t[1]), float(t[2])), Vector2(size.x / 2.0, size.y), frames, 1, 0)
		if frames > 1:
			_moving.append([sprite, 0, frames, 5.0, float(t[1])])
	for tile: Vector2i in [Vector2i(17, 11), Vector2i(18, 11), Vector2i(18, 12), Vector2i(17, 12), Vector2i(16, 12)]:
		_effect("burning_ground", Vector2(tile * TILE), (tile.x + tile.y) % 2 * 4 + tile.x % 4)
	var bodies: Array[Array] = [["fire_slime", 224, 128, "down", "idle"], ["fire_slime_small", 212, 150, "down", "move"], ["ember_imp", 320, 150, "left", "attack"],
		["scorpion", 128, 150, "right", "idle"], ["lava_golem", 200, 226, "right", "attack_a"], ["ash_wraith", 280, 240, "up", "walk"],
		["player", 254, 190, "left", "idle"], ["dragon", 376, 200, "left", "breath"]]
	for b: Array in bodies:
		var big: bool = b[0] in ["lava_golem", "dragon"]
		_shadow(Vector2(float(b[1]), float(b[2]) - 1.0), Vector2(18, 7) if b[0] == "dragon" else (Vector2(12, 5) if big else Vector2(6, 3)))
		_body(b[0], Vector2(float(b[1]), float(b[2])), b[3], b[4], 0 if b[4] in ["attack", "attack_a"] else (1 if b[4] == "breath" else 0))
	for i: int in 9:
		var t2: float = float(i) / 9.0
		_effect("fire_breath", Vector2(346, 172) + Vector2(-88, 12).rotated((float(i % 3) - 1.0) * 0.26) * t2, mini(int(t2 * 6.0), 5))


func _line_up() -> void:
	var rows: PackedStringArray = PackedStringArray()
	for y: int in 17:
		rows.append("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")
	_ground(rows)
	_label("idle        walk         wind-up     strike     after      hurt", Vector2(84, 6))
	var lines: Array[Array] = [["player", 30, "walk"], ["fire_slime", 54, "move"], ["fire_slime_small", 78, "move"], ["ember_imp", 108, "walk"], ["scorpion", 138, "walk"],
		["ash_wraith", 168, "walk"], ["lava_golem", 208, "walk"], ["yeti", 248, "walk"]]
	for line: Array in lines:
		var id: String = line[0]
		var y: float = line[1]
		var attack: String = "attack_a" if id in ["lava_golem", "yeti"] else "attack"
		_label(id, Vector2(6, y - 10.0))
		var poses: Array[Array] = [["down", "idle", 0], ["left", "idle", 1], ["down", line[2], 0], ["left", line[2], 1], ["up", line[2], 2],
			["down", attack, 0], ["left", attack, 0], ["down", attack, 1], ["left", attack, 1], ["down", attack, 2], ["left", attack, 2], ["down", "hurt", 0]]
		for i: int in poses.size():
			var at: Vector2 = Vector2(92.0 + 34.0 * float(i), y)
			_shadow(at - Vector2(0, 1), Vector2(12, 5) if id in ["lava_golem", "yeti"] else Vector2(6, 3))
			_body(id, at, poses[i][0], poses[i][1], poses[i][2])


# --- Dragon ------------------------------------------------------------------------

func _dragon_row(dir: String) -> void:
	_back("6a6069")
	var actions: Array[Array] = [["idle", 2], ["walk", 4], ["claw", 4], ["tail", 4], ["breath", 4], ["takeoff", 3], ["fly", 4], ["fireball", 2], ["land", 3], ["summon", 3],
		["hurt", 1], ["death", 4]]
	var i: int = 0
	for a: Array in actions:
		for f: int in int(a[1]):
			@warning_ignore("integer_division")
			var at: Vector2 = Vector2(28.0 + 53.0 * float(i % 9), 50.0 + 54.0 * float(i / 9))
			_body("dragon", at, dir, a[0], f)
			if f == 0:
				_label(a[0], at + Vector2(-24, -1))
			i += 1
	_body("player", Vector2(150, 266), dir, "idle", 0)
	_body("baby_dragon", Vector2(180, 266), dir, "idle", 0)
	_body("lava_golem", Vector2(216, 266), dir, "idle", 0)
	for k: int in 3:
		_effect("dragon_shadow", Vector2(276.0 + 50.0 * float(k), 254), k * 2 + 1)


func _dragon_fight() -> void:
	_ground(LAND)
	_effect("warning_circle_24", Vector2(226, 86), 5)
	_effect("fireball", Vector2(226, 44), 1)
	_effect("fireball_hit", Vector2(146, 118), 2)
	_effect("dragon_shadow", Vector2(300, 126), 4)
	_body("dragon", Vector2(300, 100), "left", "fly", 0)
	_shadow(Vector2(120, 226), Vector2(18, 7))
	_effect("shock_wave", Vector2(120, 222), 2)
	_body("dragon", Vector2(120, 228), "down", "land", 1)
	_shadow(Vector2(330, 216), Vector2(18, 7))
	_body("dragon", Vector2(330, 217), "down", "summon", 2)
	for x: int in 3:
		_effect("spawn_smoke", Vector2(380.0 + 28.0 * float(x), 224.0 + 10.0 * float(x % 2)), 1 + x)
	_body("ember_imp", Vector2(282, 240), "left", "attack", 0)
	_effect("imp_fire", Vector2(240, 232), 4)
	_body("player", Vector2(208, 200), "down", "walk", 1)


# --- Effects -----------------------------------------------------------------------

func _fx_small() -> void:
	_back("5a7a4a")
	var strips: Array[Array] = [["imp_fire", 12, 12], ["fire_staff", 156, 12], ["ice_staff", 300, 12], ["star_sword", 12, 32], ["crossbow_bolt", 156, 32], ["grapple_hook", 300, 32],
		["bomb", 12, 52], ["boomerang", 156, 52]]
	for s: Array in strips:
		_row(s[0], Vector2(float(s[1]), float(s[2])), 17.0)
	_row("heal_sparkle", Vector2(300, 64), 17.0)
	_row("burning_ground", Vector2(4, 66), 16.0)
	_row("fire_breath", Vector2(148, 78), 24.0)
	_row("meteor_trail", Vector2(412, 60), 15.0)
	_row("ember", Vector2(300, 76), 8.0)
	_row("ice_hit", Vector2(18, 100), 25.0)
	_row("lightning_hit", Vector2(150, 102), 25.0)
	_row("shadow_smoke", Vector2(258, 110), 25.0)
	_row("fireball", Vector2(392, 104), 25.0)
	_row("shadow_step", Vector2(12, 142), 17.0)
	_row("spawn_smoke", Vector2(230, 146), 34.0)
	_row("meteor", Vector2(20, 206), 50.0)
	_row("crater", Vector2(236, 176), 50.0)
	# A grapple in use, and an arc that jumps from the staff over three bodies.
	for i: int in 13:
		_effect("chain_link", Vector2(232.0 + 5.0 * float(i), 204), i % 2)
	_effect("grapple_hook", Vector2(300, 204), 0)
	_body("player", Vector2(224, 212), "right", "attack", 1)
	var at: Vector2 = Vector2(330, 196)
	for piece: int in [0, 0, 2, 4, 0, 6]:
		var step: Vector2 = [Vector2(16, 0), Vector2(16, 16), Vector2(0, 16), Vector2(-16, 16)][piece / 2]
		_effect("chain_arc", at + step / 2.0, piece)
		at += step
	_effect("lightning_hit", at, 1)
	_row("rain_drop", Vector2(236, 240), 9.0)
	_row("rain_splash", Vector2(272, 240), 11.0)
	_row("snow_flake", Vector2(236, 256), 9.0)
	_row("ash_flake", Vector2(276, 256), 9.0)
	_row("puddle", Vector2(22, 256), 34.0)


func _fx_bursts() -> void:
	_back("6a6069")
	_row("explosion", Vector2(34, 42), 58.0)
	_row("fireball_hit", Vector2(30, 118), 54.0)
	_row("meteor_hit", Vector2(46, 206), 56.0)


func _fx_rings() -> void:
	_back("5a7a4a")
	_row("hammer_slam", Vector2(36, 36), 76.0)
	_row("whirlwind", Vector2(38, 108), 78.0)
	_body("player", Vector2(38, 108), "down", "attack", 1)
	_row("lightning_bolt", Vector2(20, 268), 30.0)
	_row("lightning_flash", Vector2(220, 158), 54.0)
	for i: int in 3:
		_effect("shock_wave", Vector2(250, 226), i * 2)
	for i2: int in 3:
		_effect("quake", Vector2(370, 226), i2 * 2)


func _fx_warnings() -> void:
	_ground(LAND)
	_row("warning_circle_24", Vector2(30, 30), 54.0)
	for i: int in 3:
		_effect("warning_circle_36", Vector2(44.0 + 80.0 * float(i), 106), [0, 4, 7][i])
	_effect("warning_circle_60", Vector2(66, 206), 5)
	_effect("warning_cone", Vector2(250, 170), 8 + 2)
	# Any shape from the tile: the claw's arc (130 degrees, 42 px) and the breath's cone at free angles.
	_area(Vector2(190, 210), 42.0, 130.0, 20.0)
	_area(Vector2(350, 100), 100.0, 50.0, 163.0)
	_area(Vector2(420, 210), 50.0, 360.0, 0.0)
	_body("dragon", Vector2(420, 228), "left", "tail", 0)


func _area(at: Vector2, radius: float, arc: float, direction: float) -> void:
	var shape: Polygon2D = Polygon2D.new()
	var points: PackedVector2Array = PackedVector2Array()
	if arc < 360.0:
		points.append(at)
	for i: int in 33:
		points.append((at + Vector2.from_angle(deg_to_rad(direction + arc * (float(i) / 32.0 - 0.5))) * radius).round())
	shape.polygon = points
	shape.uv = points
	var strip: Image = (load(ART + "fx/warning_fill.png") as Texture2D).get_image()
	shape.texture = ImageTexture.create_from_image(strip.get_region(Rect2i(0, 0, TILE, TILE)))
	shape.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_page.add_child(shape)
	# The rim pixel by pixel: every line of the outline, stepped at full pixels.
	var rim: Image = Image.create_empty(480, 270, false, Image.FORMAT_RGBA8)
	for i2: int in points.size():
		var from: Vector2 = points[i2]
		var to: Vector2 = points[(i2 + 1) % points.size()]
		var steps: int = maxi(int(maxf(absf(to.x - from.x), absf(to.y - from.y))), 1)
		for k: int in steps + 1:
			var p: Vector2i = Vector2i(from.lerp(to, float(k) / float(steps)).round())
			if Rect2i(0, 0, 480, 270).has_point(p):
				rim.set_pixelv(p, Color("ff4d4d"))
	_sprite(ImageTexture.create_from_image(rim), Vector2.ZERO, Vector2.ZERO, 1, 1, 0)


func _fx_bodies() -> void:
	_back("5a7a4a")
	var x: float = 26.0
	for id: String in ["burning", "poisoned", "frozen", "stunned", "wet"]:
		_label(id, Vector2(x - 16.0, 2))
		_body("player", Vector2(x, 44), "down", "idle", 0)
		_effect("status_" + id, Vector2(x, 44) - (Vector2(0, 21) if id == "stunned" else Vector2.ZERO), 1)
		_body("fire_slime" if id == "burning" else "slime", Vector2(x + 26.0, 44), "down", "idle", 0)
		_effect("status_" + id, Vector2(x + 26.0, 44) - (Vector2(0, 11) if id == "stunned" else Vector2.ZERO), 2)
		_body("forest_troll", Vector2(x + 62.0, 44), "down", "idle", 0)
		_effect("status_%s_big" % id, Vector2(x + 62.0, 44) - (Vector2(0, 31) if id == "stunned" else Vector2.ZERO), 1)
		x += 94.0
	x = 32.0
	for id2: String in ["giant", "swift", "burning", "frozen", "vampire", "explosive", "golden"]:
		_label(id2, Vector2(x - 24.0, 58))
		_effect("elite_" + id2, Vector2(x, 104), 1)
		_body("goblin", Vector2(x, 106), "down", "idle", 0)
		_effect("elite_%s_big" % id2, Vector2(x + 2.0, 172), 2)
		_body("lava_golem" if id2 != "frozen" else "yeti", Vector2(x + 2.0, 178), "down", "idle", 0)
		x += 68.0
	var streak: Texture2D = load(ART + "ui/streak.png") as Texture2D
	var moon: Texture2D = load(ART + "ui/blood_moon.png") as Texture2D
	for i: int in 8:
		_sprite(streak, Vector2(30.0 + 44.0 * float(i), 220), Vector2(20, 14), 8, 1, i)
	for i2: int in 4:
		_sprite(moon, Vector2(384.0 + 26.0 * float(i2), 220), Vector2(12, 12), 4, 1, i2)


func _fx_storm() -> void:
	_ground(LAND)
	for p: Array in [[60, 130, 0], [130, 70, 2], [40, 100, 4]]:
		_effect("puddle", Vector2(float(p[0]), float(p[1])), p[2])
	_body("player", Vector2(150, 120), "down", "walk", 1)
	_effect("status_wet", Vector2(150, 120), 1)
	_effect("lightning_flash", Vector2(96, 172), 1)
	_effect("lightning_bolt", Vector2(96, 172), 0)
	var dark: ColorRect = ColorRect.new()
	dark.color = Color(0.1, 0.07, 0.25, 0.3)
	dark.size = Vector2(480, 270)
	_page.add_child(dark)
	for i: int in 110:
		_effect("rain_drop", _spot(i, Rect2(0, 0, 236, 270)), i % 3)
	for i2: int in 30:
		_effect("rain_splash", _spot(i2 + 500, Rect2(0, 0, 236, 270)), i2 % 4)
	for i3: int in 70:
		_effect("ash_flake", _spot(i3 + 900, Rect2(240, 0, 240, 130)), i3 % 3 if i3 % 8 else 3)
	for i4: int in 70:
		_effect("snow_flake", _spot(i4 + 1300, Rect2(240, 132, 116, 138)), i4 % 4)
	_effect("fog", Vector2(352, 142), 0)


## Scattered place number `i` in `area`.
func _spot(i: int, area: Rect2) -> Vector2:
	return area.position + Vector2(float(TerrainTiles.variant_index(Vector2i(i, 3), 997)), float(TerrainTiles.variant_index(Vector2i(i, 11), 991))) / 997.0 * area.size

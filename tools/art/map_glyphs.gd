extends "res://tools/art/art_module.gd"
## Small pictures on the map screen (docs/SPEC.md 9.3): ui/map_glyphs.png, one row of 14x10
## cells in the order of MapGlyphs.Kind; each stands on the bottom row, centred on column 7.

const CELL: Vector2i = Vector2i(14, 10)
const OAK: PackedStringArray = [
	"..hhm..",
	".hmmmd.",
	"hmmmmdd",
	"mmmmddd",
	".ddddd.",
	"...w...",
	"...w...",
]
const PINE: PackedStringArray = [
	"...h...",
	"...md..",
	"..hmd..",
	"..mmdd.",
	".hmmdd.",
	".mmmddd",
	"dddddd.",
	"...w...",
]
const HILL: PackedStringArray = [
	"....hh.......",
	"...hmmd......",
	"..hhmmdd.h...",
	"..hmmmdhhmd..",
	".hhmmdddmmdd.",
	".hmmmmddmmddd",
	"hhmmmdddmdddd",
]
const BARE: PackedStringArray = [
	"..w...w",
	"w.ww.w.",
	".w.www.",
	"..ww...",
	"...w...",
	"...w...",
]


func build() -> void:
	var looks: Array[Array] = [
		[OAK, {"h": "LEAF_HI", "m": "LEAF", "d": "LEAF_LO", "w": "UMBER"}],
		[PINE, {"h": "PINE_HI", "m": "PINE", "d": "PINE_LO", "w": "UMBER"}],
		[PINE, {"h": "WHITE", "m": "SNOW_LO", "d": "PINE_LO", "w": "UMBER"}],
		[BARE, {"w": "ASH_LO"}],
		[HILL, {"h": "STONE_HI", "m": "ROCK_HI", "d": "ROCK_LO"}],
	]
	var frames: Array[Canvas] = []
	for look: Array in looks:
		var rows: PackedStringArray = look[0]
		var colors: Dictionary[String, String] = {}
		colors.merge(look[1])
		var cv: Canvas = canvas(CELL.x, CELL.y)
		cv.stamp(rows, CELL.x / 2 - rows[0].length() / 2, CELL.y - rows.size(), legend(colors))
		frames.append(cv)
	add_png("ui/map_glyphs.png", strip(frames), {
		"purpose": "map screen pictures, 14x10 cells: oak, pine, snowy pine, bare tree, hill (MapGlyphs.Kind)",
		"cell": [CELL.x, CELL.y], "columns": frames.size(),
	})

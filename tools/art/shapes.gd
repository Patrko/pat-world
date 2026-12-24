extends "res://tools/art/art_module.gd"
## Marks that differ in shape as well as in colour, for the "Colour-blind markers" setting
## (docs/SPEC.md 11.9): ui/shape_markers.png, one row of 11x11 cells like the map markers.
## The friend shapes replace the round dots of map_markers.png under the same keys.

const CELL: int = 11
const FRIEND_CIRCLE: PackedStringArray = [
	"...........",
	"...kkkkk...",
	"..kTTTTTk..",
	".kTTwTTTTk.",
	".kTwTTTTtk.",
	".kTTTTTttk.",
	".kTTTTtttk.",
	".kTTTttttk.",
	"..kTttttk..",
	"...kkkkk...",
	"...........",
]
const FRIEND_SQUARE: PackedStringArray = [
	"...........",
	".kkkkkkkkk.",
	".kTTTTTTTk.",
	".kTwwTTTtk.",
	".kTwTTTTtk.",
	".kTTTTTttk.",
	".kTTTTtttk.",
	".kTTTttttk.",
	".kTttttttk.",
	".kkkkkkkkk.",
	"...........",
]
const FRIEND_TRIANGLE: PackedStringArray = [
	".....k.....",
	"....kTk....",
	"....kTk....",
	"...kTTtk...",
	"...kwTtk...",
	"..kTwTttk..",
	"..kTTTttk..",
	".kTTTTtttk.",
	".kTTTttttk.",
	"kkkkkkkkkkk",
	"...........",
]
const FRIEND_DIAMOND: PackedStringArray = [
	".....k.....",
	"....kTk....",
	"...kTTTk...",
	"..kTwTTtk..",
	".kTwTTTttk.",
	"kTTTTTttttk",
	".kTTTttttk.",
	"..kTttttk..",
	"...ktttk...",
	"....ktk....",
	".....k.....",
]
## Friend key -> [shape, shade, light]: the colours of map_markers.png (ui.gd).
const FRIENDS: Dictionary[String, Array] = {
	"friend_blue": [FRIEND_CIRCLE, "BLUE", "BLUE_HI"],
	"friend_red": [FRIEND_SQUARE, "RED_LO", "RED"],
	"friend_green": [FRIEND_TRIANGLE, "LEAF_LO", "LEAF_HI"],
	"friend_purple": [FRIEND_DIAMOND, "PURPLE_LO", "PURPLE"],
}
## "!" on a gold diamond: somebody has a quest.
const QUEST_OFFER: PackedStringArray = [
	".....k.....",
	"....kGk....",
	"...kGGGk...",
	"..kGGkGGk..",
	".kGGGkGGGk.",
	"kGGGGkGGGGk",
	".kGGGGGGGk.",
	"..kGGkGGk..",
	"...kGGGk...",
	"....kGk....",
	".....k.....",
]
## "?" on a cream round: a quest to hand in.
const QUEST_TURN_IN: PackedStringArray = [
	"...kkkkk...",
	"..kCCCCCk..",
	".kCCkkkCCk.",
	"kCCCCCCkCCk",
	"kCCCCCkCCCk",
	"kCCCCkCCCCk",
	"kCCCCCCCCCk",
	".kCCCkCCCk.",
	"..kCCCCCk..",
	"...kkkkk...",
	"...........",
]
## A tick on a green round, a cross on a red square: where something can be built.
const SPOT_FREE: PackedStringArray = [
	"...........",
	"...kkkkk...",
	"..kNNNNNk..",
	".kNNNNNNCk.",
	".kNNNNNCNk.",
	".kCNNNCNNk.",
	".kNCNCNNNk.",
	".kNNCNNNNk.",
	"..kNNNNNk..",
	"...kkkkk...",
	"...........",
]
const SPOT_BLOCKED: PackedStringArray = [
	"...........",
	".kkkkkkkkk.",
	".kRRRRRRRk.",
	".kRCRRRCRk.",
	".kRRCRCRRk.",
	".kRRRCRRRk.",
	".kRRCRCRRk.",
	".kRCRRRCRk.",
	".kRRRRRRRk.",
	".kkkkkkkkk.",
	"...........",
]


func build() -> void:
	var signs: Dictionary[String, Color] = legend({"k": "INK", "G": "GOLD", "C": "CREAM", "N": "GREEN_LO", "R": "RED"})
	var icons: Array[Array] = []
	for friend: String in FRIENDS:
		icons.append([friend, _cell(FRIENDS[friend][0], legend({"k": "INK", "w": "WHITE",
				"t": FRIENDS[friend][1], "T": FRIENDS[friend][2]}))])
	icons.append(["quest_offer", _cell(QUEST_OFFER, signs)])
	icons.append(["quest_turn_in", _cell(QUEST_TURN_IN, signs)])
	icons.append(["spot_free", _cell(SPOT_FREE, signs)])
	icons.append(["spot_blocked", _cell(SPOT_BLOCKED, signs)])
	var frames: Array[Canvas] = []
	var coords: Dictionary = {}
	for i: int in icons.size():
		frames.append(icons[i][1])
		coords[icons[i][0]] = [i, 0]
	add_png("ui/shape_markers.png", strip(frames), {
		"purpose": "colour-blind markers (%d, %dx%d): co-op players as circle, square, triangle, diamond; quest offer / turn in; build spot free / blocked; see shape_markers.json"
				% [frames.size(), CELL, CELL],
		"cell": [CELL, CELL], "columns": frames.size(),
	})
	add_json("ui/shape_markers.json", {
		"image": "ui/shape_markers.png",
		"tile_size": CELL,
		"columns": frames.size(),
		"coords": "atlas coords in cells: [column, row]",
		"icons": coords,
	}, "colour-blind marker keys -> atlas coords")


func _cell(rows: PackedStringArray, colors: Dictionary[String, Color]) -> Canvas:
	var cv: Canvas = canvas(CELL, CELL)
	cv.stamp(rows, 0, 0, colors)
	return cv

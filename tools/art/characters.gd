extends "res://tools/art/art_module.gd"
## Humanoid sheets (chars/): player (and its co-op copies player_red, player_green and
## player_purple, which differ only in the tunic), hermit, smith, farmer, trader,
## skeleton, goblin, and the snow's Ranger and frost archer, in
## the Pat World "Big head" style (docs/SPEC.md 9.2): about 17 px tall in the 16x24 cell,
## a head of 11 rows (hair cap, big 2x2 eyes with a WHITE highlight, BLUSH cheeks, small
## mouth) over a body of 6 rows, 1 px INK outline, lit from the top-left.
## Cell 16x24, rows = down, left, right, up (right is the mirrored left row). Columns:
## idle 2, walk 4, then attack 3 + hurt 1 (fighters) or talk 2 (NPCs).
##
## Frames are composed from ASCII templates in "art" coordinates: a 14x17 box whose
## top-left is cell pixel (ART_X, ART_Y), so art row 16 (the bottom outline) is the
## cell's last row and the art is centred on the anchor (8, 23). Templates hold fills
## only: 'o' and '.' are transparent ('o' marks where the outline will go). The INK
## outline is added last (4-neighbour, plus square corners under the feet), which
## reproduces the approved player frame exactly (_check_approved()).
##
## Parts, back to front: back layer (backpack, weapons held behind), legs (art rows
## 14-15), torso (rows 11-13, a 4th row covers the top of the legs), arms, head (rows 0-10,
## hats reach above row 0) with its chest part (beards), near arm (side view), weapon.
## Pose offsets: the body (torso, arms, head) moves by (dx, dy); dy = -1 lifts it and
## the legs grow a row; the head alone can sink a row (idle breath).
##
## Template letters (colours per character in _specs()):
##   H h d   hair / hood / hat: light, mid, dark     s S   skin: mid, shade
##   e       INK detail (eyes, sockets, nostrils)    w     eye highlight (WHITE)
##   P       BLUSH     m  mouth                      n     open mouth below the lip
##   t T     torso shade, torso light (also sleeves) b     belt / sash
##   A a     apron / overalls / strap light, shade   g     button, buckle, clasp
##   W V     beard light, shade                      R r   headband / hat band
##   p q f   legs light, shade, boots                k     bone light, extra light
##   Y y Z   hat mid, shade, light                   C     fringe under a hood

const CELL: Vector2i = Vector2i(16, 24)
const DOWN: int = 0
const LEFT: int = 1
const RIGHT: int = 2
const UP: int = 3
## Top-left of the 14x17 art box in the cell.
const ART_X: int = 1
const ART_Y: int = 7
const ART_W: int = 14
## Art rows: first torso row, first leg row, boot row.
const TORSO_ROW: int = 11
const LEG_ROW: int = 14
const BOOT_ROW: int = 15

## The approved down-facing idle frame of the player (docs/SPEC.md 9.2), outline included.
const APPROVED: PackedStringArray = [
	"....oooooo....",
	"..ooHHHHHHoo..",
	".oHHHHHHHHHHo.",
	".oHhhhhhhhhHo.",
	"ohhhhhhhhhhhho",
	"ohssssssssssho",
	"osswesssswesso",
	"osseesssseesso",
	"osPssssssssPso",
	".oSsssmmsssSo.",
	"..oSSSSSSSSo..",
	"..otTTTTTTto..",
	".ostTTTTTTtso.",
	".oSbbbbbbbbSo.",
	"..opppoopppo..",
	"..offo..offo..",
	"..oooo..oooo..",
]

## Tunic colours of the co-op players' sheets (task 27b): sheet id -> [shade, light]
## (template letters t and T). Everything else is the player sheet's.
const TUNICS: Dictionary[String, Array] = {
	"player_red": ["RED_LO", "RED"],
	"player_green": ["LEAF_LO", "LEAF_HI"],
	"player_purple": ["PURPLE_LO", "PURPLE"],
}

## The player's first frame (down idle), kept for _check_approved().
var _player_down_idle: Canvas = null


func build() -> void:
	for spec: Dictionary in _specs():
		_sheet(spec)
	for id: String in TUNICS:
		_sheet(_tunic_spec(id))
	_check_approved()


## The player's spec with the tunic colours of `id`.
func _tunic_spec(id: String) -> Dictionary:
	var spec: Dictionary = _specs()[0].duplicate(true)
	spec["id"] = id
	spec["head"] = "player"
	spec["purpose"] = "co-op player character (%s tunic); the rest is chars/player.png" % id.trim_prefix("player_")
	spec["colors"]["t"] = TUNICS[id][0]
	spec["colors"]["T"] = TUNICS[id][1]
	return spec


# --- Character specs ---------------------------------------------------------------

func _specs() -> Array[Dictionary]:
	return [
		{
			"id": "player", "kind": "fighter", "torso": "tunic", "legs": "pants",
			"purpose": "player character",
			"colors": {"H": "WOOD_HI", "h": "WOOD", "d": "WOOD_LO", "s": "SKIN", "S": "SKIN_LO",
				"t": "BLUE", "T": "BLUE_HI", "b": "WOOD_LO", "p": "PURPLE_LO", "q": "PURPLE_LO", "f": "WOOD_LO"},
		},
		{
			"id": "hermit", "kind": "npc", "torso": "hermit", "legs": "robe",
			"purpose": "Hermit NPC (forest cabin, main quest giver)",
			"colors": {"H": "PINE_HI", "h": "PINE", "d": "PINE_LO", "s": "SKIN", "S": "SKIN_LO",
				"W": "WHITE", "V": "PARCHMENT", "m": "PARCHMENT",
				"t": "WOOD_LO", "T": "WOOD", "b": "TAN", "p": "WOOD", "q": "WOOD_LO", "f": "UMBER"},
		},
		{
			"id": "smith", "kind": "npc", "torso": "smith", "legs": "pants",
			"purpose": "Smith NPC (camp in the rocky hills)",
			"colors": {"H": "WOOD_LO", "h": "UMBER", "d": "UMBER", "s": "SKIN", "S": "SKIN_LO",
				"R": "RED", "r": "RED_LO", "W": "WOOD_LO", "V": "UMBER",
				"t": "STONE", "T": "STONE_HI", "b": "UMBER", "A": "WOOD", "a": "WOOD_LO", "g": "GOLD",
				"p": "PURPLE_LO", "q": "PURPLE_LO", "f": "UMBER"},
		},
		{
			"id": "farmer", "kind": "npc", "torso": "farmer", "legs": "pants",
			"purpose": "Farmer NPC (homestead on the far grassland)",
			"colors": {"H": "ORANGE", "h": "AMBER_LO", "d": "WOOD_LO", "s": "SKIN", "S": "SKIN_LO",
				"Y": "GOLD", "y": "AMBER", "Z": "SAND_HI", "R": "RED", "r": "RED_LO",
				"t": "RED_LO", "T": "RED", "A": "BLUE", "a": "WATER_DEEP", "g": "GOLD", "b": "WATER_DEEP",
				"p": "BLUE", "q": "WATER_DEEP", "f": "WOOD_LO"},
		},
		{
			"id": "trader", "kind": "npc", "torso": "trader", "legs": "robe", "pack": true,
			"purpose": "Wandering Trader NPC (appears near the bed about 1 day in 5)",
			"colors": {"H": "STONE_HI", "h": "STONE", "d": "STONE_LO", "s": "SKIN", "S": "SKIN_LO",
				"Y": "PURPLE", "y": "PURPLE_LO", "Z": "PINK", "R": "GOLD", "r": "AMBER", "W": "STONE_HI", "V": "STONE",
				"t": "PURPLE_LO", "T": "PURPLE", "b": "GOLD", "a": "WOOD_LO", "g": "GOLD",
				"p": "PURPLE", "q": "PURPLE_LO", "f": "UMBER"},
		},
		{
			"id": "skeleton", "kind": "fighter", "torso": "ribs", "legs": "bones", "weapon": "sword",
			"purpose": "skeleton enemy (appears at night)",
			"colors": {"k": "CREAM", "s": "PARCHMENT", "S": "TAN", "w": "RED", "m": "INK",
				"t": "PARCHMENT", "T": "CREAM", "b": "TAN", "p": "PARCHMENT", "q": "TAN", "f": "PARCHMENT"},
		},
		{
			"id": "goblin", "kind": "fighter", "torso": "goblin", "legs": "pants", "weapon": "spear",
			"purpose": "goblin enemy (throws spears)",
			"colors": {"k": "LIME", "s": "OLIVE", "S": "LEAF", "m": "INK", "W": "CREAM",
				"t": "OLIVE", "T": "OLIVE", "A": "WOOD", "a": "WOOD_LO", "b": "WOOD_LO", "g": "RED",
				"p": "OLIVE", "q": "LEAF", "f": "LEAF_LO"},
		},
		{
			"id": "ranger", "kind": "npc", "torso": "cloak", "legs": "robe", "quiver": true,
			"purpose": "Ranger NPC (lone cabin in the snow): green-grey hooded cloak, fur trim, red scarf, quiver",
			"colors": {"H": "CLOAK_HI", "h": "CLOAK", "d": "CLOAK_LO", "s": "SKIN", "S": "SKIN_LO",
				"W": "CREAM", "V": "TAN", "C": "WOOD_LO", "R": "RED", "r": "RED_LO",
				"t": "CLOAK_LO", "T": "WOOD_LO", "a": "CLOAK_LO", "b": "UMBER",
				"p": "CLOAK", "q": "CLOAK_LO", "f": "UMBER"},
		},
		{
			"id": "frost_archer", "kind": "fighter", "torso": "archer", "legs": "bones", "weapon": "bow", "quiver": true,
			"purpose": "frost archer enemy of the snow (night, shoots arrows, keeps its distance)",
			"colors": {"H": "BLUE_HI", "h": "BLUE", "d": "WATER_DEEP", "k": "WHITE", "s": "SNOW", "S": "SNOW_LO",
				"w": "SKY", "m": "INK", "t": "WATER_DEEP", "T": "BLUE", "a": "WOOD", "b": "SKY",
				"p": "SNOW", "q": "SNOW_LO", "f": "SNOW"},
		},
		{
			"id": "alchemist", "kind": "npc", "torso": "alchemist", "legs": "robe",
			"purpose": "Alchemist NPC (tower at the edge of the Ember Wastes): wild pink hair, goggles, lab coat with flasks on the belt",
			"colors": {"H": "BLUSH", "h": "PINK", "d": "PINK_LO", "s": "SKIN", "S": "SKIN_LO",
				"G": "GOLD", "L": "GREEN_HI", "l": "GREEN_LO", "u": "UMBER",
				"t": "TAN", "T": "CREAM", "a": "PINE", "b": "WOOD_LO", "g": "GREEN", "r": "STAR",
				"p": "CREAM", "q": "TAN", "f": "UMBER"},
		},
		{
			"id": "fisher", "kind": "npc", "torso": "fisher", "legs": "pants",
			"purpose": "Fisher NPC (hut on a beach): knitted cap with a bobble, white beard, yellow raincoat, striped shirt",
			"colors": {"H": "BLUE_HI", "h": "BLUE", "d": "WATER_DEEP", "s": "DIRT_HI", "S": "DIRT",
				"C": "CREAM", "c": "RED", "W": "WHITE", "V": "STONE_HI",
				"t": "AMBER", "T": "GOLD", "A": "WHITE", "a": "BLUE", "b": "AMBER",
				"p": "WATER_DEEP", "q": "WATER_DEEP", "f": "UMBER"},
		},
	]


# --- Heads -------------------------------------------------------------------------

## Head of `id` seen from `view` ("down", "side" = facing left, "up"): {"top": art row of
## the first template row, "rows": template}. The chest part (beards) is part of the
## template: rows below art row 10.
func _head(id: String, view: String) -> Dictionary:
	match id:
		"player":
			match view:
				"down":
					return {"top": 0, "rows": APPROVED.slice(0, 11)}
				"side":
					return {"top": 0, "rows": [
						"....oooooo....",
						"..ooHHHHHHoo..",
						".oHHHHHHHHHHo.",
						".oHhhhhhhhhHo.",
						"ohhhhhhhhhhhho",
						"ohsssssshhhhdo",
						"osswessShhhhdo",
						"ssseessShhhhdo",
						"osssPssSShhhdo",
						".omsssSSSShdo.",
						"..oSSSSSSSSo..",
					]}
			return {"top": 0, "rows": [
				"....oooooo....",
				"..ooHHHHHHoo..",
				".oHHHHHHHHHHo.",
				".oHhhhhhhhhHo.",
				"ohhhhhhhhhhhho",
				"ohhhhhhhhhhhdo",
				"oShhhhhhhhhdSo",
				"oShhhhhhhhhdSo",
				"oShhhhhhhhhdSo",
				".oSdhhdhhdhSo.",
				"..oSSSSSSSSo..",
			]}
		"hermit":
			match view:
				"down":
					return {"top": -1, "rows": [
						"......oo......",
						"....ooHhoo....",
						"..ooHHHhhhoo..",
						".oHHHHhhhhhho.",
						".oHhhhhhhhhho.",
						"ohhddddddddhho",
						"ohdssssssssdho",
						"ohdswesswesdho",
						"ohdseesseesdho",
						"ohdPWWWWWWPdho",
						".ohWWWWWWWWho.",
						"..ohWWWWWWho..",
						"....oWWWWo....",
						".....oVVo.....",
					]}
				"side":
					return {"top": -1, "rows": [
						"..........oo..",
						"......ooooHho.",
						"..ooHHHHHHhho.",
						".oHHHHHhhhhhho",
						".oHhhhhhhhhhho",
						"ohddddddhhhhho",
						"osssssssdhhhho",
						"oswessssdhhhho",
						"oseessssdhhhho",
						"oWWWPsssdhhhdo",
						".oWWWWWsdhhdo.",
						"..oWWWWWdhdo..",
						"..oWWWVo......",
						"...oVVo.......",
					]}
			return {"top": -1, "rows": [
				"......oo......",
				"....ooHhoo....",
				"..ooHHHhhhoo..",
				".oHHHHhhhhhho.",
				".oHhhhhhhhhho.",
				"ohhhhhhhhhhhho",
				"ohhhhhhhhhhhdo",
				"ohhhhhhhhhhhdo",
				"ohhhhhhhhhhhdo",
				"ohhhhhhhhhhddo",
				".ohhhhhhhhddo.",
				"..ohhhhhhddo..",
			]}
		"alchemist":
			match view:
				"down":
					return {"top": -2, "rows": [
						"...o...oo..o..",
						"..oHo.oHhooHo.",
						".oHHoHHhhoHho.",
						"oHHHHHHhhhhhho",
						"oHGGGHhhhGGGho",
						"oGLLlGGGGLLlGo",
						"ohGGGssssGGGdo",
						"ohssssssssssdo",
						"oHswesssswesdo",
						"ohseesssseesdo",
						"ohhPssssssPhdo",
						".ohssSmmSssdo.",
						"..oSSSSSSSSo..",
					]}
				"side":
					return {"top": -2, "rows": [
						"......oo..oo..",
						"...oooHhooHho.",
						"..oHHHHHhhhho.",
						".oHHHHHhhhhhdo",
						".oGGGHhhhhhhdo",
						"oGLLlGuuuuuudo",
						".oGGGhhhhhhhdo",
						"osssssshhhhhdo",
						"osswessShhhhdo",
						"ssseessShhhhdo",
						"osssPssSShhddo",
						".omsssSSShddo.",
						"..oSSSSSSSSo..",
					]}
			return {"top": -2, "rows": [
				"..o..oo...o...",
				".oHooHhoooHo..",
				".oHHoHHhhoHho.",
				"oHHHHHHhhhhhho",
				"oHHHhhhhhhhhdo",
				"ouuuuuuuuuuuuo",
				"oHhhhhhhhhhhdo",
				"ohhhhhhhhhhhdo",
				"ohhhhhhhhhhhdo",
				"ohhhhhhhhhhddo",
				".ohhhdhhdhhdo.",
				".oSdhhdhhdhSo.",
				"..oSSSSSSSSo..",
			]}
		"fisher":
			match view:
				"down":
					return {"top": -2, "rows": [
						"......oo......",
						".....oWWo.....",
						"...ooHHHHoo...",
						"..oHHHHhhhho..",
						".oHhhhhhhhhdo.",
						".oCcCcCcCcCco.",
						".ocCcCcCcCcCo.",
						"osssssssssssso",
						"osswesssswesso",
						"osseesssseesso",
						"oVsPssssssPsVo",
						".oVWWWmmWWWVo.",
						"..oVWWWWWWVo..",
						"....oVWWVo....",
					]}
				"side":
					return {"top": -2, "rows": [
						"........oo....",
						".......oWWo...",
						"....oooHHoo...",
						"..ooHHHHhhho..",
						".oHHhhhhhhhdo.",
						".oCcCcCcCcCco.",
						".ocCcCcCcCcCo.",
						"osssssSVVVVVo.",
						"osswessSVVVVo.",
						"ssseessSVVVVo.",
						"osssPssSVVVVo.",
						".omWWWWWWVVo..",
						"..oWWWWWVVo...",
						"...ooVVVoo....",
					]}
			return {"top": -2, "rows": [
				"......oo......",
				".....oWWo.....",
				"...ooHHHHoo...",
				"..oHHHHhhhho..",
				".oHhhhhhhhhdo.",
				".oCcCcCcCcCco.",
				".ocCcCcCcCcCo.",
				"oSVVVVVVVVVVSo",
				"oSVVVVVVVVVVSo",
				"oSVVVVVVVVVVSo",
				".oVVVVVVVVVVo.",
				".oSVVSVVSVVSo.",
				"..oSSSSSSSSo..",
			]}
		"smith":
			match view:
				"down":
					return {"top": 0, "rows": [
						"....oooooo....",
						"..ooHHHHHHoo..",
						".oHhhhhhhhhho.",
						".oRRRRRRRRRro.",
						"ohssssssssssho",
						"ohssssssssssho",
						"osswesssswesso",
						"osseesssseesso",
						"oWsPssssssPsVo",
						".oWVVsmmsVVVo.",
						"..oWVVVVVVVo..",
						"....oVVVVo....",
					]}
				"side":
					return {"top": 0, "rows": [
						"....oooooo....",
						"..ooHHHHHHoo..",
						".oHhhhhhhhhho.",
						".oRRRRRRRRRRro",
						"osssssssshhhrr",
						"ossssssShhhhro",
						"osswessShhhhdo",
						"ssseessShhhhdo",
						"osssPVVVVhhhdo",
						".omVVVVVVVhdo.",
						"..oWVVVVVVVo..",
						"..oWVVVo......",
					]}
			return {"top": 0, "rows": [
				"....oooooo....",
				"..ooHHHHHHoo..",
				".oHhhhhhhhhho.",
				".oRRRRRRRRRRo.",
				"ohhhhhhRrhhhho",
				"ohhhhhRrrRhhdo",
				"oShhhhhhhhhhSo",
				"oShhhhhhhhhdSo",
				"oVShhhhhhhhSVo",
				".oVSSSSSSSSVo.",
				"..oSSSSSSSSo..",
			]}
		"farmer":
			match view:
				"down":
					return {"top": -2, "rows": [
						"....oooooo....",
						"...oZYYYYyo...",
						"...oYYYYYyo...",
						"..oRRRRRRRro..",
						"YYYYYYYYYYYYYy",
						"ohhhhhhhhhhhho",
						"ohHhhhhhhhhhho",
						"ohssssssssssho",
						"osswesssswesso",
						"osseesssseesso",
						"osPssssssssPso",
						".oSsssmmsssSo.",
						"..oSSSSSSSSo..",
					]}
				"side":
					return {"top": -2, "rows": [
						"....oooooo....",
						"...oZYYYYyo...",
						"...oYYYYYyo...",
						"..oRRRRRRRro..",
						"YYYYYYYYYYYYYy",
						"ohhhhhhhhhhhho",
						"ohHhhhhhhhhhdo",
						"ohsssssshhhhdo",
						"osswessShhhhdo",
						"ssseessShhhhdo",
						"osssPssSShhhdo",
						".omsssSSSShdo.",
						"..oSSSSSSSSo..",
					]}
			return {"top": -2, "rows": [
				"....oooooo....",
				"...oZYYYYyo...",
				"...oYYYYYyo...",
				"..oRRRRRRRro..",
				"YYYYYYYYYYYYYy",
				"ohhhhhhhhhhhho",
				"ohhhhhhhhhhhdo",
				"ohhhhhhhhhhhdo",
				"oShhhhhhhhhdSo",
				"oShhhhhhhhhdSo",
				"oShhhhhhhhhdSo",
				".oSdhhdhhdhSo.",
				"..oSSSSSSSSo..",
			]}
		"trader":
			match view:
				"down":
					return {"top": -3, "rows": [
						".........oo...",
						"........oYyo..",
						".......oYYyo..",
						"....ooYYYYyo..",
						"..ooYYYYYYyyo.",
						".oZYYYYYYYYyo.",
						".oRRRRRRRRRro.",
						"yyyyyyyyyyyyyy",
						"ohssssssssssho",
						"osswesssswesso",
						"osseesssseesso",
						"osPssWWWWssPso",
						".oSsWsmmsWsSo.",
						"..oSSSSSSSSo..",
					]}
				"side":
					return {"top": -3, "rows": [
						"..............",
						"..........oo..",
						".........oYyo.",
						"....ooooYYYyo.",
						"..ooYYYYYYYyo.",
						".oZYYYYYYYYyo.",
						".oRRRRRRRRRro.",
						"yyyyyyyyyyyyyy",
						"ohsssssshhhhdo",
						"osswessShhhhdo",
						"ssseessShhhhdo",
						"oWWWPssSShhhdo",
						".omWssSSSShdo.",
						"..oSSSSSSSSo..",
					]}
			return {"top": -3, "rows": [
				".........oo...",
				"........oYyo..",
				".......oYYyo..",
				"....ooYYYYyo..",
				"..ooYYYYYYyyo.",
				".oZYYYYYYYYyo.",
				".oRRRRRRRRRro.",
				"yyyyyyyyyyyyyy",
				"ohhhhhhhhhhhho",
				"oShhhhhhhhhhSo",
				"oShhhhhhhhhdSo",
				"oShhhhhhhhhdSo",
				".oShhhhhhhdSo.",
				"..oSSSSSSSSo..",
			]}
		"skeleton":
			match view:
				"down":
					return {"top": 0, "rows": [
						"....oooooo....",
						"..ookkkkkkoo..",
						".okkkkkkkssSo.",
						".okksssssssSo.",
						"okssssssssssSo",
						"ossSSssssSSsSo",
						"osswesssswesSo",
						"osseesssseesSo",
						"ossssseessssSo",
						".oSkekekeksSo.",
						"..oSSSSSSSSo..",
					]}
				"side":
					return {"top": 0, "rows": [
						"....oooooo....",
						"..ookkkkkkoo..",
						".okkkkkkkssSo.",
						".okksssssssSo.",
						"okssssssssssSo",
						"osSSsssssssSSo",
						"oswesssssssSSo",
						"oseessssSsssSo",
						"oessssssSSssSo",
						".okekekssSSSo.",
						"..oSSSSSSSSo..",
					]}
			return {"top": 0, "rows": [
				"....oooooo....",
				"..ookkkkkkoo..",
				".okkkkkkkssSo.",
				".okksssssssSo.",
				"oksssssssessSo",
				"ossssssssesSSo",
				"osssssssesssSo",
				"osssssssssssSo",
				"oSssssssssssSo",
				".oSSssssssSSo.",
				"..oSSSSSSSSo..",
			]}
		"goblin":
			match view:
				"down":
					return {"top": 0, "rows": [
						"..............",
						".....kkss.....",
						"...kksssssS...",
						"k.kssssssssS.s",
						"kPkssssssssSPs",
						"..sSesssseSs..",
						"..swesssswes..",
						"..seesssseeS..",
						"..ssssSSssSS..",
						"...SmWmmWmS...",
						"....SSSSSS....",
					]}
				"side":
					return {"top": 0, "rows": [
						"..............",
						"....kkss......",
						"..kksssssS...s",
						".kssssssssS.Ps",
						".sssssssssSPs.",
						".sSesssssSSs..",
						".swesssssSS...",
						"sseesssssSS...",
						"SssssssssS....",
						".mWmssssSS....",
						"..SSSSSSS.....",
					]}
			return {"top": 0, "rows": [
				"..............",
				".....kkss.....",
				"...kksssssS...",
				"k.kssssssssS.s",
				"kPkssssssssSPs",
				"..ssssssssSs..",
				"..ssssssssSS..",
				"..ssssssssSS..",
				"..SsssssssSS..",
				"...SSssssSS...",
				"....SSSSSS....",
			]}
		"ranger":
			match view:
				"down":
					return {"top": 0, "rows": [
						"....oooooo....",
						"..ooHHHHHHoo..",
						".oHHHhhhhhhho.",
						".oHhWWWWWWhdo.",
						"oHhWCCCCCCWhdo",
						"ohWCCssCssCWdo",
						"ohWswesswesWdo",
						"ohWseesseesWdo",
						"ohWPssssssPWdo",
						".ohWssmmssWdo.",
						"..oRRRRRRRRo..",
						"...rRRRRRRr...",
						"....rrrRRr....",
						".......RRr....",
					]}
				"side":
					return {"top": 0, "rows": [
						"....oooooo....",
						"..ooHHHHHHoo..",
						".oWHHHhhhhhho.",
						".oWWWhhhhhhhho",
						"oCCCCWWhhhhhdo",
						"osssCCWhhhhhdo",
						"oswesssWhhhhdo",
						"oseesssWhhhhdo",
						"osssPssWhhhddo",
						".omsssWWhhddo.",
						"..oRRRRRRRRRRr",
						"...rRRRRrrrRRr",
						"............rr",
					]}
			return {"top": 0, "rows": [
				"....oooooo....",
				"..ooHHHHHHoo..",
				".oHHHhhhhhhho.",
				".oHhhhhhhhhdo.",
				"oHhhhhhhhhhhdo",
				"ohhhhhhhhhhhdo",
				"ohhhhhhhhhhhdo",
				"ohhhhhhhhhhddo",
				"ohhhhhhhhhhddo",
				".ohhhhhhhhddo.",
				"..oRRRRRRRro..",
				"...rrRRRrrr...",
				"....RRr.......",
				"....rRr.......",
			]}
		"frost_archer":
			match view:
				"down":
					return {"top": -1, "rows": [
						"......oo......",
						"....ooHHoo....",
						"..ooHHHhhhoo..",
						".oHHHHhhhhhho.",
						".oHhhhhhhhhdo.",
						"ohhddddddddhdo",
						"ohdkkkkksssddo",
						"ohdkwesswesddo",
						"ohdkeesseeSddo",
						"ohdsssSSssSddo",
						".ohSkekekeSdo.",
						"..ohSSSSSSdo..",
					]}
				"side":
					return {"top": -1, "rows": [
						"..........oo..",
						"......ooooHho.",
						"..ooHHHHHHhho.",
						".oHHHHHhhhhhdo",
						".oHhhhhhhhhhdo",
						"ohddddddhhhhdo",
						"okkkssssdhhhdo",
						"oswessssdhhhdo",
						"oseesssSdhhhdo",
						"oesssSSSdhhddo",
						".okekekSdhddo.",
						"..oSSSSSdddo..",
					]}
			return {"top": -1, "rows": [
				"......oo......",
				"....ooHHoo....",
				"..ooHHHhhhoo..",
				".oHHHHhhhhhho.",
				".oHhhhhhhhhdo.",
				"ohhhhhhhhhhhdo",
				"ohhhhhhhhhhhdo",
				"ohhhhhhhhhhhdo",
				"ohhhhhhhhhhddo",
				"ohhhhhhhhhhddo",
				".ohhhhhhhhddo.",
				"..ohhhhhhddo..",
			]}
	errors.append("no head for " + id)
	return {"top": 0, "rows": []}


## Expression on a head template: "hurt" squints the eyes into > < (every 2x2 eye whose
## top-left is 'w'); "open" opens the mouth ('m' -> INK, the face pixel below -> 'n').
func _expression(rows: PackedStringArray, view: String, eyes: String, mouth: String) -> PackedStringArray:
	var g: Array[PackedStringArray] = []
	for r: String in rows:
		g.append(PackedStringArray(r.split("")))
	if eyes == "hurt":
		var found: Array[Vector2i] = []
		for y: int in g.size():
			for x: int in g[y].size():
				if g[y][x] == "w":
					found.append(Vector2i(x, y))
		for eye: Vector2i in found:
			for oy: int in 2:
				for ox: int in 2:
					_set_cell(g, eye.x + ox, eye.y + oy, "s")
			# '>' on the left eye of a front face, '<' otherwise (side faces look left).
			var point_right: bool = view != "side" and eye.x < ART_W / 2
			var tip: int = eye.x + 1 if point_right else eye.x
			var back: int = eye.x if point_right else eye.x + 1
			_set_cell(g, back, eye.y, "e")
			_set_cell(g, tip, eye.y + 1, "e")
			_set_cell(g, back, eye.y + 2, "e")
	if mouth == "open":
		var lips: Array[Vector2i] = []
		for y2: int in g.size():
			for x2: int in g[y2].size():
				if g[y2][x2] == "m":
					lips.append(Vector2i(x2, y2))
		for lip: Vector2i in lips:
			_set_cell(g, lip.x, lip.y, "e")
			if lip.y + 1 < g.size() and g[lip.y + 1][lip.x] in ["s", "S"]:
				_set_cell(g, lip.x, lip.y + 1, "n")
	var out: PackedStringArray = []
	for row: PackedStringArray in g:
		out.append("".join(row))
	return out


func _set_cell(g: Array[PackedStringArray], x: int, y: int, ch: String) -> void:
	if y >= 0 and y < g.size() and x >= 0 and x < g[y].size():
		g[y][x] = ch


# --- Torsos and legs ---------------------------------------------------------------

## Torso template (art rows 11-13, an optional 4th row covers the top of the legs).
func _torso(style: String, view: String) -> PackedStringArray:
	match style:
		"tunic":
			if view == "side":
				return ["...otTTTTto...", "...otTTTTto...", "...obbbbbbo..."]
			return ["..otTTTTTTto..", "..otTTTTTTto..", "..obbbbbbbbo.."]
		"hermit":
			match view:
				"down":
					return ["..ohhTTTThho..", "..otTTTTTTto..", "..obbbbbbbbo.."]
				"side":
					return ["...oTTThhho...", "...otTTTTto...", "...obbbbbbo..."]
			return ["..ohhhhhhhho..", "..ohhhhhhhdo..", "..obbbbbbbbo.."]
		"smith":
			match view:
				"down":
					return ["..otaAAAAato..", "..otAAgAAAto..", "..obAAAAAAbo..", "....aAAAAa...."]
				"side":
					return ["...oAtTTTto...", "...oAtTTTto...", "...oAbbbbbo...", "...oAa........"]
			return ["..otTaTTaTto..", "..otTTaaTTto..", "..obbbbbbbbo.."]
		"farmer":
			match view:
				"down":
					return ["..otaTTTTato..", "..otAgAAgAto..", "..oAAAAAAAAo.."]
				"side":
					return ["...oATTaTto...", "...oAAAAato...", "...oAAAAAAo..."]
			return ["..otTaTTaTto..", "..otTTaaTTto..", "..oAAAAAAAAo.."]
		"trader":
			match view:
				"down":
					return ["..otaTTTTato..", "..otaTTgTato..", "..obbbbbbbbo.."]
				"side":
					return ["...otTaTTto...", "...otTaTTto...", "...obbbbbbo..."]
			return ["..otTTTTTTto..", "..otTTTTTTto..", "..obbbbbbbbo.."]
		"alchemist":
			match view:
				"down":
					return ["..otTaaaaTto..", "..otTTaaTTto..", "..obbgbbrbbo.."]
				"side":
					return ["...otTTTTto...", "...otTTTTto...", "...obgbbbbo..."]
			return ["..otTTTTTTto..", "..otTTTTTTto..", "..obbbbbbbbo.."]
		"fisher":
			match view:
				"down":
					return ["..otTAAAATto..", "..otTaaaaTto..", "..otTAAAATto.."]
				"side":
					return ["...otTTTTto...", "...otTTTTto...", "...otttttto..."]
			return ["..otTTTTTTto..", "..otTTTTTTto..", "..otttttttto.."]
		"ribs":
			match view:
				"down":
					return ["...okTTTTso...", "...oTeTTeTo...", "....oSTTSo...."]
				"side":
					return ["....okTTso....", "....oTeTo.....", "....oSTSo....."]
			return ["...okTTTTso...", "...oTeTTeTo...", "....oSTTSo...."]
		"goblin":
			match view:
				"down":
					return ["...oksssSo....", "...osssSSo....", "...oaAAAAao...", ".....AAa......"]
				"side":
					return ["....oksSo.....", "....osSSo.....", "....oaAAo.....", ".....Aa......."]
			return ["...oksssSo....", "...osssSSo....", "...oaAAAAao...", "...aAAAAAa...."]
		"cloak":
			match view:
				"down":
					return ["..ohhaTTahho..", ".oHhhaTTahhdo.", ".ohhhabbahhdo."]
				"side":
					return ["..ohhhhhhhho..", "..oHhhhhhhhdo.", "..ohhhhhhhhdo."]
			return ["..ohhhhhhhho..", ".oHhhhhhhhhdo.", ".ohhhhhhhhhdo."]
		"archer":
			match view:
				"down":
					return ["..otaTTTTTto..", "..otTaTTTTto..", "...obbbbbbo..."]
				"side":
					return ["...otTTTTto...", "...otTTTTto...", "....obbbbo...."]
			return ["..otTTTTTTto..", "..otTTTTTTto..", "...obbbbbbo..."]
	errors.append("no torso " + style)
	return []


## Leg rows (art rows 14-15) of `style` for `view` and `pose`, plus the "hip" row that
## fills the extra leg row when the body is lifted.
func _leg_rows(style: String, view: String, pose: String) -> PackedStringArray:
	var side: bool = view == "side"
	match style:
		"pants":
			if side:
				match pose:
					"stride":
						return ["....pp..pp....", "...fff..ff....", ".....pppp....."]
				return [".....pppp.....", "....fffff.....", ".....pppp....."]
			match pose:
				"lift_l":
					return ["...ff...ppp...", ".........ff...", "...pppppppp..."]
				"lift_r":
					return ["...ppp...ff...", "...ff.........", "...pppppppp..."]
			return ["...ppp..ppp...", "...ff....ff...", "...pppppppp..."]
		"robe":
			if side:
				match pose:
					"stride":
						return ["..pppppppq....", "..ff....ff....", "...ppppppq...."]
				return ["...ppppppq....", "...fff........", "...ppppppq...."]
			match pose:
				"lift_l":
					return ["...ppppppppq..", ".........ff...", "...ppppppppq.."]
				"lift_r":
					return ["..ppppppppq...", "...ff.........", "...ppppppppq.."]
			return ["..pppppppppq..", "...ff....ff...", "...ppppppppq.."]
		"bones":
			if side:
				match pose:
					"stride":
						return ["....p....p....", "...ff....ff...", ".....p..p....."]
				return [".....p..p.....", "....ff.ff.....", ".....p..p....."]
			match pose:
				"lift_l":
					return ["...ff....p....", ".........ff...", "....p....p...."]
				"lift_r":
					return ["....p....ff...", "...ff.........", "....p....p...."]
			return ["....p....p....", "...ff....ff...", "....p....p...."]
	errors.append("no legs " + style)
	return ["", "", ""]


func _legs(cv: Canvas, lg: Dictionary[String, Color], style: String, view: String, pose: String, dy: int) -> void:
	var rows: PackedStringArray = _leg_rows(style, view, pose)
	_stamp_art(cv, PackedStringArray([rows[0], rows[1]]), 0, LEG_ROW, lg)
	for k: int in range(-dy):
		_stamp_art(cv, PackedStringArray([rows[2]]), 0, LEG_ROW - 1 - k, lg)


# --- Poses and arms ----------------------------------------------------------------

## Pose of one frame: body offset (dx, dy), head offset, legs, arms, eyes, mouth and
## weapon state.
func _pose(view: String, action: String, f: int) -> Dictionary:
	var p: Dictionary = {
		"dx": 0, "dy": 0, "head_dx": 0, "head_dy": 0, "legs": "stand",
		"arm_l": "rest", "arm_r": "rest", "eyes": "open", "mouth": "closed", "weapon": "hold",
	}
	var side: bool = view == "side"
	match action:
		"idle":
			# Breath: the head sinks a row.
			p["head_dy"] = f % 2
		"walk":
			if f % 2 == 1:
				# Passing: both feet down, the body bobs up a row.
				p["dy"] = -1
			elif side:
				p["legs"] = "stride"
				p["arm_r"] = "fwd" if f == 0 else "back"
			else:
				p["legs"] = "lift_r" if f == 0 else "lift_l"
		"attack":
			p["arm_r"] = ["windup", "strike", "low"][f]
			p["weapon"] = ["windup", "strike", "recover"][f]
			if side:
				p["dx"] = [1, -1, 0][f]
				p["legs"] = "stride" if f < 2 else "stand"
		"hurt":
			p["dy"] = -1
			p["dx"] = 1 if side else 0
			p["arm_l"] = "flail"
			p["arm_r"] = "flail"
			p["eyes"] = "hurt"
			p["mouth"] = "open"
		"talk":
			p["mouth"] = "open" if f == 0 else "closed"
			p["arm_r"] = "gesture" if f == 0 else "rest"
	if side:
		# The side view shows only the near arm.
		p["arm_l"] = "hidden"
	return p


## Arm pixels [x, y, role letter] in art coordinates. Front views: the right-hand arm on
## screen (x >= 7); `right` false mirrors it. Side view (facing left): the near arm.
func _arm(view: String, pose: String, right: bool) -> Array[Array]:
	if pose == "hidden":
		return []
	var px: Array[Array] = []
	if view == "side":
		match pose:
			"fwd":
				px = [[6, 11, "t"], [5, 12, "s"], [4, 13, "S"]]
			"back":
				px = [[6, 11, "t"], [7, 12, "s"], [8, 13, "S"]]
			"windup", "flail":
				px = [[7, 11, "t"], [8, 11, "s"], [9, 11, "s"], [10, 11, "S"]]
			"strike":
				px = [[5, 11, "t"], [4, 11, "s"], [3, 11, "s"], [2, 11, "S"]]
			"low":
				px = [[5, 12, "t"], [4, 13, "s"], [3, 14, "S"]]
			"gesture":
				px = [[5, 11, "t"], [4, 11, "s"], [3, 11, "S"]]
			_:
				px = [[6, 11, "t"], [6, 12, "s"], [6, 13, "S"]]
		return px
	match pose:
		"windup", "gesture", "flail":
			px = [[11, 11, "t"], [12, 10, "s"]]
		"strike":
			px = [[11, 12, "s"], [10, 13, "S"]]
		"low":
			px = [[11, 12, "s"], [12, 13, "S"]]
		_:
			px = [[11, 12, "s"], [11, 13, "S"]]
	if not right:
		for a: Array in px:
			a[0] = ART_W - 1 - int(a[0])
	return px


## Side-view arm poses drawn over the head (raised arms).
func _arm_over_head(pose: String) -> bool:
	return pose in ["windup", "flail", "gesture", "strike"]


func _draw_arm(cv: Canvas, lg: Dictionary[String, Color], pixels: Array[Array], dx: int, dy: int) -> void:
	for a: Array in pixels:
		cv.px(ART_X + int(a[0]) + dx, ART_Y + int(a[1]) + dy, lg[String(a[2])])


# --- Props -------------------------------------------------------------------------

## Quiver on the back with two fletched arrows: behind the body only the feathers show
## over the shoulder (and the quiver's end, side view); from behind (up) all of it.
func _quiver(cv: Canvas, view: String, dx: int, dy: int) -> void:
	var lg: Dictionary[String, Color] = legend({"F": "ORANGE", "f": "RED", "s": "WOOD_PALE",
		"Q": "WOOD", "q": "WOOD_LO", "g": "GOLD"})
	match view:
		"down":
			_stamp_art(cv, ["F.F", "FfF", ".sf", ".s."], dx + 11, dy - 1, lg)
		"side":
			_stamp_art(cv, ["F.F", "FfF", ".sf", ".s."], dx + 12, dy - 1, lg)
			_stamp_art(cv, ["Qq", "Qq", "Qq", "qq"], dx + 10, dy + 11, lg)
		_:
			_stamp_art(cv, [
				".......F.F",
				".......FfF",
				"......s.f.",
				".....ggs..",
				"....QQqg..",
				"...QQqq...",
				"..QQqq....",
				"..Qqq.....",
			], dx + 3, dy + 5, lg)


## String of the bow (drawn after the outline: a bare 1 px line), from its limb tips to the
## drawing hand; drawn only in the wind-up.
func _bow_string(cv: Canvas, view: String, state: String, dx: int, dy: int) -> void:
	if state != "windup":
		return
	var ends: Array[Vector2i] = []
	match view:
		"side":
			ends = [Vector2i(2, 5), Vector2i(8, 11), Vector2i(2, 16)]
		"down":
			ends = [Vector2i(1, 13), Vector2i(6, 11), Vector2i(12, 13)]
		_:
			return
	for i: int in 2:
		cv.line(ART_X + ends[i].x + dx, ART_Y + ends[i].y + dy, ART_X + ends[i + 1].x + dx, ART_Y + ends[i + 1].y + dy, c("STONE_HI"))


## Trader's backpack: a bedroll peeking out behind the shoulders (front), the pack
## behind the back (side), or covering the back (up, drawn over the head's nape).
func _backpack(cv: Canvas, view: String, dx: int, dy: int) -> void:
	var lg: Dictionary[String, Color] = legend({"B": "WOOD", "b": "WOOD_LO", "c": "WOOD_HI",
		"R": "TAN", "r": "SAND_LO", "Q": "PARCHMENT", "g": "GOLD"})
	var rows: PackedStringArray = []
	var top: int = 10
	match view:
		"down":
			top = 10
			rows = ["QRRRRRRRRRRRRr", "RRRRRRRRRRRRRr"]
		"side":
			top = 9
			rows = [
				"........QRRRRr",
				"........RRRRRr",
				".........cBBBb",
				".........BBgBb",
				".........BBBBb",
				".........bbbbb",
			]
		_:
			top = 9
			rows = [
				".QRRRRRRRRRRr.",
				".RRRRRRRRRRRr.",
				"...cBBBBBBb...",
				"...BbbbbbbBb..",
				"...BbBgBBbBb..",
				"...BBBBBBBBb..",
				"...bbbbbbbbb..",
			]
	_stamp_art(cv, rows, dx, top + dy, lg)


## Weapon state drawn behind the body (before legs/torso/head)?
func _weapon_behind(kind: String, view: String, state: String) -> bool:
	if view == "up":
		return state != "strike"
	if kind == "bow":
		return false
	if kind == "spear":
		return view == "side" and state != "windup"
	return state == "windup"


## Skeleton's rusty sword and the goblin's spear, per view and state. Pixels in art
## coordinates; the spear is gone once thrown (strike, recover). Its wind-up points at
## the target (side: levelled under the chin, down: point down, up: raised) and includes
## the hand on the shaft (G, L light, l shade), which joins the wind-up arm of _arm().
func _weapon(cv: Canvas, kind: String, view: String, state: String, dx: int, dy: int) -> void:
	var lg: Dictionary[String, Color] = legend({"B": "STEEL", "b": "STONE_LO", "w": "WHITE",
		"h": "WOOD_LO", "g": "COPPER", "s": "WOOD", "S": "WOOD_LO", "r": "RED", "t": "STONE_HI", "G": "OLIVE", "L": "LIME", "l": "LEAF"})
	var rows: PackedStringArray = []
	var x: int = 0
	var y: int = 0
	if kind == "bow":
		_bow(cv, view, state, dx, dy)
		return
	if kind == "sword":
		match [view, state]:
			["down", "hold"], ["up", "hold"]:
				x = 12
				y = 8
				rows = ["w", "B", "B", "b", "g", "h"]
			["down", "windup"], ["up", "windup"], ["side", "windup"]:
				x = 12
				y = -1
				rows = [".w", ".B", ".B", ".B", ".B", ".B", ".B", ".B", ".B", "gg", ".h"]
			["down", "strike"]:
				x = 7
				y = 13
				rows = ["..hg", ".Bb.", "Bb.."]
			["up", "strike"]:
				x = 10
				y = -4
				rows = ["w", "B", "B", "B", "g"]
			["down", "recover"], ["up", "recover"]:
				x = 12
				y = 13
				rows = ["g..", ".B.", "..b"]
			["side", "hold"]:
				x = 4
				y = 13
				rows = [".g", "B.", "b."]
			["side", "strike"]:
				x = -1
				y = 11
				rows = ["wBBg"]
			["side", "recover"]:
				x = 1
				y = 14
				rows = ["..g", ".B.", "b.."]
	else:
		match [view, state]:
			["down", "hold"], ["up", "hold"]:
				x = 13
				y = -2
				rows = ["w", "t", "B", "r", "s", "s", "s", "s", "s", "s", "s", "s", "s", "s", "S", "S", "S"]
			["side", "hold"]:
				x = 11
				y = -2
				rows = ["w", "t", "B", "r", "s", "s", "s", "s", "s", "s", "s", "s", "s", "s", "S", "S", "S"]
			["down", "windup"]:
				x = 12
				y = -4
				rows = [".S", ".S", ".s", ".s", ".s", ".s", ".s", ".s", ".s", ".s", ".s", ".s",
					"LG", "GG", ".s", ".r", ".B", ".t", ".w"]
			["up", "windup"]:
				x = 12
				y = -6
				rows = [".w", ".t", ".B", ".r", ".s", ".s", ".s", ".s", ".s", ".s", ".s", ".s",
					".s", ".s", "LG", "GG", ".S", ".S"]
			["side", "windup"]:
				# The elbow is bent behind the body (rows under the shaft).
				x = -1
				y = 10
				rows = ["...........LG.", "wtBrsssssssGGS", ".........G.Gl.", ".........lGl.."]
	_stamp_art(cv, rows, x + dx, y + dy, lg)


## The frost archer's bow: carried upright beside the body; aimed at the target with an
## arrow on it in the wind-up (side: in front of the face, down: across the chest, up:
## over the head), the arrow gone in the strike. Stamps include the hands on it (G, l).
func _bow(cv: Canvas, view: String, state: String, dx: int, dy: int) -> void:
	var lg: Dictionary[String, Color] = legend({"B": "WOOD_HI", "b": "WOOD", "h": "RED", "G": "WHITE", "l": "SNOW_LO",
		"s": "WOOD_PALE", "a": "STEEL", "w": "WHITE", "f": "ORANGE"})
	var aiming: bool = state == "windup" or state == "strike"
	var arrow: bool = state == "windup"
	if not aiming:
		if view == "side":
			_stamp_art(cv, ["..B", ".B.", "B..", "B..", "h..", "hG.", "b..", "b..", ".b.", "..b"], 1 + dx, 7 + dy, lg)
		else:
			_stamp_art(cv, ["B..", ".B.", "..B", "..B", "..h", ".Gh", "..b", "..b", ".b.", "b.."], 11 + dx, 7 + dy, lg)
		return
	match view:
		"side":
			_stamp_art(cv, ["...B", "..B.", ".B..", ".B..", ".B..", ".B..", ".hGl", ".b..", ".b..", ".b..", "..b.", "...b"], -1 + dx, 5 + dy, lg)
			if arrow:
				_stamp_art(cv, ["wassssssGl"], -1 + dx, 11 + dy, lg)
		"down":
			_stamp_art(cv, ["B..........b", ".BB......bb.", "...BBhGbb..."], 1 + dx, 13 + dy, lg)
			if arrow:
				_stamp_art(cv, ["Gl", "s.", "s.", "s.", "a.", "w."], 6 + dx, 11 + dy, lg)
		_:
			_stamp_art(cv, ["...BBhGbb...", ".BB......bb.", "B..........b"], 1 + dx, -5 + dy, lg)
			if arrow:
				_stamp_art(cv, ["w", "a", "s", "s", "s", "s"], 6 + dx, -7 + dy, lg)


# --- Frame composition -------------------------------------------------------------

func _frame(spec: Dictionary, lg: Dictionary[String, Color], dir: int, action: String, f: int) -> Canvas:
	var view: String = "down" if dir == DOWN else ("up" if dir == UP else "side")
	var p: Dictionary = _pose(view, action, f)
	var cv: Canvas = canvas(CELL.x, CELL.y)
	var dx: int = p["dx"]
	var dy: int = p["dy"]
	var weapon: String = spec.get("weapon", "")
	var wstate: String = p["weapon"]
	var pack: bool = spec.get("pack", false)
	var quiver: bool = spec.get("quiver", false)
	if weapon == "bow" and wstate in ["windup", "strike"]:
		# Both hands are on the bow (its stamp).
		p["arm_l"] = "hidden"
		p["arm_r"] = "hidden"

	if quiver and view != "up":
		_quiver(cv, view, dx, dy)
	if pack and view == "side":
		_backpack(cv, view, dx, dy)
	if weapon != "" and _weapon_behind(weapon, view, wstate):
		_weapon(cv, weapon, view, wstate, dx, dy)
	_legs(cv, lg, spec["legs"], view, p["legs"], dy)
	_stamp_art(cv, _torso(spec["torso"], view), dx, TORSO_ROW + dy, lg)
	if view != "side":
		_draw_arm(cv, lg, _arm(view, p["arm_l"], false), dx, dy)
		_draw_arm(cv, lg, _arm(view, p["arm_r"], true), dx, dy)
	elif not _arm_over_head(p["arm_r"]):
		_draw_arm(cv, lg, _arm(view, p["arm_r"], true), dx, dy)

	var head: Dictionary = _head(spec.get("head", spec["id"]), view)
	var rows: PackedStringArray = _expression(PackedStringArray(head["rows"]), view, p["eyes"], p["mouth"])
	_stamp_art(cv, rows, dx + int(p["head_dx"]), int(head["top"]) + dy + int(p["head_dy"]), lg)

	if pack and view == "up":
		_backpack(cv, view, dx, dy)
	if quiver and view == "up":
		_quiver(cv, view, dx, dy)
	if view == "side" and _arm_over_head(p["arm_r"]):
		_draw_arm(cv, lg, _arm(view, p["arm_r"], true), dx, dy)
	if weapon != "" and not _weapon_behind(weapon, view, wstate):
		_weapon(cv, weapon, view, wstate, dx, dy)

	cv.outline(c("INK"))
	if weapon == "bow":
		_bow_string(cv, view, wstate, dx, dy)
	_square_feet(cv)
	if dir == RIGHT:
		cv.flip_x()
	return cv


## Stamps a template whose top-left is art (ax, ay); checks the template width.
func _stamp_art(cv: Canvas, rows: PackedStringArray, ax: int, ay: int, lg: Dictionary[String, Color]) -> void:
	cv.stamp(rows, ART_X + ax, ART_Y + ay, lg)


## Square outline corners under the feet: on the cell's bottom row, the outline pixel
## under a side outline pixel joins the outline beside it.
func _square_feet(cv: Canvas) -> void:
	var ink: Color = c("INK")
	var y: int = CELL.y - 1
	var add: Array[int] = []
	for x: int in CELL.x:
		if cv.solid(x, y) or cv.get_c(x, y - 1) != ink:
			continue
		if cv.get_c(x - 1, y) == ink or cv.get_c(x + 1, y) == ink:
			add.append(x)
	for x2: int in add:
		cv.px(x2, y, ink)


# --- Sheet -------------------------------------------------------------------------

func _legend_for(spec: Dictionary) -> Dictionary[String, Color]:
	var lg: Dictionary[String, Color] = {
		"e": c("INK"), "w": c("WHITE"), "P": c("BLUSH"), "m": c("RED_LO"), "n": c("PINK_LO"),
	}
	var colors: Dictionary = spec["colors"]
	for k: String in colors:
		lg[k] = c(colors[k])
	return lg


func _sheet(spec: Dictionary) -> void:
	_check_templates(spec)
	var lg: Dictionary[String, Color] = _legend_for(spec)
	var fighter: bool = spec["kind"] == "fighter"
	var actions: Array[Array] = [["idle", 2], ["walk", 4]]
	if fighter:
		actions.append_array([["attack", 3], ["hurt", 1]])
	else:
		actions.append(["talk", 2])
	var frames: Array[Canvas] = []
	var cols: int = 0
	for a: Array in actions:
		cols += int(a[1])
	for dir: int in [DOWN, LEFT, RIGHT, UP]:
		for a2: Array in actions:
			for f: int in range(int(a2[1])):
				frames.append(_frame(spec, lg, dir, a2[0], f))
	var id: String = spec["id"]
	var action_map: Dictionary = {}
	var first: int = 0
	for a3: Array in actions:
		action_map[a3[0]] = [first, a3[1]]
		first += int(a3[1])
	var info: Dictionary = {
		"image": "chars/%s.png" % id,
		"cell": [CELL.x, CELL.y],
		"rows": ["down", "left", "right", "up"],
		"columns": cols,
		"actions": action_map,
		"anchor": [8, 23],
	}
	if fighter:
		info["windup_frame"] = "attack frame 0 is the wind-up pose (hold it as the telegraph)"
	add_png("chars/%s.png" % id, pack(frames, cols), {
		"purpose": spec["purpose"], "cell": [CELL.x, CELL.y], "rows": 4, "columns": cols,
		"actions": action_map, "sidecar": "chars/%s.json" % id,
	})
	add_json("chars/%s.json" % id, info, "frame layout for chars/%s.png" % id)
	if id == "player":
		_player_down_idle = frames[0]


## Every template row is ART_W wide.
func _check_templates(spec: Dictionary) -> void:
	var id: String = spec["id"]
	for view: String in ["down", "side", "up"]:
		var sets: Array[PackedStringArray] = [
			PackedStringArray(_head(spec.get("head", id), view)["rows"]), _torso(spec["torso"], view),
		]
		for pose: String in ["stand", "stride", "lift_l", "lift_r"]:
			sets.append(_leg_rows(spec["legs"], view, pose))
		for rows: PackedStringArray in sets:
			for r: String in rows:
				if r.length() != ART_W:
					errors.append("%s %s: template row '%s' is %d wide, not %d" % [id, view, r, r.length(), ART_W])



## The player's down idle frame must be the approved frame, pixel for pixel.
func _check_approved() -> void:
	if _player_down_idle == null:
		errors.append("player sheet missing")
		return
	var lg: Dictionary[String, Color] = _legend_for(_specs()[0])
	lg["o"] = c("INK")
	var want: Canvas = canvas(CELL.x, CELL.y)
	want.stamp(APPROVED, ART_X, ART_Y, lg)
	for y: int in CELL.y:
		for x: int in CELL.x:
			if want.get_c(x, y) != _player_down_idle.get_c(x, y):
				errors.append("player down idle frame differs from the approved frame at (%d, %d)" % [x, y])
				return

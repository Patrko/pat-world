class_name BuildTexts
extends Resource
## The words of the build menu and build mode (SPEC 11.5). The sentence about each piece is
## content: data/build/texts.tres (structure id -> sentence). The names of the tabs and the
## friendly wording of the core's reasons are here. Loaded once; never changed.

const PATH: String = "res://data/build/texts.tres"

const TAB_NAMES: Dictionary[StringName, String] = {
	StructureDef.CATEGORY_WALLS: "Walls",
	StructureDef.CATEGORY_FLOORS: "Floors",
	StructureDef.CATEGORY_DOORS: "Doors",
	StructureDef.CATEGORY_FURNITURE: "Furniture",
	StructureDef.CATEGORY_FARM: "Farm",
	StructureDef.CATEGORY_DEFENCE: "Defence",
	StructureDef.CATEGORY_LIGHT: "Light",
}

## Building.build_check() reason -> what the player reads.
const REASONS: Dictionary[String, String] = {
	"player fainted": "You fainted",
	"out of reach": "Too far away",
	"cannot build on water": "Not on water",
	"blocked": "Something is in the way",
	"crop in the way": "A crop is in the way",
	"tilled soil in the way": "Not on tilled soil",
	"resource node in the way": "Clear this spot first",
	"floor already there": "There is a floor already",
	"roof already there": "There is a roof already",
	"structure in the way": "Something is in the way",
	"something is in the way": "Someone is standing here",
	"needs a wall behind it": "Needs a wall behind it",
	"no recipe": "You need the finished piece",
	"recipe locked": "You don't know how yet",
	"missing materials": "Not enough materials",
}

@export var pieces: Dictionary[StringName, String] = {}

static var _shared: BuildTexts = null


## One plain sentence about structure `id` ("" when there is none).
static func about(id: StringName) -> String:
	if _shared == null:
		_shared = load(PATH) as BuildTexts
		if _shared == null:
			push_error("BuildTexts: cannot load %s" % PATH)
			_shared = BuildTexts.new()
	return _shared.pieces.get(id, "")


static func tab_name(category: StringName) -> String:
	return TAB_NAMES.get(category, String(category).capitalize())


## The player's name of structure `id`: its item's.
static func name_of(id: StringName) -> String:
	var def: StructureDef = ContentDB.structure(id)
	var item: ItemDef = null if def == null else ContentDB.item(def.item_id)
	return String(id).capitalize() if item == null else item.display_name


## What the player reads for a core `reason`; "" stays "".
static func reason_text(reason: String) -> String:
	if reason.is_empty():
		return ""
	if REASONS.has(reason):
		return REASONS[reason]
	return reason.left(1).to_upper() + reason.substr(1)


## "Needs a workbench nearby" for the station of a recipe, "" for none.
static func station_text(station: StringName) -> String:
	if station.is_empty() or station == RecipeDef.STATION_HAND:
		return ""
	return "Needs a %s nearby" % String(station).replace("_", " ")

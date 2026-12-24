class_name NpcDef
extends Resource
## One non-hostile character (SPEC 4.11, 6). Instances are data: data/npcs/<id>.tres,
## loaded and validated by ContentDB. Rules live in Npcs, NpcSystem and TraderSystem.
##
## A dwelling NPC (home_dwelling set) lives at its WorldMap dwelling from the start of a
## new game (or from the next load, when the world is older than the NPC); a visitor
## (home_dwelling empty: the wandering trader) only appears when TraderSystem brings it.

## Dwelling ids an NPC can live in (WorldGen.DWELLING_NPCS); &"" = a visitor.
const HOMES: Array[StringName] = [&"", &"hermit", &"smith", &"farmer", &"ranger", &"alchemist",
		&"fisher"]

## Unique id; also the file name (data/npcs/<id>.tres).
@export var id: StringName = &""
@export var display_name: String = ""
## Character sheet id: assets/placeholder/chars/<sheet>.png (resolved by views).
@export var sheet: StringName = &""
## WorldMap.dwellings key of its home (one of HOMES); &"" = visitor.
@export var home_dwelling: StringName = &""
## DialogueDef id opened when a player talks to it (at that dialogue's start node).
@export var dialogue: StringName = &""
## ShopDef id of its trades; &"" = it does not trade.
@export var shop: StringName = &""
## It wanders within this many tiles (each axis) of its home tile; 0 = stands still.
@export var wander_radius_tiles: int = 2
## Walking speed in pixels per tick while wandering.
@export var wander_speed_px: float = 0.5


func is_visitor() -> bool:
	return home_dwelling.is_empty()


## Problems with this definition's values (empty when valid). Dialogue and shop ids are
## checked by ContentDB.
func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if id.is_empty():
		out.append("id is empty")
	if display_name.is_empty():
		out.append("display_name is empty")
	if sheet.is_empty():
		out.append("sheet is empty")
	if not HOMES.has(home_dwelling):
		out.append("unknown home_dwelling \"%s\"" % home_dwelling)
	if dialogue.is_empty():
		out.append("dialogue is empty")
	if wander_radius_tiles < 0 or wander_radius_tiles > 8:
		out.append("wander_radius_tiles %d outside 0..8" % wander_radius_tiles)
	if not is_finite(wander_speed_px) or wander_speed_px <= 0.0 or wander_speed_px > 4.0:
		out.append("wander_speed_px %s outside (0, 4]" % str(wander_speed_px))
	return out

class_name BuildMenu
extends RefCounted
## What the build menu (SPEC 11.5) shows: the pieces of a tab, with their price and whether
## the player can pay it now. Pure; Building.build_check() has the rules for a tile.


## One piece in the menu.
class Entry:
	extends RefCounted
	var structure_id: StringName = &""
	## Item with the piece's name and picture (ItemDef).
	var item_id: StringName = &""
	## Item id -> count for one build; one build of a recipe that makes several leaves the
	## others in the inventory (`makes`).
	var cost: Dictionary[StringName, int] = {}
	var makes: int = 1
	## Finished pieces in the inventory: they are used first and need no station.
	var owned: int = 0
	## Item id -> how many are missing for the cost.
	var missing: Dictionary[StringName, int] = {}
	## RecipeDef station (&"hand" = none) and whether one is close enough.
	var station: StringName = RecipeDef.STATION_HAND
	var is_station_near: bool = true
	## Can be paid now; else `reason` says why not (a Building.cost_check() reason).
	var is_affordable: bool = false
	var reason: String = ""


## The tabs, in order.
static func categories() -> Array[StringName]:
	return StructureDef.CATEGORIES


## The structures of tab `category`: by sort_order, then id.
static func pieces(category: StringName) -> Array[StructureDef]:
	var out: Array[StructureDef] = []
	for id: StringName in ContentDB.structure_ids():
		var def: StructureDef = ContentDB.structure(id)
		if not category.is_empty() and def.category == category:
			out.append(def)
	# Ids are sorted already, but sort_custom is not stable.
	out.sort_custom(func(a: StructureDef, b: StructureDef) -> bool:
		return a.sort_order < b.sort_order or (a.sort_order == b.sort_order and String(a.id) < String(b.id)))
	return out


## The entries of tab `category` for player `player_id` (empty for an unknown player).
static func entries(state: GameState, player_id: int, category: StringName) -> Array[Entry]:
	var out: Array[Entry] = []
	if state.players.has(player_id):
		for def: StructureDef in pieces(category):
			out.append(entry_for(state, state.players[player_id], def))
	return out


## The entry of one structure.
static func entry_for(state: GameState, player: PlayerState, def: StructureDef) -> Entry:
	var out: Entry = Entry.new()
	out.structure_id = def.id
	out.item_id = def.item_id
	out.owned = player.inventory.count_of(def.item_id)
	var recipe: RecipeDef = ContentDB.recipe(def.item_id)
	if recipe != null:
		out.cost = recipe.inputs.duplicate()
		out.makes = recipe.output_count
		out.missing = Crafting.missing_inputs(player.inventory, recipe)
		out.station = recipe.station
		out.is_station_near = Building.station_near(state, player.position, recipe.station)
	out.reason = Building.cost_check(state, player, def)
	out.is_affordable = out.reason.is_empty()
	return out

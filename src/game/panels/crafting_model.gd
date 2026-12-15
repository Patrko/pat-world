class_name CraftingModel
extends RefCounted
## Pure helpers behind the crafting panel (task 10, SPEC 4.6). Static and node-free:
## built from Crafting.available() / Crafting.check(), never changes state. Results are
## plain Arrays/Dictionaries, so the panel can compare two of them with == and redraw
## only when something changed.
##
## groups(): every unlocked recipe, grouped by station in RecipeDef.STATIONS order
## (stations without recipes left out); inside a group the craftable recipes come
## first, then by output name, then by recipe id.
## details(): the selected recipe's output, inputs with have/need counts (`missing`
## when have < need), its station line and the state of each Craft button (TIMES):
## disabled with Crafting.check()'s reason, capitalized.

## Craft button multipliers, left to right.
const TIMES: Array[int] = [1, 5]
const HAND_TITLE: String = "Hand"
const HAND_TEXT: String = "Made by hand"
const STATION_FORMAT: String = "Station: %s"


## Heading of a station's group: "Hand", else the station id capitalized ("Workbench").
static func station_title(station: StringName) -> String:
	if station == RecipeDef.STATION_HAND:
		return HAND_TITLE
	return String(station).capitalize()


## The station line of a recipe made at `station`.
static func station_text(station: StringName) -> String:
	if station == RecipeDef.STATION_HAND:
		return HAND_TEXT
	return STATION_FORMAT % station_title(station)


## [{station, title, in_range: bool, recipes: [{recipe_id, output, name, icon, count,
## craftable}]}] for `player_id` (see the class comment). Empty for an unknown player.
static func groups(state: GameState, player_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var by_station: Dictionary[StringName, Dictionary] = {}
	for entry: Dictionary in Crafting.available(state, player_id):
		var recipe: RecipeDef = ContentDB.recipe(SerialUtil.to_string_name(entry.get("recipe_id")))
		if recipe == null:
			continue
		if not by_station.has(recipe.station):
			by_station[recipe.station] = {
				"station": recipe.station,
				"title": station_title(recipe.station),
				"in_range": SerialUtil.to_bool(entry.get("station_ok"), false),
				"recipes": [],
			}
		var recipes: Array = by_station[recipe.station]["recipes"]
		recipes.append({
			"recipe_id": recipe.id,
			"output": recipe.output,
			"name": ItemInfo.name_of(recipe.output),
			"icon": ItemInfo.icon_of(recipe.output),
			"count": recipe.output_count,
			"craftable": SerialUtil.to_bool(entry.get("craftable"), false),
		})
	for station: StringName in RecipeDef.STATIONS:
		if not by_station.has(station):
			continue
		var group: Dictionary = by_station[station]
		var recipes: Array = group["recipes"]
		recipes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _recipe_before(a, b))
		out.append(group)
	return out


## Recipe ids of `groups` in list order.
static func recipe_ids(p_groups: Array[Dictionary]) -> Array[StringName]:
	var out: Array[StringName] = []
	for group: Dictionary in p_groups:
		var recipes: Array = group["recipes"]
		for recipe: Dictionary in recipes:
			out.append(SerialUtil.to_string_name(recipe.get("recipe_id")))
	return out


## The recipe to select: `current` while it is listed, else the first craftable one,
## else the first one, else &"".
static func selection(p_groups: Array[Dictionary], current: StringName) -> StringName:
	var ids: Array[StringName] = recipe_ids(p_groups)
	if not current.is_empty() and ids.has(current):
		return current
	for group: Dictionary in p_groups:
		var recipes: Array = group["recipes"]
		for recipe: Dictionary in recipes:
			if SerialUtil.to_bool(recipe.get("craftable"), false):
				return SerialUtil.to_string_name(recipe.get("recipe_id"))
	return ids[0] if not ids.is_empty() else &""


## Inputs of `recipe_id` for one craft by `player_id`: [{item_id, name, icon, have,
## need, missing: bool}] in the recipe's order. Empty for an unknown recipe or player.
static func inputs(state: GameState, player_id: int, recipe_id: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var recipe: RecipeDef = ContentDB.recipe(recipe_id)
	if recipe == null or not state.players.has(player_id):
		return out
	var inventory: Inventory = state.players[player_id].inventory
	for item_id: StringName in recipe.inputs:
		var need: int = recipe.inputs[item_id]
		var have: int = inventory.count_of(item_id)
		out.append({
			"item_id": item_id,
			"name": ItemInfo.name_of(item_id),
			"icon": ItemInfo.icon_of(item_id),
			"have": have,
			"need": need,
			"missing": have < need,
		})
	return out


## "have/need" text of an input.
static func count_text(have: int, need: int) -> String:
	return "%d/%d" % [have, need]


## Crafting.check() reason as shown on the panel: first letter capitalized ("" = none).
static func reason_text(reason: String) -> String:
	if reason.is_empty():
		return ""
	return reason.left(1).to_upper() + reason.substr(1)


## What the panel shows for the selected recipe `recipe_id` ({} for an unknown one):
## {recipe_id, output, name, icon, count, category, inputs (inputs()), station_text,
## station_in_range, buttons: [{times, enabled, reason}] (TIMES order), reason: the
## text under the buttons ("" when every button is enabled; the x1 reason when x1 is
## disabled, else "x5: " + the x5 reason)}.
static func details(state: GameState, player_id: int, recipe_id: StringName) -> Dictionary:
	var recipe: RecipeDef = ContentDB.recipe(recipe_id)
	if recipe == null or not state.players.has(player_id):
		return {}
	var player: PlayerState = state.players[player_id]
	var output: ItemDef = ContentDB.item(recipe.output)
	var buttons: Array[Dictionary] = []
	var reason: String = ""
	for times: int in TIMES:
		var check: String = Crafting.check(state, player_id, recipe_id, times)
		buttons.append({"times": times, "enabled": check.is_empty(), "reason": reason_text(check)})
		if reason.is_empty() and not check.is_empty():
			reason = reason_text(check) if times == TIMES[0] else "x%d: %s" % [times, check]
	return {
		"recipe_id": recipe_id,
		"output": recipe.output,
		"name": ItemInfo.name_of(recipe.output),
		"icon": ItemInfo.icon_of(recipe.output),
		"count": recipe.output_count,
		"category": ItemInfo.category_text(output) if output != null else "",
		"inputs": inputs(state, player_id, recipe_id),
		"station_text": station_text(recipe.station),
		"station_in_range": Crafting.station_in_range(state, player.position, recipe.station),
		"buttons": buttons,
		"reason": reason,
	}


static func _recipe_before(a: Dictionary, b: Dictionary) -> bool:
	var a_ok: bool = a["craftable"]
	var b_ok: bool = b["craftable"]
	if a_ok != b_ok:
		return a_ok
	var a_name: String = a["name"]
	var b_name: String = b["name"]
	if a_name != b_name:
		return a_name.naturalnocasecmp_to(b_name) < 0
	return str(a["recipe_id"]) < str(b["recipe_id"])

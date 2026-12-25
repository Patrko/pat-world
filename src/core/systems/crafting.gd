class_name Crafting
extends RefCounted
## Rules for crafting (SPEC 4.6), shared by CraftCommand and the crafting panel. Static
## and pure: never changes state.
##
## A recipe can be crafted `times` times when it is unlocked for the player
## (is_unlocked: RecipeDef.unlocked, or a quest reward put it in
## PlayerState.unlocked_recipes), its station is in range
## (hand needs none; any other station needs a structure whose StructureDef.station is
## that station and whose tile centre is within STATION_RANGE_PX of the player's feet
## centre), the
## inventory holds every input x times, and the outputs (output_count x times) fit
## into the inventory once the inputs are removed.

## Station structures count within this distance (feet centre to tile centre).
const STATION_RANGE_PX: float = 48.0
## Largest `times` one CraftCommand accepts.
const MAX_TIMES: int = 999


## True when `player` may craft `recipe`: unlocked for everyone (RecipeDef.unlocked) or
## for this player (PlayerState.unlocked_recipes, from quest rewards).
static func is_unlocked(player: PlayerState, recipe: RecipeDef) -> bool:
	return recipe.unlocked or player.unlocked_recipes.has(recipe.id)


## True when the player at `player_position` can use station `station`.
static func station_in_range(state: GameState, player_position: Vector2, station: StringName) -> bool:
	if station == RecipeDef.STATION_HAND:
		return true
	var feet: Vector2 = Interaction.feet_center(player_position)
	for tile: Vector2i in state.world.structures_near(feet, STATION_RANGE_PX):
		var def: StructureDef = state.world.structure_def_at(tile)
		if def != null and def.station == station and not Campfires.is_out(state.world, tile):
			return true
	return false


## Item id -> count still missing to craft `recipe` `times` times from `inventory`
## (empty when every input is there).
static func missing_inputs(inventory: Inventory, recipe: RecipeDef, times: int = 1) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for item_id: StringName in recipe.inputs:
		var need: int = recipe.inputs[item_id] * times
		var have: int = inventory.count_of(item_id)
		if have < need:
			out[item_id] = need - have
	return out


## True when the outputs of `times` crafts fit into `inventory` after the inputs are
## removed (checked on a copy; `inventory` is not changed). Call only when the inputs
## are there.
static func outputs_fit(inventory: Inventory, recipe: RecipeDef, times: int = 1) -> bool:
	var trial: Inventory = inventory.copy()
	if not remove_inputs(trial, recipe, times):
		return false
	return trial.add(recipe.output, recipe.output_count * times) == 0


## Removes the inputs of `times` crafts from `inventory`, all or nothing: returns false
## (no change) when any input is short.
static func remove_inputs(inventory: Inventory, recipe: RecipeDef, times: int = 1) -> bool:
	if not missing_inputs(inventory, recipe, times).is_empty():
		return false
	for item_id: StringName in recipe.inputs:
		inventory.remove(item_id, recipe.inputs[item_id] * times)
	return true


## "" when `player_id` can craft recipe `recipe_id` `times` times now, else the reason.
static func check(state: GameState, player_id: int, recipe_id: StringName, times: int = 1) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0:
		return "player fainted"
	var recipe: RecipeDef = ContentDB.recipe(recipe_id)
	if recipe == null:
		return "unknown recipe"
	if not is_unlocked(player, recipe):
		return "recipe locked"
	if times < 1 or times > MAX_TIMES:
		return "bad times"
	if not station_in_range(state, player.position, recipe.station):
		return "needs %s" % recipe.station
	if not missing_inputs(player.inventory, recipe, times).is_empty():
		return "missing ingredients"
	if not outputs_fit(player.inventory, recipe, times):
		return "inventory full"
	return ""


## Every recipe unlocked for the player (is_unlocked) for the crafting panel, ordered by station
## (RecipeDef.STATIONS order) then recipe id:
## {recipe_id: StringName, craftable: bool (CraftCommand for 1 craft would be
## accepted), missing: {item_id: count} (inputs short for 1 craft), station_ok: bool}.
## An unknown player gets an empty list.
static func available(state: GameState, player_id: int) -> Array:
	var out: Array = []
	if not state.players.has(player_id):
		return out
	# The panel asks for the whole list again and again: the station and what the player has
	# are looked up once, not for every recipe.
	var player: PlayerState = state.players[player_id]
	var able: bool = not player.fainted and player.hp > 0
	var ids: Array[StringName] = ContentDB.recipe_ids()
	var owned: Dictionary[StringName, int] = {}
	for stack: ItemStack in player.inventory.slots:
		if stack != null:
			owned[stack.item_id] = owned.get(stack.item_id, 0) + stack.count
	for station: StringName in RecipeDef.STATIONS:
		var station_ok: bool = station_in_range(state, player.position, station)
		for recipe_id: StringName in ids:
			var recipe: RecipeDef = ContentDB.recipe(recipe_id)
			if recipe.station != station or not is_unlocked(player, recipe):
				continue
			var missing: Dictionary[StringName, int] = {}
			for item_id: StringName in recipe.inputs:
				var short: int = recipe.inputs[item_id] - owned.get(item_id, 0)
				if short > 0:
					missing[item_id] = short
			out.append({
				"recipe_id": recipe_id,
				"craftable": able and station_ok and missing.is_empty() and outputs_fit(player.inventory, recipe),
				"missing": missing,
				"station_ok": station_ok,
			})
	return out

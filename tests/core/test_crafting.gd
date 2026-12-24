extends TestCase
## CraftCommand and Crafting (SPEC 4.6): hand and station recipes, station range,
## missing inputs, full inventory, crafting several times, atomicity, and the
## crafting panel query Crafting.available().

const START: Vector2 = Vector2(168, 168) # feet centre (168, 165) on tile (10, 10)
## Tile centre (200, 168): 32.1 px from the feet centre (in range).
const NEAR_TILE: Vector2i = Vector2i(12, 10)
## Tile centre (216, 168): 48.1 px from the feet centre (just out of range).
const FAR_TILE: Vector2i = Vector2i(13, 10)

var _state: GameState
var _sim: Simulation
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 3)
	_player = MapFixture.add_player(_state, START)
	_sim = Simulation.new(_state)


func after_each() -> void:
	ContentDB.recipe(&"bandage").unlocked = true
	ContentDB.structure(&"torch").station = &""


func _events_of(events: Array[GameEvent], type: StringName) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for e: GameEvent in events:
		if e.type == type:
			out.append(e)
	return out


func _run(cmd: Command) -> Array[GameEvent]:
	_sim.submit(cmd)
	return _sim.step()


func _rejection(events: Array[GameEvent]) -> String:
	var rejected: Array[GameEvent] = _events_of(events, &"command_rejected")
	return "" if rejected.is_empty() else str(rejected[0].data["reason"])


func _give(items: Dictionary) -> void:
	for item_id: StringName in items:
		assert_eq(_player.inventory.add(item_id, items[item_id]), 0, "gave %s" % item_id)


func _count(item_id: StringName) -> int:
	return _player.inventory.count_of(item_id)


func _place(tile: Vector2i, station: String) -> void:
	_state.world.structures[tile] = {"id": station}


## Fills every empty slot with a full stack of stone.
func _fill_with_stone() -> void:
	for i: int in Inventory.SIZE:
		if _player.inventory.get_slot(i) == null:
			_player.inventory.set_slot(i, ItemStack.new(&"stone", 99))


func test_hand_recipe() -> void:
	_give({&"wood": 10})
	var events: Array[GameEvent] = _run(CraftCommand.new(&"workbench"))
	assert_eq(_rejection(events), "")
	assert_eq(_count(&"workbench"), 1)
	assert_eq(_count(&"wood"), 2)
	var crafted: Array[GameEvent] = _events_of(events, &"item_crafted")
	if assert_eq(crafted.size(), 1):
		assert_eq(crafted[0].data, {"recipe_id": &"workbench", "times": 1})
		assert_eq(crafted[0].player_id, 1)
	assert_eq(_events_of(events, &"inventory_changed").size(), 1)


func test_output_count() -> void:
	_give({&"wood": 1, &"fiber": 1})
	assert_eq(_rejection(_run(CraftCommand.new(&"torch"))), "")
	assert_eq([_count(&"torch"), _count(&"wood"), _count(&"fiber")], [2, 0, 0])


func test_station_needed_and_in_range() -> void:
	_give({&"wood": 20, &"fiber": 10})
	assert_eq(_rejection(_run(CraftCommand.new(&"wooden_axe"))), "needs workbench")
	_place(FAR_TILE, "workbench")
	assert_eq(_rejection(_run(CraftCommand.new(&"wooden_axe"))), "needs workbench", "48.1 px is out of range")
	_place(NEAR_TILE, "campfire")
	assert_eq(_rejection(_run(CraftCommand.new(&"wooden_axe"))), "needs workbench", "another station does not count")
	assert_eq(_count(&"wooden_axe"), 0)
	_state.world.structures.erase(NEAR_TILE)
	_place(Vector2i(10, 12), "workbench") # centre (168, 200): 35 px straight down
	assert_eq(_rejection(_run(CraftCommand.new(&"wooden_axe"))), "")
	assert_eq(_count(&"wooden_axe"), 1)


func test_stations_come_from_structure_defs() -> void:
	_give({&"wood": 20, &"fiber": 10})
	_state.world.structures[NEAR_TILE] = WorldState.make_structure_entry(&"torch")
	assert_eq(_rejection(_run(CraftCommand.new(&"wooden_axe"))), "needs workbench", "a torch is no station")
	# Any structure whose StructureDef.station is the recipe's station counts, whatever its id.
	ContentDB.structure(&"torch").station = &"workbench"
	assert_true(Crafting.station_in_range(_state, START, &"workbench"))
	assert_eq(_rejection(_run(CraftCommand.new(&"wooden_axe"))), "")
	ContentDB.structure(&"torch").station = &""
	_state.world.structures[NEAR_TILE] = {"id": &"no_such_structure"}
	assert_false(Crafting.station_in_range(_state, START, &"workbench"), "unknown structure: no station")
	_state.world.floors[NEAR_TILE] = &"floor"
	assert_false(Crafting.station_in_range(_state, START, &"workbench"), "floors are no stations")


func test_station_range_edge() -> void:
	# The structure id may come back from a save as a String or be a StringName.
	_state.world.structures[NEAR_TILE] = {"id": &"furnace"}
	assert_true(Crafting.station_in_range(_state, START, &"furnace"))
	assert_false(Crafting.station_in_range(_state, START, &"workbench"))
	assert_true(Crafting.station_in_range(_state, START, &"hand"), "hand needs no station")
	# Exactly 48 px: feet centre (168, 165) -> tile (13, 10) centre (216, 168) is 48.09;
	# moving the player 0.1 px right brings it within 48.
	_place(FAR_TILE, "workbench")
	assert_false(Crafting.station_in_range(_state, START, &"workbench"))
	assert_true(Crafting.station_in_range(_state, START + Vector2(0.1, 3.0), &"workbench"), "48 px or less counts")


func test_missing_inputs_rejected_without_change() -> void:
	_give({&"wood": 7})
	var before: Dictionary = _state.players[1].inventory.to_dict()
	assert_eq(_rejection(_run(CraftCommand.new(&"workbench"))), "missing ingredients")
	assert_eq(_player.inventory.to_dict(), before, "inventory unchanged")
	assert_eq(Crafting.missing_inputs(_player.inventory, ContentDB.recipe(&"workbench")), {&"wood": 1})
	assert_eq(Crafting.missing_inputs(_player.inventory, ContentDB.recipe(&"campfire")), {&"stone": 4})
	assert_eq(Crafting.missing_inputs(_player.inventory, ContentDB.recipe(&"campfire"), 2), {&"wood": 1, &"stone": 8})


func test_outputs_must_fit_after_inputs_are_removed() -> void:
	# Inputs in their own slots: removing them frees two slots, so 2 torches fit.
	_player.inventory.set_slot(0, ItemStack.new(&"wood", 1))
	_player.inventory.set_slot(1, ItemStack.new(&"fiber", 1))
	_fill_with_stone()
	assert_eq(_rejection(_run(CraftCommand.new(&"torch"))), "")
	assert_eq(_count(&"torch"), 2)


func test_full_inventory_rejected_atomically() -> void:
	_player.inventory.set_slot(0, ItemStack.new(&"wood", 3))
	_player.inventory.set_slot(1, ItemStack.new(&"fiber", 3))
	_fill_with_stone()
	var before: Dictionary = _player.inventory.to_dict()
	assert_eq(_rejection(_run(CraftCommand.new(&"torch"))), "inventory full")
	assert_eq(_player.inventory.to_dict(), before, "nothing removed")
	# Topping up an existing stack of the output needs no free slot.
	_player.inventory.set_slot(2, ItemStack.new(&"torch", 97))
	assert_eq(_rejection(_run(CraftCommand.new(&"torch"))), "")
	assert_eq(_count(&"torch"), 99)
	assert_eq(_rejection(_run(CraftCommand.new(&"torch"))), "inventory full", "99 + 2 does not fit")
	assert_eq([_count(&"wood"), _count(&"fiber"), _count(&"torch")], [2, 2, 99])


func test_craft_several_times() -> void:
	_give({&"wood": 3, &"fiber": 3})
	var events: Array[GameEvent] = _run(CraftCommand.new(&"torch", 3))
	assert_eq(_rejection(events), "")
	assert_eq([_count(&"torch"), _count(&"wood"), _count(&"fiber")], [6, 0, 0])
	assert_eq(_events_of(events, &"item_crafted")[0].data, {"recipe_id": &"torch", "times": 3})
	_give({&"wood": 3, &"fiber": 2})
	assert_eq(_rejection(_run(CraftCommand.new(&"torch", 3))), "missing ingredients", "all or nothing")
	assert_eq([_count(&"wood"), _count(&"fiber"), _count(&"torch")], [3, 2, 6])
	assert_eq(_rejection(_run(CraftCommand.new(&"torch", 0))), "bad times")
	assert_eq(_rejection(_run(CraftCommand.new(&"torch", -2))), "bad times")
	assert_eq(_rejection(_run(CraftCommand.new(&"torch", Crafting.MAX_TIMES + 1))), "bad times")
	assert_eq(_count(&"torch"), 6)


func test_several_times_must_fit() -> void:
	# One free slot: 20 bandages fit (max 20), 21 do not. The fiber stack is never used
	# up, so it frees no slot.
	_player.inventory.set_slot(0, ItemStack.new(&"fiber", 64))
	_fill_with_stone()
	_player.inventory.set_slot(5, null)
	assert_eq(_rejection(_run(CraftCommand.new(&"bandage", 21))), "inventory full")
	assert_eq(_count(&"fiber"), 64)
	assert_eq(_rejection(_run(CraftCommand.new(&"bandage", 20))), "")
	assert_eq([_count(&"bandage"), _count(&"fiber")], [20, 4])


func test_unknown_locked_and_fainted() -> void:
	_give({&"fiber": 10})
	assert_eq(_rejection(_run(CraftCommand.new(&"no_such_recipe"))), "unknown recipe")
	ContentDB.recipe(&"bandage").unlocked = false
	assert_eq(_rejection(_run(CraftCommand.new(&"bandage"))), "recipe locked")
	ContentDB.recipe(&"bandage").unlocked = true
	# Checked without stepping: a step would run the faint (item drop and respawn).
	_player.fainted = true
	assert_eq(CraftCommand.new(&"bandage").validate(_state), "player fainted")
	_player.fainted = false
	var other: CraftCommand = CraftCommand.new(&"bandage")
	other.player_id = 9
	assert_eq(_rejection(_run(other)), "unknown player")
	assert_eq(_count(&"bandage"), 0)
	assert_eq(_rejection(_run(CraftCommand.new(&"bandage"))), "")
	assert_eq(_count(&"bandage"), 1)


func test_every_recipe_crafts_with_its_inputs() -> void:
	for recipe_id: StringName in ContentDB.recipe_ids():
		before_each()
		var stations: Array[StringName] = [&"workbench", &"campfire", &"furnace", &"cauldron"]
		for i: int in stations.size():
			_place(Vector2i(8 + i, 11), String(stations[i]))
		var recipe: RecipeDef = ContentDB.recipe(recipe_id)
		_player.unlocked_recipes[recipe_id] = true # quest-locked recipes too
		_give(recipe.inputs)
		var events: Array[GameEvent] = _run(CraftCommand.new(recipe_id))
		assert_eq(_rejection(events), "", "%s accepted" % recipe_id)
		assert_eq(_count(recipe.output), recipe.output_count, "%s output" % recipe_id)
		for input: StringName in recipe.inputs:
			if input != recipe.output:
				assert_eq(_count(input), 0, "%s used up %s" % [recipe_id, input])


func test_available_reports_missing_counts() -> void:
	_give({&"wood": 5})
	var list: Array = Crafting.available(_state, 1)
	var unlocked: int = ContentDB.recipe_ids().filter(func(id: StringName) -> bool: return ContentDB.recipe(id).unlocked).size()
	assert_eq(list.size(), unlocked, "every unlocked recipe")
	var by_id: Dictionary = {}
	var order: Array[StringName] = []
	for entry: Dictionary in list:
		by_id[entry["recipe_id"]] = entry
		order.append(ContentDB.recipe(entry["recipe_id"]).station)
	assert_eq(by_id[&"workbench"], {"recipe_id": &"workbench", "craftable": false, "missing": {&"wood": 3},
			"station_ok": true})
	assert_eq(by_id[&"torch"], {"recipe_id": &"torch", "craftable": false, "missing": {&"fiber": 1},
			"station_ok": true})
	assert_eq(by_id[&"wooden_axe"], {"recipe_id": &"wooden_axe", "craftable": false, "missing": {&"fiber": 2},
			"station_ok": false})
	assert_eq(by_id[&"coal"], {"recipe_id": &"coal", "craftable": false, "missing": {}, "station_ok": false},
			"inputs there, station missing")
	# Grouped by station in RecipeDef.STATIONS order.
	var last: int = 0
	for station: StringName in order:
		var index: int = RecipeDef.STATIONS.find(station)
		assert_true(index >= last, "station order")
		last = index
	_place(NEAR_TILE, "campfire")
	for entry: Dictionary in Crafting.available(_state, 1):
		if entry["recipe_id"] == &"coal":
			assert_eq([entry["craftable"], entry["station_ok"]], [true, true], "coal now craftable")
	ContentDB.recipe(&"bandage").unlocked = false
	var ids: Array = Crafting.available(_state, 1).map(func(e: Dictionary) -> StringName: return e["recipe_id"])
	assert_false(ids.has(&"bandage"), "locked recipes are not listed")
	assert_true(Crafting.available(_state, 7).is_empty(), "unknown player")


func test_available_is_pure_and_matches_the_command() -> void:
	_give({&"wood": 12, &"stone": 4, &"fiber": 2})
	_place(NEAR_TILE, "workbench")
	var before: Dictionary = _state.to_dict()
	var list: Array = Crafting.available(_state, 1)
	assert_eq(_state.to_dict(), before, "available() changes nothing")
	for entry: Dictionary in list:
		var cmd: CraftCommand = CraftCommand.new(entry["recipe_id"])
		assert_eq(entry["craftable"], cmd.validate(_state).is_empty(), "%s craftable" % entry["recipe_id"])


func test_command_serialization() -> void:
	var cmd: CraftCommand = CraftCommand.new(&"arrow", 4)
	cmd.player_id = 1
	var restored: Command = CommandRegistry.from_dict(JSON.parse_string(JSON.stringify(cmd.to_dict())))
	if assert_true(restored is CraftCommand):
		var craft: CraftCommand = restored
		assert_eq([craft.recipe_id, craft.times, craft.player_id], [&"arrow", 4, 1])
		assert_eq(typeof(craft.recipe_id), TYPE_STRING_NAME)
		assert_eq(typeof(craft.times), TYPE_INT)
	var junk: Command = CommandRegistry.from_dict({"type": "craft", "player_id": 1,
			"args": {"recipe_id": 5, "times": "x"}})
	assert_eq(junk.validate(_state), "unknown recipe")

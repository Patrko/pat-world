class_name CraftCommand
extends Command
## Crafts recipe `recipe_id` `times` times (SPEC 4.6; rules in Crafting).
##
## Rejected when (Crafting.check()): the player is unknown, fainted or at 0 HP; the
## recipe is unknown or locked; `times` is not 1..Crafting.MAX_TIMES; the station is
## not in range; an input is short; the outputs would not fit once the inputs are
## removed.
##
## Applied atomically: removes every input x times and adds output_count x times of
## the output. Emits `item_crafted` {recipe_id, times} and `inventory_changed`, then
## min(times x Progression.CRAFT_XP_PER_CRAFT, Progression.CRAFT_XP_MAX_PER_COMMAND) XP
## (Progression.add_xp: `xp_gained` {amount, source: "craft"}, level-ups).

const TYPE: StringName = &"craft"

var recipe_id: StringName = &""
var times: int = 1


func _init(p_recipe_id: StringName = &"", p_times: int = 1) -> void:
	recipe_id = p_recipe_id
	times = p_times


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	return Crafting.check(state, player_id, recipe_id, times)


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var recipe: RecipeDef = ContentDB.recipe(recipe_id)
	Crafting.remove_inputs(player.inventory, recipe, times)
	player.inventory.add(recipe.output, recipe.output_count * times)
	var events: Array[GameEvent] = [
		GameEvent.new(&"item_crafted", {"recipe_id": recipe_id, "times": times}, player_id),
		GameEvent.new(&"inventory_changed", {}, player_id),
	]
	var xp: int = mini(times * Progression.CRAFT_XP_PER_CRAFT, Progression.CRAFT_XP_MAX_PER_COMMAND)
	events.append_array(Progression.add_xp(state, player_id, xp, Progression.SOURCE_CRAFT))
	return events


func _args_to_dict() -> Dictionary:
	return {"recipe_id": String(recipe_id), "times": times}


func _args_from_dict(args: Dictionary) -> void:
	recipe_id = SerialUtil.to_string_name(args.get("recipe_id"))
	times = SerialUtil.to_int(args.get("times"), 0)

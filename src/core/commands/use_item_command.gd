class_name UseItemCommand
extends Command
## Uses (consumes) one item from inventory slot `slot`: food restores hunger
## (ItemDef.food_value), bandages and potions restore HP (heal_value), both capped at
## the maximum. The use delay (ItemDef.use_ticks) is cosmetic for now.
##
## Rejected when: the player is unknown, fainted or at 0 HP; the slot is out of range
## or empty; the item restores neither hunger nor HP ("not usable").
## Emits `item_used` {slot, item_id, hunger, hp} (the new values) and
## `inventory_changed`, then what its buff (Buffs.give) or poison (FoodPoison) does.

const TYPE: StringName = &"use_item"

var slot: int = 0


func _init(p_slot: int = 0) -> void:
	slot = p_slot


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0:
		return "player fainted"
	if slot < 0 or slot >= Inventory.SIZE:
		return "slot out of range"
	var stack: ItemStack = player.inventory.get_slot(slot)
	if stack == null:
		return "slot empty"
	var def: ItemDef = ContentDB.item(stack.item_id)
	if def == null or not def.is_usable():
		return "not usable"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var used: ItemStack = player.inventory.take(slot, 1)
	var def: ItemDef = ContentDB.item(used.item_id)
	player.hunger = minf(player.hunger + def.food_value, SurvivalSystem.HUNGER_MAX)
	player.hp = mini(player.hp + def.heal_value, player.max_hp)
	var events: Array[GameEvent] = [
		GameEvent.new(&"item_used",
				{"slot": slot, "item_id": used.item_id, "hunger": player.hunger, "hp": player.hp}, player_id),
		GameEvent.new(&"inventory_changed", {}, player_id),
	]
	if not def.buff.is_empty():
		events.append_array(Buffs.give(player, def.buff, def.buff_ticks))
	if def.poison_ticks > 0:
		events.append_array(FoodPoison.apply(state, player, def.poison_ticks))
	return events


func _args_to_dict() -> Dictionary:
	return {"slot": slot}


func _args_from_dict(args: Dictionary) -> void:
	slot = SerialUtil.to_int(args.get("slot"), -1)

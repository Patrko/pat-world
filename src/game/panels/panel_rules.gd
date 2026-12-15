class_name PanelRules
extends RefCounted
## Open/close rules of the panels (task 10, SPEC 4.13): one panel open at a time, the
## world keeps running. Static and pure; PanelManager applies them.
##
## - `inventory` (Tab / I) toggles the inventory; it also closes an open chest (whose
##   panel already shows the inventory); from the crafting panel it switches over.
## - `crafting` (C) toggles the crafting panel, switching over from any other panel.
## - `character` (K, task 17b) toggles the character panel the same way.
## - `pause` (Esc) closes the open panel. With nothing open it is not handled (left for
##   the pause menu, task 21).
## - A chest opened by the player (chest_opened) replaces whatever is open. The chest
##   panel closes when the chest is gone or its tile centre is farther than
##   Building.CONTAINER_RANGE_PX from the player's feet (ContainerMoveCommand's range),
##   or the player is gone.
## - A command_rejected reason is shown as a toast only for the commands panels send
##   (PANEL_COMMANDS), with its first letter capitalized.

const NONE: StringName = &""
const INVENTORY: StringName = &"inventory"
const CRAFTING: StringName = &"crafting"
const CHEST: StringName = &"chest"
const CHARACTER: StringName = &"character"

const ACTION_INVENTORY: StringName = &"inventory"
const ACTION_CRAFTING: StringName = &"crafting"
const ACTION_CHARACTER: StringName = &"character"
const ACTION_CLOSE: StringName = &"pause"
## Input actions the panel manager listens to, in check order.
const ACTIONS: Array[StringName] = [ACTION_INVENTORY, ACTION_CRAFTING, ACTION_CHARACTER, ACTION_CLOSE]

## Command types the panels send; their rejections are shown as toasts.
const PANEL_COMMANDS: Array[StringName] = [
	MoveItemCommand.TYPE, SplitStackCommand.TYPE, DropItemCommand.TYPE, ContainerMoveCommand.TYPE,
	CraftCommand.TYPE, EquipCommand.TYPE, UnequipCommand.TYPE, SpendStatPointCommand.TYPE,
	AssignSkillCommand.TYPE,
]


## True when `action` does something with panel `open` (NONE = nothing open).
static func handles(open: StringName, action: StringName) -> bool:
	match action:
		ACTION_INVENTORY, ACTION_CRAFTING, ACTION_CHARACTER:
			return true
		ACTION_CLOSE:
			return open != NONE
	return false


## The panel open after `action` with `open` open (see the class comment).
static func after_action(open: StringName, action: StringName) -> StringName:
	match action:
		ACTION_INVENTORY:
			return NONE if open == INVENTORY or open == CHEST else INVENTORY
		ACTION_CRAFTING:
			return NONE if open == CRAFTING else CRAFTING
		ACTION_CHARACTER:
			return NONE if open == CHARACTER else CHARACTER
		ACTION_CLOSE:
			return NONE
	return open


## True when the chest panel for the chest on `tile` must close for `player_id`.
static func chest_should_close(state: GameState, player_id: int, tile: Vector2i) -> bool:
	if state == null or not state.players.has(player_id):
		return true
	if state.world.container_at(tile) == null:
		return true
	return not Building.container_in_range(state.players[player_id].position, tile)


## Toast text for a rejected `command` (type name) with `reason`, or "" (no toast).
static func toast_text(command: StringName, reason: String) -> String:
	if not PANEL_COMMANDS.has(command) or reason.is_empty():
		return ""
	return CraftingModel.reason_text(reason)

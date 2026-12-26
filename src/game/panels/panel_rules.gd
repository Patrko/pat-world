class_name PanelRules
extends RefCounted
## Open/close rules of the panels (tasks 10, 17b, 19a; SPEC 4.13): one panel open at a
## time, the world keeps running. Static and pure; PanelManager applies them.
##
## - `inventory` (Tab / I) toggles the inventory; it also closes an open chest (whose
##   panel already shows the inventory); from any other panel it switches over.
## - `crafting` (C) toggles the crafting panel, switching over from any other panel.
## - `character` (K, task 17b), `quests` (J) and `map` (M, task 19a) toggle their
##   panels the same way.
## - `build_menu` (B, SPEC 11.5) toggles the build menu the same way.
## - `pause` (Esc) closes the open panel. With nothing open it is not handled (left for
##   the pause menu, task 21).
## - A chest opened by the player (chest_opened), a dialogue (dialogue_opened) and a
##   shop (shop_opened) replace whatever is open. A panel replacing the dialogue box
##   (or Esc) ends the conversation: ends_dialogue() -> CloseDialogueCommand, unless
##   the state already ended it.
## - The chest panel closes when the chest is gone or its tile centre is farther than
##   Building.CONTAINER_RANGE_PX from the player's feet (ContainerMoveCommand's range),
##   or the player is gone. The dialogue box closes when the player's dialogue ended in
##   the state (dialogue_closed). The shop closes when the NPC is gone or farther than
##   Npcs.DIALOGUE_RANGE_PX (Trading's range), or the player is gone or fainted.
## - A command_rejected reason is shown as a toast only for the commands panels send
##   (PANEL_COMMANDS), with its first letter capitalized.
## - Placement (panel_position()): the dialogue box sits at the bottom of the screen,
##   DIALOGUE_BOTTOM px up (over the HUD hotbar), centred; the map is centred on the
##   whole screen; every other panel is centred in the area above the HUD hotbar
##   (`bottom_reserve`). Never closer than `gap` px to the top and left edges.

const NONE: StringName = &""
const INVENTORY: StringName = &"inventory"
const CRAFTING: StringName = &"crafting"
const CHEST: StringName = &"chest"
const CHARACTER: StringName = &"character"
const DIALOGUE: StringName = &"dialogue"
const SHOP: StringName = &"shop"
const QUESTS: StringName = &"quests"
const MAP: StringName = &"map"
const BUILD: StringName = &"build"

const ACTION_INVENTORY: StringName = &"inventory"
const ACTION_CRAFTING: StringName = &"crafting"
const ACTION_CHARACTER: StringName = &"character"
const ACTION_QUESTS: StringName = &"quests"
const ACTION_MAP: StringName = &"map"
const ACTION_BUILD: StringName = &"build_menu"
const ACTION_CLOSE: StringName = &"pause"
## Input actions the panel manager listens to, in check order.
const ACTIONS: Array[StringName] = [ACTION_INVENTORY, ACTION_CRAFTING, ACTION_CHARACTER, ACTION_QUESTS,
		ACTION_MAP, ACTION_BUILD, ACTION_CLOSE]
## Toggle action -> the panel it opens.
const TOGGLES: Dictionary[StringName, StringName] = {
	ACTION_CRAFTING: CRAFTING,
	ACTION_CHARACTER: CHARACTER,
	ACTION_QUESTS: QUESTS,
	ACTION_MAP: MAP,
	ACTION_BUILD: BUILD,
}

## Command types the panels send; their rejections are shown as toasts.
const PANEL_COMMANDS: Array[StringName] = [
	MoveItemCommand.TYPE, SplitStackCommand.TYPE, DropItemCommand.TYPE, ContainerMoveCommand.TYPE,
	CraftCommand.TYPE, EquipCommand.TYPE, UnequipCommand.TYPE, SpendStatPointCommand.TYPE,
	AssignSkillCommand.TYPE, DialogueChoiceCommand.TYPE, TradeCommand.TYPE, TrackQuestCommand.TYPE,
	GiveGiftCommand.TYPE,
]
## The dialogue box's bottom edge above the screen's (Hud.MARGIN, like the hotbar).
const DIALOGUE_BOTTOM: int = 4


## True when `action` does something with panel `open` (NONE = nothing open).
static func handles(open: StringName, action: StringName) -> bool:
	if action == ACTION_INVENTORY or TOGGLES.has(action):
		return true
	if action == ACTION_CLOSE:
		return open != NONE
	return false


## The panel open after `action` with `open` open (see the class comment).
static func after_action(open: StringName, action: StringName) -> StringName:
	if action == ACTION_INVENTORY:
		return NONE if open == INVENTORY or open == CHEST else INVENTORY
	if TOGGLES.has(action):
		return NONE if open == TOGGLES[action] else TOGGLES[action]
	if action == ACTION_CLOSE:
		return NONE
	return open


## True when switching from panel `from` to `to` ends the conversation (the dialogue
## box goes away while the state may still hold the dialogue).
static func ends_dialogue(from: StringName, to: StringName) -> bool:
	return from == DIALOGUE and to != DIALOGUE


## True when switching from panel `from` to `to` ends the trade: the trade window goes away
## while the state still holds the open shop.
static func ends_trade(state: GameState, player_id: int, from: StringName, to: StringName) -> bool:
	if from != SHOP or to == SHOP or state == null or not state.players.has(player_id):
		return false
	return state.players[player_id].trading_npc != 0


## True when the chest panel for the chest on `tile` must close for `player_id`.
static func chest_should_close(state: GameState, player_id: int, tile: Vector2i) -> bool:
	if state == null or not state.players.has(player_id):
		return true
	if state.world.container_at(tile) == null:
		return true
	return not Building.container_in_range(state.players[player_id].position, tile)


## True when the dialogue box must close: `player_id` is gone or talks to nobody.
static func dialogue_should_close(state: GameState, player_id: int) -> bool:
	if state == null or not state.players.has(player_id):
		return true
	return state.players[player_id].dialogue_npc == 0


## True when the shop of NPC entity `npc_entity_id` must close for `player_id`.
static func shop_should_close(state: GameState, player_id: int, npc_entity_id: int) -> bool:
	if state == null or not state.players.has(player_id):
		return true
	var player: PlayerState = state.players[player_id]
	var entity: EntityState = Npcs.npc_entity(state, npc_entity_id)
	if entity == null or player.fainted or Trading.shop_of(state, npc_entity_id) == null:
		return true
	return not Npcs.in_dialogue_range(player, entity)


## Top-left of `panel` with size `fitted` on a `screen` (class comment).
static func panel_position(panel: StringName, screen: Vector2i, fitted: Vector2i, bottom_reserve: int,
		gap: int) -> Vector2i:
	var x: int = maxi(floori((screen.x - fitted.x) / 2.0), gap)
	match panel:
		DIALOGUE:
			return Vector2i(x, maxi(screen.y - DIALOGUE_BOTTOM - fitted.y, gap))
		MAP:
			return Vector2i((Vector2(screen - fitted) / 2.0).floor()).maxi(0)
	return Vector2i(x, maxi(floori((screen.y - bottom_reserve - fitted.y) / 2.0), gap))


## Toast text for a rejected `command` (type name) with `reason`, or "" (no toast).
static func toast_text(command: StringName, reason: String) -> String:
	if not PANEL_COMMANDS.has(command) or reason.is_empty():
		return ""
	return CraftingModel.reason_text(reason)

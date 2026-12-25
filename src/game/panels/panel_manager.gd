class_name PanelManager
extends CanvasLayer
## The panels of the local player `player_id` (task 10, SPEC 4.13): inventory,
## crafting, chest and character (task 17b), and (task 19a) the dialogue box, the trade
## window, the quest log and the world map, one open at a time (rules in PanelRules);
## the world keeps running. On its own canvas layer above the HUD. View only: reads the
## state, turns slot input into commands (SlotActions) and submits them to GameServer.
##
## Keys (_input, before the GUI so Tab never moves focus): `inventory` (Tab / I),
## `crafting` (C), `character` (K), `quests` (J), `map` (M), `pause` (Esc) per
## PanelRules; Esc with nothing open is left alone (the pause menu takes it, task 21;
## while it is open `suspended` makes the manager ignore all input). Hotbar keys 1-8 over a slot put its
## stack into that hotbar slot (consumed only then; otherwise PlayerController selects
## the hotbar slot as usual).
##
## Dialogue (task 19a): dialogue_opened for this player opens the dialogue box (over
## the HUD hotbar), dialogue_node restarts its text, dialogue_closed (or the state's
## dialogue ending) closes it. While it is open, E and Space (keys only; a click goes to
## the box) complete the typing text, and the hotbar keys 1-8 pick a choice (both
## consumed, so the controller never sees them). Esc, or another panel replacing it,
## ends the conversation with a CloseDialogueCommand (PanelRules.ends_dialogue()).
## shop_opened opens the trade window for that NPC; it closes by itself when the NPC is
## gone or out of trade range (PanelRules.shop_should_close()). However it closes, a
## CloseShopCommand tells the NPC that the trade is over (PanelRules.ends_trade()).
## In the character panel, Q / R (`skill_1` / `skill_2`) assign the picked or hovered
## skill to that slot (consumed only then).
##
## Mouse (slots report through their panel): left-drag a stack (DRAG_THRESHOLD_PX) and
## release it over a slot (move / merge / swap), over the panel (cancel) or outside the
## panel (drop on the ground); during the drag the icon follows the mouse, the source
## slot is faded and a valid target slot shows the highlight frame. A click without a
## drag (SlotActions.click_command: unequips an equipment slot) and a right-click
## (SlotActions.right_click_command: equip / unequip / split) send their command.
## Hovering a stack shows its tooltip beside the slot. While a panel is open a
## full-screen catcher takes every other click and the wheel, so they never reach the
## world; panel_changed lets the main scene block the controller's actions too.
##
## A chest opens on chest_opened for this player and closes by itself when the chest
## is gone or out of range. command_rejected reasons of panel commands show as a toast
## (HudMessage, SmallPanel) above the HUD hotbar (above the dialogue box while it is
## open) for TOAST_SECONDS.
##
## The open panel is re-bound once per simulation tick. `state_override` (the gallery)
## shows a sample state instead of GameServer.state; commands are then only emitted
## (command_sent), not submitted. Dev captures run with GUI input disabled, so
## stage_mouse() / stage_hover() / begin_drag() stage the pointer, a hover and a drag.

signal panel_changed(panel: StringName)
## Every command a panel action sends, before it is submitted.
signal command_sent(cmd: Command)

## Canvas layer: above the HUD (5), below the debug overlay (10).
const LAYER: int = 6
## Mouse travel (screen pixels) that turns a press on a stack into a drag.
const DRAG_THRESHOLD_PX: float = 3.0
const TOAST_SECONDS: float = 2.0
## Kept free at the bottom of the screen for the HUD hotbar: Hud.MARGIN (4) + the
## hotbar's height (28 since task 23d, Q/R key letters included; was 36) + GAP, with
## room to spare.
const BOTTOM_RESERVE: int = 42
const GAP: int = 2
## Where the pointer holds a dragged stack (from the icon's top-left): near the corner,
## so the 6x7 cursor never covers the count in the lower right.
const DRAG_ICON_OFFSET: Vector2 = Vector2(4, 4)
const CURSOR: Texture2D = preload("res://assets/placeholder/ui/cursor.png")
const ITEM_SLOT_SCENE: PackedScene = preload("res://src/game/ui/item_slot.tscn")

@export var player_id: int = GameServer.local_player_id
## State to show instead of GameServer.state (gallery); commands are not submitted.
var state_override: GameState = null
## While true (the pause menu is open, task 21) every input event is left alone: no
## panel opens, closes or takes keys.
var suspended: bool = false

var root: Control = null
var inventory_panel: InventoryPanel = null
var crafting_panel: CraftingPanel = null
var chest_panel: ChestPanel = null
var character_panel: CharacterPanel = null
var dialogue_box: DialogueBox = null
var shop_panel: ShopPanel = null
var quest_panel: QuestLogPanel = null
var map_panel: MapPanel = null
## The build menu (SPEC 11.5); it gets the keys while it is open.
var build_panel: BuildMenuPanel = null
var tooltip: ItemTooltip = null
var toast: HudMessage = null
## The dragged stack under the mouse.
var drag_icon: ItemSlot = null
## Cursor sprite at the staged mouse position (dev captures only).
var staged_cursor: TextureRect = null

var _open: StringName = PanelRules.NONE
var _chest_tile: Vector2i = Vector2i.ZERO
var _hovered: PanelSlot = null
var _press_slot: PanelSlot = null
var _press_point: Vector2 = Vector2.ZERO
var _drag_from: PanelSlot = null
var _drop_target: PanelSlot = null
var _staged_mouse: Vector2 = Vector2.ZERO
var _mouse_staged: bool = false
## Pointer position from the last mouse event (viewport pixels, like the GUI uses).
var _pointer: Vector2 = Vector2.ZERO
var _pointer_known: bool = false
var _last_tick: int = -1
var _toast_left: float = 0.0


func _init() -> void:
	name = "Panels"
	layer = LAYER
	root = Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	inventory_panel = InventoryPanel.new()
	crafting_panel = CraftingPanel.new()
	chest_panel = ChestPanel.new()
	character_panel = CharacterPanel.new()
	dialogue_box = DialogueBox.new()
	shop_panel = ShopPanel.new()
	quest_panel = QuestLogPanel.new()
	map_panel = MapPanel.new()
	build_panel = BuildMenuPanel.new()
	for panel: GamePanel in _panels():
		panel.visible = false
		panel.slot_input.connect(_on_slot_input)
		panel.hover_changed.connect(_on_hover_changed)
		panel.command_requested.connect(_send)
		root.add_child(panel)
	tooltip = ItemTooltip.new()
	tooltip.visible = false
	add_child(tooltip)
	toast = HudMessage.new()
	toast.name = "Toast"
	toast.visible = false
	add_child(toast)
	drag_icon = ITEM_SLOT_SCENE.instantiate() as ItemSlot
	drag_icon.name = "DragIcon"
	drag_icon.framed = false
	drag_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_icon.visible = false
	add_child(drag_icon)
	staged_cursor = TextureRect.new()
	staged_cursor.name = "StagedCursor"
	staged_cursor.texture = CURSOR
	staged_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	staged_cursor.visible = false
	add_child(staged_cursor)


func _ready() -> void:
	for panel: GamePanel in _panels():
		panel.player_id = player_id
	GameServer.chest_opened.connect(_on_chest_opened)
	GameServer.command_rejected.connect(_on_command_rejected)
	GameServer.dialogue_opened.connect(_on_dialogue_opened)
	GameServer.dialogue_node.connect(_on_dialogue_node)
	GameServer.dialogue_closed.connect(_on_dialogue_closed)
	GameServer.shop_opened.connect(_on_shop_opened)


func _exit_tree() -> void:
	if GameServer.chest_opened.is_connected(_on_chest_opened):
		GameServer.chest_opened.disconnect(_on_chest_opened)
		GameServer.command_rejected.disconnect(_on_command_rejected)
		GameServer.dialogue_opened.disconnect(_on_dialogue_opened)
		GameServer.dialogue_node.disconnect(_on_dialogue_node)
		GameServer.dialogue_closed.disconnect(_on_dialogue_closed)
		GameServer.shop_opened.disconnect(_on_shop_opened)


## The open panel (PanelRules.NONE / INVENTORY / CRAFTING / CHEST / CHARACTER /
## DIALOGUE / SHOP / QUESTS / MAP / BUILD).
func open_panel() -> StringName:
	return _open


## Tile of the open chest (meaningful while the chest panel is open).
func chest_tile() -> Vector2i:
	return _chest_tile


## Opens the inventory, crafting, character, quest log or map panel (closing any
## other); CHEST / SHOP reopen the last chest / shop, DIALOGUE the player's dialogue.
func open(panel: StringName) -> void:
	match panel:
		PanelRules.CHEST:
			open_chest(_chest_tile)
		PanelRules.SHOP:
			open_shop(shop_panel.npc())
		PanelRules.DIALOGUE:
			open_dialogue()
		_:
			_set_open(panel)


## Opens the dialogue box for the player's open dialogue (closing any other panel);
## ignored when the player talks to nobody.
func open_dialogue() -> void:
	var state: GameState = current_state()
	if PanelRules.dialogue_should_close(state, player_id):
		return
	if _open == PanelRules.DIALOGUE:
		_bind(state)
	else:
		_set_open(PanelRules.DIALOGUE)


## Opens the trade window for NPC entity `npc_entity_id` (closing any other panel);
## ignored when it has no shop or is out of range.
func open_shop(npc_entity_id: int) -> void:
	var state: GameState = current_state()
	if PanelRules.shop_should_close(state, player_id, npc_entity_id):
		return
	shop_panel.set_npc(npc_entity_id)
	if _open == PanelRules.SHOP:
		_bind(state)
	else:
		shop_panel.start()
		_set_open(PanelRules.SHOP)


## Opens the chest panel for the chest on `tile` (closing any other); ignored when
## there is no chest there.
func open_chest(tile: Vector2i) -> void:
	var state: GameState = current_state()
	if state == null or state.world.container_at(tile) == null:
		return
	_chest_tile = tile
	chest_panel.set_chest(state, tile)
	if _open == PanelRules.CHEST:
		_cancel_drag()
		_hovered = null
		_bind(state)
	else:
		_set_open(PanelRules.CHEST)


func close() -> void:
	_set_open(PanelRules.NONE)


## GameServer.state is another object now (a co-op resync): every panel lets go of the old
## one, and the open one shows the new, or closes when what it showed is gone.
func rebind() -> void:
	var state: GameState = current_state()
	if state == null:
		return
	_cancel_drag()
	for panel: GamePanel in [character_panel, crafting_panel, dialogue_box]:
		panel.bind(state)
	if _open == PanelRules.CHEST:
		if state.world.container_at(_chest_tile) == null:
			close()
		else:
			chest_panel.set_chest(state, _chest_tile)
	if _open != PanelRules.NONE:
		_bind(state)


## The state shown: state_override, else GameServer.state.
func current_state() -> GameState:
	return state_override if state_override != null else GameServer.state


## The open panel's node, or null.
func current_panel() -> GamePanel:
	match _open:
		PanelRules.INVENTORY:
			return inventory_panel
		PanelRules.CRAFTING:
			return crafting_panel
		PanelRules.CHEST:
			return chest_panel
		PanelRules.CHARACTER:
			return character_panel
		PanelRules.DIALOGUE:
			return dialogue_box
		PanelRules.SHOP:
			return shop_panel
		PanelRules.QUESTS:
			return quest_panel
		PanelRules.MAP:
			return map_panel
		PanelRules.BUILD:
			return build_panel
	return null


## Shows `text` in the toast for TOAST_SECONDS.
func show_toast(text: String) -> void:
	toast.set_text(text)
	toast.show()
	_toast_left = TOAST_SECONDS
	_layout_toast()


## Fixes the pointer at `point` (screen pixels) and shows the cursor there (dev captures
## and the gallery, where GUI input is disabled).
func stage_mouse(point: Vector2) -> void:
	_staged_mouse = point.round()
	_mouse_staged = true
	staged_cursor.position = _staged_mouse
	staged_cursor.show()


## Hovers the open panel's slot showing `ref` (tooltip), as if the mouse were over it.
func stage_hover(ref: SlotRef) -> void:
	var panel: GamePanel = current_panel()
	_hovered = null if panel == null else panel.find_slot(ref)
	_update_tooltip()


## Starts dragging the stack of the open panel's slot `ref` (no-op when it cannot be
## dragged). The mouse drives it from then on (or stage_mouse()).
func begin_drag(ref: SlotRef) -> void:
	var panel: GamePanel = current_panel()
	var slot: PanelSlot = null if panel == null else panel.find_slot(ref)
	if slot == null or not SlotActions.can_drag(current_state(), player_id, ref):
		return
	_cancel_drag()
	_drag_from = slot
	slot.drag_source = true
	drag_icon.set_item(ItemInfo.icon_of(slot.stack.item_id), slot.stack.count)
	drag_icon.show()
	tooltip.hide()
	_update_drag(_mouse())


## Ends the drag at `point`: the command for the slot there, a drop outside the panel,
## nothing over the panel. Returns the command sent (null = none).
func finish_drag(point: Vector2) -> Command:
	var panel: GamePanel = current_panel()
	if _drag_from == null or panel == null:
		_cancel_drag()
		return null
	var state: GameState = current_state()
	var target: PanelSlot = panel.slot_at(point)
	var cmd: Command = null
	if target != null:
		cmd = SlotActions.drag_command(state, player_id, _drag_from.ref, target.ref)
	elif not panel.screen_rect().has_point(point):
		cmd = SlotActions.drop_command(state, player_id, _drag_from.ref)
	_cancel_drag()
	_send(cmd)
	return cmd


## True while a stack is being dragged.
func is_dragging() -> bool:
	return _drag_from != null


func _input(event: InputEvent) -> void:
	if suspended:
		return
	var mouse_event: InputEventMouse = event as InputEventMouse
	if mouse_event != null:
		_pointer = mouse_event.position
		_pointer_known = true
	for action: StringName in PanelRules.ACTIONS:
		if event.is_action_pressed(action):
			if action == PanelRules.ACTION_CLOSE and _open == PanelRules.DIALOGUE and dialogue_box.gifts_open():
				dialogue_box.close_gifts()
				get_viewport().set_input_as_handled()
			elif PanelRules.handles(_open, action):
				_apply(PanelRules.after_action(_open, action))
				get_viewport().set_input_as_handled()
			return
	if _open == PanelRules.DIALOGUE:
		_dialogue_input(event)
		return
	if _open == PanelRules.BUILD:
		if build_panel.handle_key(event):
			get_viewport().set_input_as_handled()
		return
	if _open == PanelRules.CHARACTER and character_panel.wants_skill_keys():
		for i: int in PlayerController.SKILL_ACTIONS.size():
			if event.is_action_pressed(PlayerController.SKILL_ACTIONS[i]):
				character_panel.assign_picked(i)
				get_viewport().set_input_as_handled()
				return
	if _open == PanelRules.NONE or _hovered == null or _drag_from != null:
		return
	for i: int in PlayerController.HOTBAR_ACTIONS.size():
		if event.is_action_pressed(PlayerController.HOTBAR_ACTIONS[i]):
			_send(SlotActions.hotbar_command(current_state(), player_id, _hovered.ref, i))
			get_viewport().set_input_as_handled()
			return


## While the dialogue box is open: E / Space keys complete the text (or tell about the
## hearts), 1-8 pick a choice or a gift. Esc in the gifts goes back to the choices.
func _dialogue_input(event: InputEvent) -> void:
	if event is InputEventKey and (event.is_action_pressed(&"interact") or event.is_action_pressed(&"attack")):
		dialogue_box.press_interact()
		get_viewport().set_input_as_handled()
		return
	for i: int in PlayerController.HOTBAR_ACTIONS.size():
		if event.is_action_pressed(PlayerController.HOTBAR_ACTIONS[i]):
			dialogue_box.press_key(i)
			get_viewport().set_input_as_handled()
			return


func _process(delta: float) -> void:
	_update_toast(delta)
	var state: GameState = current_state()
	if _open == PanelRules.NONE or state == null:
		return
	if _should_close(state):
		close()
		return
	if state.tick != _last_tick:
		_bind(state)
	if _open == PanelRules.DIALOGUE:
		dialogue_box.advance(delta)
	elif _open == PanelRules.SHOP:
		shop_panel.advance(delta)
	if _drag_from != null:
		_update_drag(_mouse())
	_update_tooltip()


func _apply(panel: StringName) -> void:
	if panel == PanelRules.NONE:
		close()
	else:
		open(panel)


## True when the open chest / dialogue / shop must close (PanelRules).
func _should_close(state: GameState) -> bool:
	match _open:
		PanelRules.CHEST:
			return PanelRules.chest_should_close(state, player_id, _chest_tile)
		PanelRules.DIALOGUE:
			return PanelRules.dialogue_should_close(state, player_id)
		PanelRules.SHOP:
			return PanelRules.shop_should_close(state, player_id, shop_panel.npc())
	return false


func _set_open(panel: StringName) -> void:
	if panel == _open:
		return
	if PanelRules.ends_dialogue(_open, panel) and not PanelRules.dialogue_should_close(current_state(), player_id):
		var leave: CloseDialogueCommand = CloseDialogueCommand.new()
		leave.player_id = player_id
		_send(leave)
	if PanelRules.ends_trade(current_state(), player_id, _open, panel):
		var close_shop: CloseShopCommand = CloseShopCommand.new()
		close_shop.player_id = player_id
		_send(close_shop)
	_cancel_drag()
	_hovered = null
	character_panel.reset_input()
	_open = panel
	for node: GamePanel in _panels():
		node.visible = node == current_panel()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE if panel == PanelRules.NONE else Control.MOUSE_FILTER_STOP
	tooltip.hide()
	var state: GameState = current_state()
	if panel != PanelRules.NONE and state != null:
		_bind(state)
	panel_changed.emit(panel)


## Binds the open panel to `state` and places it (PanelRules.panel_position(): centred
## above the HUD hotbar; the dialogue box over it, the map on the whole screen).
func _bind(state: GameState) -> void:
	_last_tick = state.tick
	var panel: GamePanel = current_panel()
	if panel == null:
		return
	panel.bind(state)
	var fitted: Vector2i = Vector2i(panel.get_combined_minimum_size())
	panel.size = Vector2(fitted)
	panel.position = Vector2(PanelRules.panel_position(_open, _screen_size(), fitted, BOTTOM_RESERVE, GAP))


func _update_drag(point: Vector2) -> void:
	drag_icon.position = (point - DRAG_ICON_OFFSET).round()
	var panel: GamePanel = current_panel()
	var target: PanelSlot = null if panel == null else panel.slot_at(point)
	if target != null and SlotActions.drag_command(current_state(), player_id, _drag_from.ref, target.ref) == null:
		target = null
	if target == _drop_target:
		return
	if _drop_target != null:
		_drop_target.drop_target = false
	_drop_target = target
	if _drop_target != null:
		_drop_target.drop_target = true


func _cancel_drag() -> void:
	if _drag_from != null:
		_drag_from.drag_source = false
	if _drop_target != null:
		_drop_target.drop_target = false
	_drag_from = null
	_drop_target = null
	_press_slot = null
	drag_icon.hide()


func _update_tooltip() -> void:
	if _drag_from != null or _hovered == null or _hovered.stack == null or not _hovered.is_visible_in_tree():
		tooltip.hide()
		return
	tooltip.show_stack(_hovered.stack)
	var tip_size: Vector2i = Vector2i(tooltip.get_combined_minimum_size())
	tooltip.size = Vector2(tip_size)
	tooltip.position = Vector2(ItemInfo.tooltip_position(_hovered.screen_rect(), tip_size, _screen_size()))
	tooltip.show()


func _update_toast(delta: float) -> void:
	if not toast.visible:
		return
	_toast_left -= delta
	if _toast_left <= 0.0:
		toast.hide()
	else:
		_layout_toast()


func _layout_toast() -> void:
	var screen: Vector2i = _screen_size()
	var fitted: Vector2i = Vector2i(toast.get_combined_minimum_size())
	toast.size = Vector2(fitted)
	var y: int = screen.y - BOTTOM_RESERVE - fitted.y
	if _open == PanelRules.DIALOGUE:
		y = mini(y, int(dialogue_box.position.y) - GAP - fitted.y)
	toast.position = Vector2(floori((screen.x - fitted.x) / 2.0), y)


func _send(cmd: Command) -> void:
	if cmd == null:
		return
	command_sent.emit(cmd)
	if state_override == null:
		GameServer.submit(cmd)


## The pointer: staged, else the last mouse event's position (so pushed events drive
## drags like real ones), else the viewport's mouse position.
func _mouse() -> Vector2:
	if _mouse_staged:
		return _staged_mouse
	return _pointer if _pointer_known else root.get_global_mouse_position()


## The viewport size; outside the tree (tests) the project's viewport size.
func _screen_size() -> Vector2i:
	if root.is_inside_tree():
		return Vector2i(root.get_viewport_rect().size)
	var width: int = ProjectSettings.get_setting("display/window/size/viewport_width", 480)
	var height: int = ProjectSettings.get_setting("display/window/size/viewport_height", 270)
	return Vector2i(width, height)


func _panels() -> Array[GamePanel]:
	return [inventory_panel, crafting_panel, chest_panel, character_panel, dialogue_box, shop_panel, quest_panel,
			map_panel, build_panel]


func _on_slot_input(slot: PanelSlot, event: InputEvent) -> void:
	var mouse_button: InputEventMouseButton = event as InputEventMouseButton
	if mouse_button != null:
		if mouse_button.button_index == MOUSE_BUTTON_LEFT:
			if mouse_button.pressed:
				_press_slot = slot if SlotActions.can_drag(current_state(), player_id, slot.ref) else null
				_press_point = _mouse()
			elif _drag_from != null:
				finish_drag(_mouse())
			else:
				if _press_slot == slot:
					_send(SlotActions.click_command(current_state(), player_id, slot.ref))
				_press_slot = null
		elif mouse_button.button_index == MOUSE_BUTTON_RIGHT and mouse_button.pressed and _drag_from == null:
			_send(SlotActions.right_click_command(current_state(), player_id, slot.ref))
		slot.accept_event()
	elif event is InputEventMouseMotion and _press_slot != null and _drag_from == null:
		if _mouse().distance_to(_press_point) >= DRAG_THRESHOLD_PX:
			begin_drag(_press_slot.ref)


func _on_hover_changed(slot: PanelSlot, inside: bool) -> void:
	if inside:
		_hovered = slot
	elif _hovered == slot:
		_hovered = null


func _on_chest_opened(opened_player_id: int, tile: Vector2i) -> void:
	if opened_player_id == player_id:
		open_chest(tile)


func _on_dialogue_opened(opened_player_id: int, _npc: int, _npc_id: StringName, _node: StringName) -> void:
	if opened_player_id == player_id:
		open_dialogue()


func _on_dialogue_node(changed_player_id: int, _npc: int, _npc_id: StringName, _node: StringName) -> void:
	if changed_player_id != player_id or _open != PanelRules.DIALOGUE:
		return
	_bind(current_state())
	dialogue_box.restart()


func _on_dialogue_closed(closed_player_id: int, _npc: int) -> void:
	if closed_player_id == player_id and _open == PanelRules.DIALOGUE:
		close()


func _on_shop_opened(opened_player_id: int, npc: int, _shop: StringName) -> void:
	if opened_player_id == player_id:
		open_shop(npc)


func _on_command_rejected(rejected_player_id: int, command: StringName, reason: String) -> void:
	if rejected_player_id != player_id:
		return
	var text: String = PanelRules.toast_text(command, reason)
	if not text.is_empty():
		show_toast(text)

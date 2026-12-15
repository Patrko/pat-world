extends "res://src/game/dev/panel_preview.gd"
## Dev check (task 10): the panels in the real game, driven only by input events pushed
## into the viewport (mouse and keys, viewport pixels), the way real input reaches them.
## Run from the project root:
##   tools/godot.sh --headless --path . res://src/game/dev/panel_input_check.tscn
## Stages the panel_preview.gd world (chest right of the player, workbench, campfire,
## stocked inventory; `panel` = "chest" opens the chest with a real InteractCommand),
## then checks, waiting a few simulation ticks after each step:
## 1 drag chest slot 0 (wood 50) onto empty backpack slot 18 (ContainerMoveCommand);
## 2 right-click slot 18: split in half (SplitStackCommand);
## 3 hover slot 18, press 4: its stack swaps into hotbar slot 3 (MoveItemCommand);
## 4 drag hotbar slot 3 out of the panel: dropped on the ground (DropItemCommand);
## 5 Esc closes; Tab opens the inventory, C switches to crafting; the controller's
##   actions are blocked while a panel is open;
## 6 click "Craft x1" on the torch: crafted (CraftCommand);
## 7 the player walks out of range: the chest panel closes by itself; a container move
##   into the far chest is rejected and the toast shows the reason.
## Prints one line per check; exit code 0 when all pass, 1 otherwise.

const SETTLE_TICKS: int = 3
const TIMEOUT_MSEC: int = 60000
const TORCH: StringName = &"torch"
const SPLIT_SLOT: int = 18
const HOTBAR_KEY: int = 3
## A point outside every panel (top middle of the screen, below the HUD panels).
const OUTSIDE: Vector2 = Vector2(240, 30)
## How far the player is moved to leave the chest's range.
const AWAY: Vector2 = Vector2(-96, 0)

var _failures: int = 0


func _ready() -> void:
	panel = "chest"
	super()
	if _main != null:
		_run()


## The base scene's capture staging is not used here.
func _process(_delta: float) -> void:
	pass


func _run() -> void:
	var started: int = Time.get_ticks_msec()
	var panels: PanelManager = _main.get("panels") as PanelManager
	var controller: PlayerController = _main.get("controller") as PlayerController
	var state: GameState = GameServer.state
	var player: PlayerState = state.players[1]
	while panels.open_panel() != PanelRules.CHEST:
		if Time.get_ticks_msec() - started > TIMEOUT_MSEC:
			_check(false, "chest opened by InteractCommand")
			_finish()
			return
		await get_tree().process_frame
	await _frames(2)
	_check(true, "chest opened by InteractCommand")
	_check(controller.actions_blocked, "controller actions blocked while a panel is open")
	var chest: Inventory = state.world.container_at(_chest_tile)
	var wood_before: int = player.inventory.count_of(&"wood")

	# 1: drag chest slot 0 -> backpack slot 18.
	_drag(panels, SlotRef.chest_slot(_chest_tile, DRAG_FROM), _slot_center(panels, SlotRef.player_slot(DRAG_TO)))
	await _ticks(SETTLE_TICKS)
	var moved: ItemStack = player.inventory.get_slot(DRAG_TO)
	_check(moved != null and moved.item_id == &"wood" and moved.count == 50 and chest.get_slot(DRAG_FROM) == null,
			"drag chest -> backpack moves the stack")

	# 2: right-click splits.
	_click(_slot_center(panels, SlotRef.player_slot(SPLIT_SLOT)), MOUSE_BUTTON_RIGHT)
	await _ticks(SETTLE_TICKS)
	var half: ItemStack = player.inventory.get_slot(SPLIT_SLOT)
	_check(half != null and half.count == 25 and player.inventory.count_of(&"wood") == wood_before + 50,
			"right-click splits the stack in half")

	# 3: hover + number key -> hotbar slot.
	var displaced: ItemStack = player.inventory.get_slot(HOTBAR_KEY)
	_motion(_slot_center(panels, SlotRef.player_slot(SPLIT_SLOT)), 0)
	await _frames(1)
	_key(KEY_1 + HOTBAR_KEY)
	await _ticks(SETTLE_TICKS)
	var hotbar: ItemStack = player.inventory.get_slot(HOTBAR_KEY)
	var swapped: ItemStack = player.inventory.get_slot(SPLIT_SLOT)
	_check(hotbar != null and hotbar.item_id == &"wood" and hotbar.count == 25
			and swapped != null and swapped.item_id == displaced.item_id,
			"number key over a slot swaps it into the hotbar")

	# 4: drag out of the panel -> dropped.
	var wood_now: int = player.inventory.count_of(&"wood")
	_drag(panels, SlotRef.player_slot(HOTBAR_KEY), OUTSIDE)
	await _ticks(SETTLE_TICKS)
	_check(player.inventory.get_slot(HOTBAR_KEY) == null and player.inventory.count_of(&"wood") == wood_now - 25,
			"drag out of the panel drops the stack")

	# 5: keys.
	_key(KEY_ESCAPE)
	await _frames(1)
	_check(panels.open_panel() == PanelRules.NONE and not controller.actions_blocked, "Esc closes; actions unblocked")
	_key(KEY_TAB)
	await _frames(1)
	_check(panels.open_panel() == PanelRules.INVENTORY, "Tab opens the inventory")
	_key(KEY_C)
	await _frames(2)
	_check(panels.open_panel() == PanelRules.CRAFTING, "C switches to crafting")

	# 6: Craft x1 on the torch.
	var torches: int = player.inventory.count_of(TORCH)
	panels.crafting_panel.select(TORCH)
	await _frames(1)
	var button: Button = panels.crafting_panel.buttons[0]
	_check(not button.disabled, "torch craftable")
	_click(button.get_global_rect().get_center().floor(), MOUSE_BUTTON_LEFT)
	await _ticks(SETTLE_TICKS)
	_check(player.inventory.count_of(TORCH) > torches, "Craft x1 crafts")

	# 7: chest out of range closes; a rejection shows a toast.
	panels.open_chest(_chest_tile)
	await _frames(1)
	_check(panels.open_panel() == PanelRules.CHEST, "chest reopens in range")
	player.position += AWAY
	await _frames(2)
	_check(panels.open_panel() == PanelRules.NONE, "chest closes out of range")
	var far: ContainerMoveCommand = ContainerMoveCommand.new(ContainerMoveCommand.PLAYER, 0, _chest_tile, 15, -1)
	far.player_id = 1
	GameServer.submit(far)
	await _ticks(SETTLE_TICKS)
	_check(panels.toast.visible and panels.toast.text() == "Too far", "rejection toast \"%s\"" % panels.toast.text())
	_finish()


func _finish() -> void:
	print("panel_input_check: %s (%d failed)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(ok: bool, what: String) -> void:
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _slot_center(panels: PanelManager, ref: SlotRef) -> Vector2:
	var slot: PanelSlot = panels.current_panel().find_slot(ref)
	return Vector2(slot.screen_rect().position) + Vector2(9, 9)


## Press on `ref`'s slot, move in steps to `to`, release there.
func _drag(panels: PanelManager, ref: SlotRef, to: Vector2) -> void:
	var from: Vector2 = _slot_center(panels, ref)
	_motion(from, 0)
	_button(from, MOUSE_BUTTON_LEFT, true)
	for i: int in range(1, 5):
		_motion(from.lerp(to, i / 4.0).round(), MOUSE_BUTTON_MASK_LEFT)
	_button(to, MOUSE_BUTTON_LEFT, false)


func _click(at: Vector2, button: MouseButton) -> void:
	_motion(at, 0)
	_button(at, button, true)
	_button(at, button, false)


func _motion(at: Vector2, mask: int) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.button_mask = mask
	get_viewport().push_input(event, true)


func _button(at: Vector2, button: MouseButton, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = button
	event.pressed = pressed
	if pressed:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	get_viewport().push_input(event, true)


func _key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		get_viewport().push_input(event, true)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _ticks(count: int) -> void:
	var target: int = GameServer.state.tick + count
	while GameServer.state.tick < target:
		await get_tree().process_frame

class_name DebugOverlay
extends CanvasLayer
## Temporary debug text (task 6b): FPS, tick, day/clock/phase, HP/hunger/stamina,
## position and tile, interaction target, held item and the inventory. F3 toggles it;
## off by default since the HUD (task 7) shows the player's state, and placed below the
## HUD's stats panel. View only.

const TOGGLE_KEY: Key = KEY_F3
const MARGIN: int = 4
## Below the HUD stats panel (Hud.MARGIN + its height + a gap).
const TOP: int = 48
const WIDTH: int = 300

var label: Label = null


func _init() -> void:
	name = "DebugOverlay"
	layer = 10
	visible = false
	label = Label.new()
	label.name = "Text"
	label.theme_type_variation = &"LabelOutlined"
	label.position = Vector2(MARGIN, TOP)
	label.size = Vector2(WIDTH, 0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == TOGGLE_KEY:
		visible = not visible
		get_viewport().set_input_as_handled()


## Rewrites the text from `state` for player `player_id` (does nothing while hidden).
func refresh(state: GameState, player_id: int) -> void:
	if not visible or state == null or not state.players.has(player_id):
		return
	var p: PlayerState = state.players[player_id]
	var clock: ClockState = state.clock
	var lines: PackedStringArray = PackedStringArray()
	lines.append("FPS %d  tick %d" % [Engine.get_frames_per_second(), state.tick])
	lines.append("Day %d %02d:%02d %s" % [clock.day, clock.hour(), clock.minute(), clock.phase()])
	lines.append("HP %d/%d  Hunger %.1f  Stamina %.1f/%.0f%s" % [p.hp, p.max_hp, p.hunger, p.stamina,
			p.max_stamina, "  FAINTED" if p.fainted else ""])
	var tile: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(p.position))
	lines.append("Pos %.1f,%.1f  tile %d,%d" % [p.position.x, p.position.y, tile.x, tile.y])
	var target: Dictionary = Interaction.target(state, player_id)
	var target_tile: Vector2i = target["tile"]
	lines.append("Target %s %s @ %d,%d" % [target["kind"], target["id"], target_tile.x, target_tile.y])
	lines.append("Held [%d] %s" % [p.hotbar_index + 1, _stack_text(p.inventory.get_slot(p.hotbar_index))])
	var items: PackedStringArray = PackedStringArray()
	for i: int in Inventory.SIZE:
		var stack: ItemStack = p.inventory.get_slot(i)
		if stack != null:
			items.append(_stack_text(stack))
	lines.append("Inv: %s" % (", ".join(items) if not items.is_empty() else "empty"))
	label.text = "\n".join(lines)


static func _stack_text(stack: ItemStack) -> String:
	if stack == null:
		return "-"
	return "%s x%d" % [stack.item_id, stack.count]

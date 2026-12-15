extends Node
## Dev scene for the task 10 screenshots of the panels in the real game. Capture it
## windowed with the capture tool, e.g.
##   tools/godot.sh --path . -s tools/capture_scene.gd -- --scene=res://src/game/dev/panels_inventory.tscn --out=docs/screenshots/task10_inventory.png --delay=0.6
## panels_inventory.tscn, panels_crafting.tscn and panels_chest.tscn only differ in
## `panel`. Run normally (tools/godot.sh --path . --scene res://src/game/dev/panels_chest.tscn)
## it is a playable test bed: Tab/I, C, E on the chest, Esc.
##
## Before it instances main.tscn it stages a situation by writing GameServer.state
## directly. Dev only: views never do this. At noon, the player stands on an open
## patch near the spawn facing right, with a chest right of the feet tile (stocked),
## a workbench two tiles left and a campfire two tiles up (no furnace, so that group
## shows out of range); the inventory is stocked and a weapon and armor are equipped.
## Then, by `panel`:
## - inventory: the inventory panel, the pointer over the bow with its tooltip;
## - crafting: the crafting panel with the iron sword selected (iron bars short);
## - chest: E on the chest (a real InteractCommand -> chest_opened), then a drag of the
##   chest's wood over an empty backpack slot (staged: GUI input is off in captures).

const MAIN_SCENE: String = "res://main.tscn"
## [item_id, count] per inventory slot from 0; &"" = leave empty.
const INVENTORY: Array[Array] = [
	[&"stone_axe", 1], [&"stone_pickaxe", 1], [&"wood", 34], [&"stone", 21],
	[&"torch", 6], [&"cooked_meat", 4], [&"bandage", 3], [&"hoe", 1],
	[&"fiber", 17], [&"berries", 9], [&"coal", 5], [&"copper_ore", 7],
	[&"iron_bar", 2], [&"wheat_seeds", 12], [&"bow", 1], [&"arrow", 24],
	[&"wooden_shield", 1], [&"clay", 4],
]
const CHEST_ITEMS: Array[Array] = [
	[&"wood", 50], [&"stone", 30], [&"coal", 8], [&"copper_ore", 12],
	[&"raw_meat", 3], [&"wolf_pelt", 1], [&"slime_gel", 2], [&"iron_ore", 4],
]
const EQUIPMENT: Dictionary[StringName, StringName] = {&"weapon": &"iron_sword", &"armor": &"leather_armor"}
## Offsets from the player's feet tile.
const CHEST_OFFSET: Vector2i = Vector2i(1, 0)
const WORKBENCH_OFFSET: Vector2i = Vector2i(-2, 0)
const CAMPFIRE_OFFSET: Vector2i = Vector2i(0, -2)
## Free area around the feet tile (top-left offset, size) that must be open.
const AREA_OFFSET: Vector2i = Vector2i(-2, -2)
const AREA_SIZE: Vector2i = Vector2i(5, 4)
const HOVER_SLOT: int = 14
const CRAFT_RECIPE: StringName = &"iron_sword"
const DRAG_FROM: int = 0
const DRAG_TO: int = 18
## Pointer position inside a slot (from its top-left): hovering, and carrying a stack
## (the carried icon then sits exactly on the slot).
const POINTER_IN_SLOT: Vector2 = Vector2(12, 11)
const POINTER_DRAG: Vector2 = PanelManager.DRAG_ICON_OFFSET

@export_enum("inventory", "crafting", "chest") var panel: String = "inventory"

var _main: Node = null
var _staged: bool = false
var _chest_laid_out: bool = false
var _chest_tile: Vector2i = Vector2i.ZERO


func _ready() -> void:
	var state: GameState = GameServer.state
	if state == null or not state.players.has(1):
		push_error("panel_preview: no game running")
		return
	_stage(state, state.players[1])
	var packed: PackedScene = load(MAIN_SCENE) as PackedScene
	_main = packed.instantiate()
	add_child(_main)
	if panel == "chest":
		var interact: InteractCommand = InteractCommand.new(_chest_tile)
		interact.player_id = 1
		GameServer.submit(interact)


## Opens the panel, then one frame later (once its containers are laid out) stages
## the pointer, hover or drag.
func _process(_delta: float) -> void:
	if _staged or _main == null:
		return
	var panels: PanelManager = _main.get("panels") as PanelManager
	if panels == null:
		return
	match panel:
		"inventory":
			if panels.open_panel() != PanelRules.INVENTORY:
				panels.open(PanelRules.INVENTORY)
				return
			_point_at(panels, SlotRef.player_slot(HOVER_SLOT), POINTER_IN_SLOT)
			panels.stage_hover(SlotRef.player_slot(HOVER_SLOT))
		"crafting":
			if panels.open_panel() != PanelRules.CRAFTING:
				panels.open(PanelRules.CRAFTING)
				return
			panels.crafting_panel.select(CRAFT_RECIPE)
		"chest":
			if panels.open_panel() != PanelRules.CHEST or not _chest_laid_out:
				_chest_laid_out = panels.open_panel() == PanelRules.CHEST
				return
			_point_at(panels, SlotRef.player_slot(DRAG_TO), POINTER_DRAG)
			panels.begin_drag(SlotRef.chest_slot(_chest_tile, DRAG_FROM))
	_staged = true


## Stages the pointer over the open panel's slot `ref` (after the panel is laid out).
func _point_at(panels: PanelManager, ref: SlotRef, offset: Vector2) -> void:
	var slot: PanelSlot = panels.current_panel().find_slot(ref)
	if slot == null:
		return
	var rect: Rect2i = slot.screen_rect()
	panels.stage_mouse(Vector2(rect.position) + offset)


func _stage(state: GameState, player: PlayerState) -> void:
	state.clock.tick_in_day = ClockState.ticks_at(12, 0)
	var start: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(player.position))
	var path: Array[Vector2i] = DevPaths.plan(state, start, _is_stand_tile.bind(state))
	if path.is_empty():
		push_warning("panel_preview: no open area near the spawn")
		return
	var stand: Vector2i = path[path.size() - 1]
	player.position = DevPaths.stand_position(stand)
	player.facing = Vector2i.RIGHT
	_chest_tile = stand + CHEST_OFFSET
	state.world.structures[_chest_tile] = WorldState.make_structure_entry(&"chest")
	var chest: Inventory = state.world.container_at(_chest_tile)
	for i: int in CHEST_ITEMS.size():
		chest.set_slot(i, _stack(CHEST_ITEMS[i]))
	state.world.structures[stand + WORKBENCH_OFFSET] = WorldState.make_structure_entry(&"workbench")
	state.world.structures[stand + CAMPFIRE_OFFSET] = WorldState.make_structure_entry(&"campfire")
	for i: int in INVENTORY.size():
		player.inventory.set_slot(i, _stack(INVENTORY[i]))
	for slot: StringName in EQUIPMENT:
		player.equipment[slot] = EQUIPMENT[slot]
	player.hotbar_index = 0


## True when `tile` can be the feet tile: the AREA around it is open and the structure
## tiles hold no resource node.
func _is_stand_tile(tile: Vector2i, state: GameState) -> bool:
	if not DevPaths.is_open_area(state, tile + AREA_OFFSET, AREA_SIZE):
		return false
	for offset: Vector2i in [CHEST_OFFSET, WORKBENCH_OFFSET, CAMPFIRE_OFFSET]:
		if not state.world.node_id_at(tile + offset).is_empty():
			return false
	return true


## A stack from an [item_id, count] entry.
static func _stack(entry: Array) -> ItemStack:
	var item_id: StringName = entry[0]
	var count: int = entry[1]
	return ItemStack.new(item_id, count)

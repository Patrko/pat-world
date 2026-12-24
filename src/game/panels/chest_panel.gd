class_name ChestPanel
extends GamePanel
## Chest panel (task 10, SPEC 4.7): the open chest's slots (rows of CHEST_COLUMNS,
## titled with the chest item's name) left of the player's inventory (the same
## SlotGrid.for_player() block as the inventory panel), the key hint below. View only;
## drags between the two become ContainerMoveCommands (SlotActions).

const TITLE_INVENTORY: String = "Inventory"
const CHEST_COLUMNS: int = 4
## Columns of the big chest (more slots than BIG_FROM).
const BIG_COLUMNS: int = 8
const BIG_FROM: int = 16
## What goes in, for the pieces that take only some things (by StructureDef.work, else the
## structure's id).
const HINTS: Dictionary[StringName, String] = {
	&"ballista": "Put in arrows",
	&"cannon": "Put in bombs",
	StructureDef.WORK_TROUGH: "Put in food for\ntamed animals",
	&"armor_stand": "For armor\nand weapons",
}
const COLUMN_GAP: int = 8
const ROW_GAP: int = 2

## Tile of the chest shown.
var tile: Vector2i = Vector2i.ZERO
var chest_grid: SlotGrid = null
var player_grid: SlotGrid = null

var _chest_column: VBoxContainer = null
var _chest_title: Label = null
## One line on what to put in, under the slots.
var chest_hint: Label = null


func _init() -> void:
	name = "ChestPanel"
	mouse_filter = MOUSE_FILTER_STOP
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", ROW_GAP)
	add_child(column)
	var body: HBoxContainer = HBoxContainer.new()
	body.name = "Body"
	body.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_theme_constant_override(&"separation", COLUMN_GAP)
	column.add_child(body)
	_chest_column = _titled_column(body, "Chest")
	_chest_title = _chest_column.get_child(0) as Label
	var player_column: VBoxContainer = _titled_column(body, "Player")
	(player_column.get_child(0) as Label).text = TITLE_INVENTORY
	player_grid = SlotGrid.for_player()
	player_column.add_child(player_grid)
	_add_grid(player_grid)
	column.add_child(KeyLabel.new(SLOT_HINT, &"LabelMuted", true))


## Shows the chest on `p_tile` of `state` (rebuilds its slots when the chest or its
## slot count changed).
func set_chest(state: GameState, p_tile: Vector2i) -> void:
	var inventory: Inventory = null if state == null else state.world.container_at(p_tile)
	var count: int = 0 if inventory == null else inventory.slot_count()
	if chest_grid != null and p_tile == tile and chest_grid.slots.size() == count:
		return
	tile = p_tile
	if chest_grid != null:
		_remove_grid(chest_grid)
		_chest_column.remove_child(chest_grid)
		chest_grid.queue_free()
	chest_grid = SlotGrid.for_chest(tile, count, columns_for(count))
	_chest_column.add_child(chest_grid)
	_add_grid(chest_grid)
	if chest_hint == null:
		chest_hint = _label("", &"LabelMuted")
	else:
		_chest_column.remove_child(chest_hint)
	_chest_column.add_child(chest_hint)
	var def: StructureDef = null if state == null else state.world.structure_def_at(tile)
	_chest_title.text = ItemInfo.name_of(def.item_id) if def != null else ""
	chest_hint.text = hint_for(def)
	chest_hint.visible = not chest_hint.text.is_empty()


## Slots side by side for a container of `count`.
static func columns_for(count: int) -> int:
	if count > BIG_FROM:
		return BIG_COLUMNS
	return clampi(count, 1, CHEST_COLUMNS)


static func hint_for(def: StructureDef) -> String:
	if def == null:
		return ""
	return HINTS.get(def.id, HINTS.get(def.work, ""))


func bind(state: GameState) -> void:
	var player: PlayerState = null
	if state != null and state.players.has(player_id):
		player = state.players[player_id]
	if chest_grid != null:
		chest_grid.bind(null if state == null else state.world.container_at(tile))
	player_grid.bind(null if player == null else player.inventory, -1 if player == null else player.hotbar_index)


func _titled_column(parent: Control, column_name: String) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.name = column_name
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", ROW_GAP)
	parent.add_child(column)
	column.add_child(_label(column_name, &"LabelTitle"))
	return column

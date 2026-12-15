extends Control
## Gallery of the task 10 and 17b panels (src/game/panels/) in sample states, on a
## hand-made GameState (PanelManager.state_override: nothing is submitted, there is no
## game). One panel at a time like in the game; keys 1-4 switch the page:
## 1 inventory: the pointer over the equipped weapon (tooltip from equipment);
## 2 crafting: a craftable recipe whose x5 is short (button disabled, "x5: ..." reason),
##   the furnace group out of range;
## 3 chest: a half-full chest, a stack dragged from the backpack onto a chest slot, and
##   a rejection toast ("Target full");
## 4 character: level SAMPLE_LEVEL with unspent points, a skill picked, the pointer
##   over the equipped armor (tooltip).
## Page `page` is shown first (set in the scene).

const MAP_SIZE: Vector2i = Vector2i(20, 20)
## Player feet tile; the chest is right of it, the workbench and campfire left and up.
const PLAYER_TILE: Vector2i = Vector2i(10, 10)
const CHEST_TILE: Vector2i = Vector2i(11, 10)
const WORKBENCH_TILE: Vector2i = Vector2i(8, 10)
const CAMPFIRE_TILE: Vector2i = Vector2i(10, 8)
## Player position inside its tile: the feet centre (3 px above it) at (8, 8).
const FEET_IN_TILE: Vector2 = Vector2(8, 11)
## [item_id, count] per inventory slot from 0.
const INVENTORY: Array[Array] = [
	[&"stone_sword", 1], [&"stone_axe", 1], [&"wood", 12], [&"stone", 9],
	[&"torch", 3], [&"berries", 6], [&"bandage", 2], [&"watering_can", 1],
	[&"fiber", 8], [&"copper_ore", 5], [&"coal", 3], [&"raw_meat", 2],
	[&"carrot_seeds", 4],
]
## [slot, item_id, count] in the chest.
const CHEST_ITEMS: Array[Array] = [
	[0, &"wood", 40], [1, &"stone", 25], [2, &"clay", 6], [5, &"iron_ore", 3],
	[6, &"slime_gel", 4],
]
const EQUIPMENT: Dictionary[StringName, StringName] = {
	&"weapon": &"copper_sword", &"shield": &"wooden_shield", &"armor": &"leather_armor",
}
const PAGES: Array[String] = ["inventory", "crafting", "chest", "character"]
const SAMPLE_LEVEL: int = 5
const SAMPLE_XP: int = 96
const SAMPLE_POINTS: int = 3
const SAMPLE_STATS: Dictionary[StringName, int] = {&"str": 8, &"def": 6, &"vit": 7, &"agi": 6}
const SAMPLE_SKILLS: Array[StringName] = [&"power_strike", &"lunge"]
const PICKED_SKILL: StringName = &"lunge"
const CRAFT_SAMPLE: StringName = &"stone_pickaxe"
const DRAG_FROM: int = 9
const DRAG_TO: int = 3
const TOAST_SAMPLE: String = "Target full"
## Pointer inside a hovered slot (from its top-left).
const POINTER_IN_SLOT: Vector2 = Vector2(12, 11)

@export_enum("inventory", "crafting", "chest", "character") var page: String = "inventory"

var manager: PanelManager = null
var _state: GameState = null
## Frames left before the page's pointer/drag is staged (panels lay out first).
var _stage_in: int = 0


func _ready() -> void:
	_state = sample_state()
	manager = PanelManager.new()
	manager.state_override = _state
	add_child(manager)
	show_page(page)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var index: int = key.keycode - KEY_1
	if index >= 0 and index < PAGES.size():
		show_page(PAGES[index])
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if _stage_in <= 0:
		return
	_stage_in -= 1
	if _stage_in == 0:
		_stage()


## Shows page `page_name` (one of PAGES): opens its panel, stages its pointer a frame later.
func show_page(page_name: String) -> void:
	page = page_name
	manager.close()
	manager.stage_mouse(Vector2(-16, -16))
	match page:
		"inventory":
			manager.open(PanelRules.INVENTORY)
		"crafting":
			manager.open(PanelRules.CRAFTING)
			manager.crafting_panel.select(CRAFT_SAMPLE)
		"chest":
			manager.open_chest(CHEST_TILE)
		"character":
			manager.open(PanelRules.CHARACTER)
			manager.character_panel.pick(PICKED_SKILL)
	_stage_in = 2


func _stage() -> void:
	match page:
		"inventory":
			var weapon: SlotRef = SlotRef.equipment_slot(0)
			_point_at(weapon, POINTER_IN_SLOT)
			manager.stage_hover(weapon)
		"character":
			var armor: SlotRef = SlotRef.equipment_slot(2)
			_point_at(armor, POINTER_IN_SLOT)
			manager.stage_hover(armor)
		"chest":
			_point_at(SlotRef.chest_slot(CHEST_TILE, DRAG_TO), PanelManager.DRAG_ICON_OFFSET)
			manager.begin_drag(SlotRef.player_slot(DRAG_FROM))
			manager.show_toast(TOAST_SAMPLE)


func _point_at(ref: SlotRef, offset: Vector2) -> void:
	var slot: PanelSlot = manager.current_panel().find_slot(ref)
	if slot != null:
		manager.stage_mouse(Vector2(slot.screen_rect().position) + offset)


## The sample world: an all-grass map, player 1 with the stocked inventory and
## equipment, level SAMPLE_LEVEL with raised stats, unspent points and two skills in
## Q/R, a stocked chest, a workbench and a campfire in range (no furnace).
static func sample_state() -> GameState:
	var state: GameState = GameState.new()
	state.world.enemy_spawning = false
	state.world.width = MAP_SIZE.x
	state.world.height = MAP_SIZE.y
	var map: WorldMap = WorldMap.new(MAP_SIZE.x, MAP_SIZE.y)
	map.terrain.fill(Terrain.GRASS)
	state.world.map = map
	state.rng = RngService.new(1)
	var player: PlayerState = PlayerState.new(1)
	player.position = Vector2(PLAYER_TILE * WorldMap.TILE_SIZE) + FEET_IN_TILE
	player.spawn_point = player.position
	player.facing = Vector2i.RIGHT
	state.players[1] = player
	for i: int in INVENTORY.size():
		var item_id: StringName = INVENTORY[i][0]
		var count: int = INVENTORY[i][1]
		player.inventory.set_slot(i, ItemStack.new(item_id, count))
	for slot: StringName in EQUIPMENT:
		player.equipment[slot] = EQUIPMENT[slot]
	player.level = SAMPLE_LEVEL
	player.xp = SAMPLE_XP
	player.stat_points = SAMPLE_POINTS
	for stat: StringName in SAMPLE_STATS:
		player.stats[stat] = SAMPLE_STATS[stat]
	player.max_hp = Progression.max_hp_for(SAMPLE_STATS[&"vit"])
	player.hp = player.max_hp
	player.max_stamina = Progression.max_stamina_for(SAMPLE_STATS[&"agi"])
	player.stamina = player.max_stamina
	for i: int in SAMPLE_SKILLS.size():
		player.skill_slots[i] = SAMPLE_SKILLS[i]
	state.world.structures[CHEST_TILE] = WorldState.make_structure_entry(&"chest")
	var chest: Inventory = state.world.container_at(CHEST_TILE)
	for entry: Array in CHEST_ITEMS:
		var index: int = entry[0]
		var item_id: StringName = entry[1]
		var count: int = entry[2]
		chest.set_slot(index, ItemStack.new(item_id, count))
	state.world.structures[WORKBENCH_TILE] = WorldState.make_structure_entry(&"workbench")
	state.world.structures[CAMPFIRE_TILE] = WorldState.make_structure_entry(&"campfire")
	return state

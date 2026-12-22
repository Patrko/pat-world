extends Node
## Dev scene for the task 26b screenshots of the Frozen North (SPEC 10.2) in the real game.
## Capture it windowed with the capture tool, e.g.
##   tools/godot.sh --path . -s tools/capture_scene.gd -- --scene=res://src/game/dev/snow_day.tscn --out=docs/screenshots/task26b_snow_day.png --delay=0.8
## The snow_*.tscn scenes only differ in `shot`. Run normally they are playable.
##
## It starts an unsaved world with WORLD_SEED and, before it instances main.tscn, stages a
## situation by writing GameServer.state directly. Dev only: views never do this. Enemy AI
## and spawning are off (except for `fight`), so what is staged stands still. By `shot`:
## - day: noon on a snow edge over forest and grass, with trees, bushes and crystals: the
##   player is cold (the HUD's cold badge);
## - cabin: beside the Ranger at the snowed-in cabin;
## - cave: the ice cave with three yetis: idle, slam wind-up, boulder wind-up, and the
##   boulder in flight;
## - fight: the player beside the cave with the AI on (the real telegraphs and throws);
## - creatures: frost wolves, ice slimes and frost archers on snow, one per facing;
## - night: 23:00, a lantern, a torch and a campfire on snow and a lantern on forest floor;
## - crops: the four pumpkin stages on tilled soil, dry and wet;
## - inventory / crafting: the panels with the new items (tooltip of the fur armor);
## - map: the world map with the north explored, the ice cave and the Ranger found.

const MAIN_SCENE: String = "res://main.tscn"
const CHARACTER_SCENE: PackedScene = preload("res://src/game/anim/animated_character.tscn")
const WORLD_SEED: int = 42
const NO_SYSTEMS: Array[StringName] = [&"EnemyAISystem", &"SpawnSystem"]
const NEW_ITEMS: Array[Array] = [
	[&"frost_sword", 1], [&"frost_axe", 1], [&"frost_pickaxe", 1], [&"lantern", 4],
	[&"hot_stew", 3], [&"pumpkin_soup", 2], [&"snowberry_jam", 5], [&"pumpkin", 6],
	[&"ice_gel", 12], [&"frost_pelt", 6], [&"frost_crystal", 17], [&"frost_bar", 8],
	[&"yeti_horn", 2], [&"snowberries", 23], [&"pumpkin_seeds", 9], [&"fur_armor", 1],
	[&"frost_shield", 1], [&"iron_sword", 1], [&"iron_axe", 1], [&"iron_shield", 1],
	[&"iron_armor", 1], [&"iron_bar", 12],
]
const HOVER_SLOT: int = 15
const POINTER_IN_SLOT: Vector2 = Vector2(12, 11)
## Longer than any capture: a wind-up pose held still.
const HOLD_SECONDS: float = 600.0

@export_enum("day", "cabin", "cave", "fight", "creatures", "night", "crops", "inventory", "crafting", "map") \
		var shot: String = "day"

var _main: Node = null
var _staged: bool = false


func _ready() -> void:
	GameServer.new_game("", WORLD_SEED)
	var state: GameState = GameServer.state
	if state == null or not state.players.has(1):
		push_error("snow_preview: no game running")
		return
	if shot != "fight":
		_remove_systems()
	var player: PlayerState = state.players[1]
	state.clock.tick_in_day = ClockState.ticks_at(12, 0)
	var map: WorldMap = state.world.map
	var cabin: Rect2i = map.dwellings[WorldGen.NPC_RANGER]
	var cave: Rect2i = map.lairs[WorldGen.LAIR_ICE_CAVE]
	var cave_front: Vector2i = WorldMap.entrance_tile(cave)
	match shot:
		"day":
			var edge: Vector2i = _edge_tile(map, cabin.position + Vector2i(-12, 0)) + Vector2i(1, -2)
			_clear(state, Rect2i(edge - Vector2i(1, 0), Vector2i(3, 3)))
			_place(player, edge)
		"cabin":
			var door: Vector2i = WorldMap.entrance_tile(cabin)
			_clear(state, Rect2i(door - Vector2i(3, 0), Vector2i(7, 4)))
			_place(player, door + Vector2i(-2, 1))
			player.facing = Vector2i.RIGHT
		"cave":
			_clear(state, Rect2i(cave_front - Vector2i(8, 6), Vector2i(17, 12)))
			_place(player, cave_front + Vector2i(-1, 4))
		"fight":
			_clear(state, Rect2i(cave_front - Vector2i(8, 6), Vector2i(17, 14)))
			_place(player, cave_front + Vector2i(2, 5))
			player.max_hp = 100000
			player.hp = player.max_hp
			player.inventory.set_slot(0, ItemStack.new(&"frost_sword", 1))
		"creatures":
			_stage_creatures(state, player, cave_front)
		"night":
			_stage_night(state, player, _edge_tile(map, cabin.position + Vector2i(-12, 0)))
		"crops":
			_stage_crops(state, player)
		"inventory", "crafting":
			_stage_items(state, player, cave_front)
		"map":
			_place(player, WorldMap.entrance_tile(cabin) + Vector2i(-20, -6))
			for npc_id: StringName in ContentDB.npc_ids():
				player.found_npcs[npc_id] = true
			state.world.defeated_bosses[&"yeti"] = true
	if shot != "inventory" and shot != "crafting":
		player.hunger = 62.0
		player.stamina = 70.0
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	if shot == "cave":
		_pose_yetis(cave_front)


func _process(_delta: float) -> void:
	if _staged or _main == null:
		return
	var panels: PanelManager = _main.get("panels") as PanelManager
	if panels == null:
		return
	match shot:
		"inventory":
			if panels.open_panel() != PanelRules.INVENTORY:
				panels.open(PanelRules.INVENTORY)
				return
			var slot: PanelSlot = panels.current_panel().find_slot(SlotRef.player_slot(HOVER_SLOT))
			panels.stage_mouse(Vector2(slot.screen_rect().position) + POINTER_IN_SLOT)
			panels.stage_hover(SlotRef.player_slot(HOVER_SLOT))
		"crafting":
			if panels.open_panel() != PanelRules.CRAFTING:
				panels.open(PanelRules.CRAFTING)
				return
			panels.crafting_panel.select(&"frost_sword")
		"map":
			if panels.open_panel() != PanelRules.MAP:
				panels.open(PanelRules.MAP)
				return
	_staged = true


## Removes the NO_SYSTEMS from the running simulation (as combat_sandbox.gd does).
func _remove_systems() -> void:
	var sim: Simulation = GameServer.get("_sim") as Simulation
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if NO_SYSTEMS.has(StringName(str(entry.get("class")))):
			sim.remove_system(load(str(entry.get("path"))) as Script)


func _place(player: PlayerState, tile: Vector2i) -> void:
	player.position = DevPaths.stand_position(tile)
	player.facing = Vector2i.DOWN


## The snow tile nearest to `near` with grass or forest floor two tiles south of it and
## snow around it.
func _edge_tile(map: WorldMap, near: Vector2i) -> Vector2i:
	var best: Vector2i = near
	var best_distance: int = 1 << 30
	for y: int in range(4, map.height - 4):
		for x: int in range(4, map.width - 4):
			var tile: Vector2i = Vector2i(x, y)
			var distance: int = (tile - near).length_squared()
			if distance >= best_distance or map.terrain_at(tile) != Terrain.SNOW:
				continue
			var below: int = map.terrain_at(tile + Vector2i(0, 2))
			if (below == Terrain.GRASS or below == Terrain.FOREST) and map.terrain_at(tile + Vector2i(-1, 0)) == Terrain.SNOW \
					and map.terrain_at(tile + Vector2i(1, 0)) == Terrain.SNOW and map.node_at(tile).is_empty() \
					and not map.is_footprint(tile):
				best = tile
				best_distance = distance
	return best


func _clear(state: GameState, area: Rect2i) -> void:
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			if not state.world.node_id_at(Vector2i(x, y)).is_empty():
				state.world.remove_node(Vector2i(x, y))


func _stage_creatures(state: GameState, player: PlayerState, center: Vector2i) -> void:
	var at: Vector2i = center + Vector2i(-6, 6)
	_clear(state, Rect2i(at - Vector2i(9, 5), Vector2i(19, 10)))
	_place(player, at + Vector2i(0, 3))
	var facings: Array[Vector2i] = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]
	var ids: Array[StringName] = [&"frost_wolf", &"frost_archer", &"ice_slime"]
	for row: int in ids.size():
		for i: int in facings.size():
			var tile: Vector2i = at + Vector2i(i * 3 - 5 + row % 2, row * 2 - 3)
			var enemy: EntityState = Enemies.spawn(state, ids[row], DevPaths.stand_position(tile))
			if enemy != null:
				enemy.facing = facings[i]


func _stage_night(state: GameState, player: PlayerState, at: Vector2i) -> void:
	state.clock.tick_in_day = ClockState.ticks_at(23, 0)
	var stand: Vector2i = at + Vector2i(0, -2)
	_clear(state, Rect2i(stand - Vector2i(12, 6), Vector2i(25, 9)))
	_place(player, stand)
	var lights: Dictionary[Vector2i, StringName] = {
		Vector2i(1, -1): &"lantern", Vector2i(-7, -2): &"campfire", Vector2i(8, -2): &"torch", Vector2i(3, 5): &"lantern",
	}
	for offset: Vector2i in lights:
		_clear(state, Rect2i(stand + offset, Vector2i.ONE))
		state.world.structures[stand + offset] = WorldState.make_structure_entry(lights[offset])
	var wolf: EntityState = Enemies.spawn(state, &"frost_wolf", DevPaths.stand_position(stand + Vector2i(4, 1)))
	if wolf != null:
		wolf.facing = Vector2i.LEFT
	var archer: EntityState = Enemies.spawn(state, &"frost_archer", DevPaths.stand_position(stand + Vector2i(-3, -3)))
	if archer != null:
		archer.facing = Vector2i.DOWN


func _stage_crops(state: GameState, player: PlayerState) -> void:
	var at: Vector2i = WorldMap.world_to_tile(player.position)
	_clear(state, Rect2i(at - Vector2i(4, 4), Vector2i(9, 7)))
	for row: int in 2:
		for i: int in 4:
			var tile: Vector2i = at + Vector2i(i * 2 - 3, row * 2 - 3)
			state.world.tile_overrides[tile] = Terrain.TILLED_DRY if row == 0 else Terrain.TILLED_WET
			state.world.crops[tile] = WorldState.make_crop_entry(&"pumpkin", i, 0, row == 1)
	_place(player, at + Vector2i(0, 1))
	player.inventory.set_slot(0, ItemStack.new(&"pumpkin_seeds", 6))
	player.inventory.set_slot(1, ItemStack.new(&"pumpkin", 2))


func _stage_items(state: GameState, player: PlayerState, cave_front: Vector2i) -> void:
	var stand: Vector2i = cave_front + Vector2i(0, 3)
	_clear(state, Rect2i(stand - Vector2i(3, 3), Vector2i(7, 6)))
	_place(player, stand)
	state.world.structures[stand + Vector2i(-2, 0)] = WorldState.make_structure_entry(&"workbench")
	state.world.structures[stand + Vector2i(2, 0)] = WorldState.make_structure_entry(&"furnace")
	state.world.structures[stand + Vector2i(0, -2)] = WorldState.make_structure_entry(&"campfire")
	for i: int in NEW_ITEMS.size():
		player.inventory.set_slot(i, ItemStack.new(NEW_ITEMS[i][0], NEW_ITEMS[i][1]))
	player.equipment[&"weapon"] = &"frost_sword"
	player.equipment[&"armor"] = &"fur_armor"
	player.equipment[&"shield"] = &"frost_shield"


## Three yetis in front of the cave: idle, and the two wind-up poses; a boulder flying
## right between them and the player. Views only (no entities).
func _pose_yetis(cave_front: Vector2i) -> void:
	var view: WorldView = _main.get("world_view") as WorldView
	var spots: Array[Array] = [[Vector2i(-5, 1), Vector2i.RIGHT, &"attack_b"], [Vector2i(0, 1), Vector2i.DOWN, &""],
			[Vector2i(3, 3), Vector2i.LEFT, &"attack_a"]]
	for spot: Array in spots:
		var yeti: AnimatedCharacter = CHARACTER_SCENE.instantiate() as AnimatedCharacter
		view.entities_root.add_child(yeti)
		var offset: Vector2i = spot[0]
		yeti.position = DevPaths.stand_position(cave_front + offset)
		yeti.setup(&"yeti")
		yeti.set_facing(spot[1])
		var shadow: DropShadow = DropShadow.create_behind(DropShadow.enemy_size(ContentDB.enemy(&"yeti").body_radius_px, false))
		yeti.add_child(shadow)
		if not StringName(spot[2]).is_empty():
			yeti.hold_windup(HOLD_SECONDS, spot[2])
	var boulder: Sprite2D = Sprite2D.new()
	boulder.texture = load("res://assets/placeholder/fx/ice_boulder.png") as Texture2D
	boulder.hframes = 8
	boulder.position = DevPaths.stand_position(cave_front + Vector2i(-3, 3))
	view.entities_root.add_child(boulder)

extends Node
## Dev scene for task 14 (world feedback animation). Writes a small test site into
## GameServer.state near spawn (dev only: views never write state like this), puts
## player 1 in the middle, then instances main.tscn and, in `mode`:
## - "sequence" (feedback_demo.tscn, 10:00): drives every effect in the real game with
##   real commands (and input actions for the final walk), on the TIMELINE below:
##   gather (2 axe hits on an oak: wobble + chips), fell (3rd hit), rock crumble, bush
##   pick, place + remove a workbench, door open/close, chest open/close, till, plant,
##   water, harvest a ripe wheat, drop 3 wood (hop) and walk onto them (magnet, fly-in,
##   "+3 Wood").
## - "dawn" (feedback_demo_dawn.tscn): 1 s before the day starts (05:00) with a field of
##   watered wheat around the player and campfires: night embers, then the day start
##   grows the field at once and the pops ripple outward.
## - "bench" (feedback_bench.tscn, 23:00): 10 campfires on screen and heavy gathering
##   (node hits on 6 trees/rocks every 0.1 s, a fell or crumble every 0.4 s, view-only
##   effect calls) for MEASURE_SECONDS; prints FPS with vsync off, the average
##   WorldFeedback cost and the ember part, then quits. Run windowed:
##     tools/godot.sh --path . res://src/game/dev/feedback_bench.tscn
## Captures (see filemap, tools/capture_scene.gd), e.g.
##   tools/godot.sh --fixed-fps 60 --path . -s tools/capture_scene.gd -- --scene=res://src/game/dev/feedback_demo.tscn --out=docs/screenshots/task14_gather.png --delay=0.5 --frames=4 --interval=0.05

const ViewerBase := preload("res://src/game/world/viewer_base.gd")
const MAIN_SCENE: String = "res://main.tscn"

## Site layout, tile offsets from the player's tile P.
const TREE: Vector2i = Vector2i(1, 0)
const ROCK: Vector2i = Vector2i(-1, 0)
const BUSH: Vector2i = Vector2i(-1, -1)
const CHEST: Vector2i = Vector2i(-2, 0)
const PLACE: Vector2i = Vector2i(0, -1)
const DOOR: Vector2i = Vector2i(-1, 1)
const DOOR_WALL: Vector2i = Vector2i(-2, 1)
const SOIL: Vector2i = Vector2i(0, 1)
const RIPE: Vector2i = Vector2i(1, 1)
const CAMPFIRE: Vector2i = Vector2i(-3, -2)
## Ground items lying on the walk (pickup).
const LOOSE_ITEMS: Array[Vector2i] = [Vector2i(3, 0)]
## Area (offsets) cleared of resource nodes.
const CLEAR: Rect2i = Rect2i(-5, -3, 11, 6)
## Hotbar.
const SLOT_AXE: int = 0
const SLOT_PICK: int = 1
const SLOT_BENCH: int = 2
const SLOT_HAMMER: int = 3
const SLOT_HOE: int = 4
const SLOT_SEEDS: int = 5
const SLOT_CAN: int = 6
const SLOT_WOOD: int = 7

## [seconds after main.tscn started, step name] for "sequence".
const TIMELINE: Array[Array] = [
	[0.3, "select_axe"], [0.5, "hit_tree"], [1.0, "hit_tree"], [1.5, "hit_tree"],
	[2.2, "select_pick"], [2.4, "hit_rock"], [2.9, "hit_bush"],
	[3.5, "select_bench"], [3.6, "place"], [4.3, "select_hammer"], [4.4, "remove"],
	[5.0, "door"], [5.6, "door"], [6.2, "chest"], [6.9, "close_panel"],
	[7.5, "select_hoe"], [7.6, "till"], [8.2, "select_seeds"], [8.3, "plant"],
	[8.9, "select_can"], [9.0, "water"], [9.6, "harvest"],
	[10.4, "select_wood"], [10.5, "drop"], [11.4, "walk"], [12.2, "stop"],
]

const BENCH_CAMPFIRES: int = 10
const WARMUP_SECONDS: float = 1.0
const MEASURE_SECONDS: float = 5.0

@export_enum("sequence", "dawn", "bench") var mode: String = "sequence"

var _p: Vector2i = Vector2i.ZERO
var _time: float = 0.0
var _next: int = 0
var _main: Node = null
var _bench_nodes: Array[Vector2i] = []


func _ready() -> void:
	var state: GameState = GameServer.state
	if state == null or state.world.map == null:
		push_error("feedback_demo: no game running")
		return
	var origin: Vector2i = ViewerBase.find_origin(state.world.map)
	_p = origin + Vector2i(8, 4)
	match mode:
		"dawn":
			_setup_dawn(state)
		"bench":
			_setup_bench(state)
		_:
			_setup_sequence(state)
	var packed: PackedScene = load(MAIN_SCENE) as PackedScene
	_main = packed.instantiate()
	add_child(_main)
	if mode == "bench":
		_run_bench.call_deferred()
	else:
		GameServer.command_rejected.connect(_on_rejected)
		GameServer.event.connect(_on_event)


func _on_rejected(_player_id: int, command: StringName, reason: String) -> void:
	print("feedback_demo %.2f s: %s rejected: %s" % [_time, command, reason])


func _on_event(e: GameEvent) -> void:
	if e.type in [&"node_hit", &"node_depleted", &"items_gained", &"structure_placed", &"structure_removed",
			&"door_toggled", &"chest_opened", &"tile_tilled", &"crop_planted", &"crop_watered", &"crop_grew",
			&"crop_harvested"]:
		print("feedback_demo %.2f s: %s %s" % [_time, e.type, e.data])


func _process(delta: float) -> void:
	if mode != "sequence":
		return
	_time += delta
	while _next < TIMELINE.size() and _time >= float(TIMELINE[_next][0]):
		_step(str(TIMELINE[_next][1]))
		_next += 1


# --- Setup (dev state writes before the game scene exists) ---

func _base(state: GameState, clock: int) -> PlayerState:
	state.players.erase(2)
	var world: WorldState = state.world
	for y: int in range(CLEAR.position.y, CLEAR.end.y):
		for x: int in range(CLEAR.position.x, CLEAR.end.x):
			var tile: Vector2i = _p + Vector2i(x, y)
			if not world.node_id_at(tile).is_empty():
				world.remove_node(tile)
	var player: PlayerState = state.players[1]
	player.position = Vector2(_p * WorldMap.TILE_SIZE) + Vector2(8, 12)
	player.facing = Vector2i.RIGHT
	state.clock.tick_in_day = clock
	return player


func _put_node(state: GameState, tile: Vector2i, id: StringName, hits_taken: int = 0) -> void:
	state.world.map.nodes[tile] = id
	state.world.removed_nodes.erase(tile)
	if hits_taken > 0:
		state.world.node_state[tile] = WorldState.make_node_entry(hits_taken, false, 0)


func _setup_sequence(state: GameState) -> void:
	var player: PlayerState = _base(state, ClockState.ticks_at(10, 0))
	var world: WorldState = state.world
	var axe: ItemDef = ContentDB.item(&"wooden_axe")
	var pick: ItemDef = ContentDB.item(&"iron_pickaxe")
	var oak: NodeDef = ContentDB.node(&"oak_tree")
	var rock: NodeDef = ContentDB.node(&"rock")
	_put_node(state, _p + TREE, &"oak_tree",
			Gathering.hits_needed(oak, Gathering.effective_tier(oak, axe)) - 3)
	_put_node(state, _p + ROCK, &"rock", Gathering.hits_needed(rock, Gathering.effective_tier(rock, pick)) - 1)
	_put_node(state, _p + BUSH, &"berry_bush")
	world.structures[_p + CHEST] = WorldState.make_structure_entry(&"chest")
	world.structures[_p + DOOR_WALL] = WorldState.make_structure_entry(&"wall")
	world.structures[_p + DOOR] = WorldState.make_structure_entry(&"door")
	world.structures[_p + CAMPFIRE] = WorldState.make_structure_entry(&"campfire")
	world.tile_overrides[_p + RIPE] = Terrain.TILLED_WET
	var wheat: CropDef = ContentDB.crop(&"wheat")
	world.crops[_p + RIPE] = WorldState.make_crop_entry(&"wheat", wheat.stages - 1, 0, true)
	var inv: Inventory = player.inventory
	for i: int in inv.slot_count():
		inv.set_slot(i, null)
	inv.set_slot(SLOT_AXE, ItemStack.new(&"wooden_axe", 1))
	inv.set_slot(SLOT_PICK, ItemStack.new(&"iron_pickaxe", 1))
	inv.set_slot(SLOT_BENCH, ItemStack.new(&"workbench", 1))
	inv.set_slot(SLOT_HAMMER, ItemStack.new(&"hammer", 1))
	inv.set_slot(SLOT_HOE, ItemStack.new(&"hoe", 1))
	inv.set_slot(SLOT_SEEDS, ItemStack.new(&"wheat_seeds", 5))
	inv.set_slot(SLOT_CAN, ItemStack.new(&"watering_can_full", 1))
	inv.set_slot(SLOT_WOOD, ItemStack.new(&"wood", 3))
	player.hotbar_index = SLOT_AXE
	for offset: Vector2i in LOOSE_ITEMS:
		GroundItems.spawn(state, &"stone", 2, WorldMap.tile_to_world(_p + offset))


func _setup_dawn(state: GameState) -> void:
	_base(state, ClockState.TICKS_PER_DAY - 20)
	var world: WorldState = state.world
	world.farm_day = state.clock.day
	var wheat: CropDef = ContentDB.crop(&"wheat")
	for y: int in range(-2, 3):
		for x: int in range(-4, 5):
			var tile: Vector2i = _p + Vector2i(x, y)
			if x == 0 and y == 0:
				continue
			world.tile_overrides[tile] = Terrain.TILLED_WET
			var stage: int = posmod(x + y, wheat.stages - 1)
			world.crops[tile] = WorldState.make_crop_entry(&"wheat", stage, wheat.days_per_stage - 1, true)
	world.structures[_p + Vector2i(-6, -1)] = WorldState.make_structure_entry(&"campfire")
	world.structures[_p + Vector2i(6, 1)] = WorldState.make_structure_entry(&"campfire")


func _setup_bench(state: GameState) -> void:
	_base(state, ClockState.ticks_at(23, 0))
	var world: WorldState = state.world
	var placed: int = 0
	for i: int in range(-2, 3):
		for j: int in [-5, 5]:
			if placed >= BENCH_CAMPFIRES:
				break
			world.structures[_p + Vector2i(j + (i % 2), i * 2 - 1)] = WorldState.make_structure_entry(&"campfire")
			placed += 1
	var kinds: Array[StringName] = [&"oak_tree", &"rock", &"pine_tree", &"iron_rock", &"berry_bush", &"copper_rock"]
	for i: int in kinds.size():
		@warning_ignore("integer_division")
		var tile: Vector2i = _p + Vector2i(-3 + i + (i / 3), 2 if i % 2 == 0 else -2)
		_put_node(state, tile, kinds[i])
		_bench_nodes.append(tile)


# --- Sequence steps (real commands) ---

func _step(step: String) -> void:
	match step:
		"select_axe":
			_send(SelectHotbarCommand.new(SLOT_AXE))
		"select_pick":
			_send(SelectHotbarCommand.new(SLOT_PICK))
		"select_bench":
			_send(SelectHotbarCommand.new(SLOT_BENCH))
		"select_hammer":
			_send(SelectHotbarCommand.new(SLOT_HAMMER))
		"select_hoe":
			_send(SelectHotbarCommand.new(SLOT_HOE))
		"select_seeds":
			_send(SelectHotbarCommand.new(SLOT_SEEDS))
		"select_can":
			_send(SelectHotbarCommand.new(SLOT_CAN))
		"select_wood":
			_send(SelectHotbarCommand.new(SLOT_WOOD))
		"hit_tree":
			_send(GatherCommand.new(_p + TREE))
		"hit_rock":
			_send(GatherCommand.new(_p + ROCK))
		"hit_bush":
			_send(GatherCommand.new(_p + BUSH))
		"place":
			_send(PlaceStructureCommand.new(_p + PLACE))
		"remove":
			_send(RemoveStructureCommand.new(_p + PLACE))
		"door":
			_send(InteractCommand.new(_p + DOOR))
		"chest":
			_send(InteractCommand.new(_p + CHEST))
		"close_panel":
			var chest: Sprite2D = (_main.get("world_view") as WorldView).structure_sprite(_p + CHEST)
			print("feedback_demo %.2f s: chest frame while open: %d" % [_time, chest.frame if chest != null else -1])
			var panels: PanelManager = _main.get("panels") as PanelManager
			if panels != null:
				panels.close()
		"till":
			_send(TillCommand.new(_p + SOIL))
		"plant":
			_send(PlantCommand.new(_p + SOIL))
		"water":
			_send(WaterCommand.new(_p + SOIL))
		"harvest":
			_send(HarvestCommand.new(_p + RIPE))
		"drop":
			_send(DropItemCommand.new(SLOT_WOOD, 3))
		"walk":
			Input.action_press(&"move_right")
		"stop":
			Input.action_release(&"move_right")


func _send(cmd: Command) -> void:
	GameServer.submit(cmd)


# --- Bench ---

func _run_bench() -> void:
	var feedback: WorldFeedback = _main.get("feedback") as WorldFeedback
	if feedback == null:
		push_error("feedback_bench: no WorldFeedback")
		get_tree().quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var idle: Array[float] = await _measure(feedback, false)
	var heavy: Array[float] = await _measure(feedback, true)
	print("feedback_bench: %d campfires (%d embers cap), vsync off, window %s" % [feedback.campfire_count(),
			WorldFeedback.EMBER_CAP, DisplayServer.window_get_size()])
	print("  embers only:      %.1f FPS, WorldFeedback %.3f ms/frame (embers %.3f ms), %d embers alive"
			% [idle[0], idle[1], idle[2], int(idle[4])])
	print("  heavy gathering:  %.1f FPS, WorldFeedback %.3f ms/frame (embers %.3f ms), peak %d chips, %d fx sprites"
			% [heavy[0], heavy[1], heavy[2], int(heavy[3]), int(heavy[5])])
	get_tree().quit(0)


## [fps, avg feedback ms, avg ember ms, peak chips, embers alive at end, peak fx sprites].
func _measure(feedback: WorldFeedback, gather: bool) -> Array[float]:
	await get_tree().create_timer(WARMUP_SECONDS).timeout
	var frames: int = 0
	var usec: int = 0
	var ember: int = 0
	var peak: int = 0
	var peak_fx: int = 0
	var since_hit: float = 0.0
	var since_fell: float = 0.0
	var start: int = Time.get_ticks_usec()
	var last: int = start
	while Time.get_ticks_usec() - start < int(MEASURE_SECONDS * 1000000.0):
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		var dt: float = float(now - last) / 1000000.0
		last = now
		frames += 1
		usec += feedback.process_usec
		ember += feedback.ember_usec
		peak = maxi(peak, feedback.chips.alive)
		peak_fx = maxi(peak_fx, feedback.fx.active_count() + feedback.ghosts.active_count())
		if not gather:
			continue
		since_hit += dt
		since_fell += dt
		if since_hit >= 0.1:
			since_hit = 0.0
			for tile: Vector2i in _bench_nodes:
				feedback.node_hit_fx(tile, GameServer.state.world.map.nodes.get(tile, &""))
		if since_fell >= 0.4:
			since_fell = 0.0
			var tile: Vector2i = _bench_nodes[randi() % _bench_nodes.size()]
			feedback.node_depleted_fx(tile, GameServer.state.world.map.nodes.get(tile, &""))
	var seconds: float = float(Time.get_ticks_usec() - start) / 1000000.0
	var out: Array[float] = [frames / seconds, usec / 1000.0 / frames, ember / 1000.0 / frames, float(peak),
			float(feedback.embers.alive), float(peak_fx)]
	return out

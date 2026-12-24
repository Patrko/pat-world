extends Node
## Dev scene for the animals of version 2.0 (SPEC 11.3, 11.4) in the real game. It starts an
## unsaved world, levels a meadow around the player and writes a situation into
## GameServer.state before it instances main.tscn (dev only: views never do this). By `page`:
## - herd (animals_demo.tscn): every kind from the front, side and back, babies, products,
##   hearts, eating, a hurt one; pets: following, sitting, lying down, fighting;
## - riding (animals_demo_riding.tscn): the own player and seven friends on horses, standing
##   and walking in all four directions, and one on foot;
## - fishing (animals_demo_fishing.tscn): four players around a pond: floating, nibble, bite
##   and a throw, then one catches a golden fish;
## - growth (animals_demo_growth.tscn): saplings in their three stages, stumps, the stages of
##   a dragon egg; then one hatches and a treasure is dug up;
## - play (animals_demo_play.tscn): the rules run, real commands along PLAY: feed, tame, pet,
##   collect, look, ride, get off, hunt;
## - bench (animals_demo_bench.tscn): 40 tamed and 8 wild animals walk around on the screen for
##   BENCH_SECONDS; prints the frame rate with and without them, then quits.
## Capture, e.g.
##   tools/godot.sh --path . -s tools/capture_scene.gd -- --scene=res://src/game/dev/animals_demo.tscn --out=docs/screenshots/animals_herd.png --delay=0.8

const ViewerBase := preload("res://src/game/world/viewer_base.gd")
const MAIN_SCENE: String = "res://main.tscn"
const WORLD_SEED: int = 42
const TILE: int = WorldMap.TILE_SIZE
## Meadow (tile offsets from the player).
const MEADOW: Rect2i = Rect2i(-18, -11, 37, 23)
const POND: Rect2i = Rect2i(-3, -2, 7, 4)
const DOWN: Vector2i = Vector2i.DOWN
const LEFT: Vector2i = Vector2i.LEFT
const RIGHT: Vector2i = Vector2i.RIGHT
const UP: Vector2i = Vector2i.UP
## Pixels a horse makes per tick.
const RIDE_STEP: float = MoveCommand.WALK_SPEED * Riding.SPEED_FACTOR / ClockState.TICKS_PER_SECOND
const FROZEN: Array[StringName] = [&"EnemyAISystem", &"SpawnSystem", &"AnimalSystem", &"FishingSystem", &"RegrowSystem"]
const BENCH_SECONDS: float = 5.0

## Herd page: [kind, x, y (px from the player), facing, options].
const HERD: Array[Array] = [
	[&"chicken", -200, -92, DOWN, ""], [&"chicken", -176, -92, LEFT, "tamed product"], [&"chicken", -152, -92, RIGHT, "baby"],
	[&"chicken", -130, -92, UP, "baby"], [&"pig", -96, -92, DOWN, ""], [&"pig", -64, -92, RIGHT, "tamed product"],
	[&"pig", -34, -92, LEFT, "baby"],
	[&"sheep", -200, -44, DOWN, ""], [&"sheep", -168, -44, LEFT, "tamed product"], [&"sheep", -132, -44, RIGHT, "tamed"],
	[&"sheep", -104, -44, LEFT, "baby"], [&"rabbit", -76, -44, RIGHT, ""], [&"rabbit", -56, -44, DOWN, ""],
	[&"penguin", -28, -44, DOWN, "tamed"],
	[&"cow", -200, 4, DOWN, ""], [&"cow", -160, 4, RIGHT, "tamed product"], [&"cow", -118, 4, LEFT, "baby"],
	[&"deer", -84, 4, DOWN, ""], [&"deer", -52, 4, LEFT, "hurt"],
	[&"horse", -200, 54, DOWN, ""], [&"horse", -160, 54, LEFT, "tamed"], [&"horse", -116, 54, RIGHT, "tamed saddled"],
	[&"horse", -76, 54, LEFT, "baby"], [&"horse", -46, 54, UP, "tamed saddled"],
	[&"chicken", 48, -92, LEFT, "eat"], [&"cow", 84, -92, LEFT, "eat"], [&"sheep", 124, -92, RIGHT, "eat tamed"],
	[&"horse", 164, -92, LEFT, "eat"], [&"rabbit", 200, -92, LEFT, "eat"],
	[&"chicken", 48, -40, DOWN, "tamed love"], [&"cow", 84, -40, DOWN, "tamed love"],
	[&"pig", 124, -40, LEFT, "look"], [&"horse", 166, -40, DOWN, "hearts"],
	[&"wolf", 40, 10, RIGHT, "tamed"], [&"wolf", 72, 10, LEFT, "tamed stay"], [&"wolf", 104, 10, DOWN, "tamed down"],
	[&"wolf", 136, 10, LEFT, "tamed hurt"], [&"penguin", 168, 10, LEFT, "tamed down"], [&"wolf", 200, 10, UP, "tamed"],
	[&"baby_dragon", 40, 56, DOWN, "tamed"], [&"baby_dragon", 76, 56, LEFT, "tamed stay"],
	[&"baby_dragon", 112, 56, RIGHT, "tamed down"], [&"baby_dragon", 152, 56, RIGHT, "tamed attack"],
]
## Riding page: [player id, x, y, facing, walks]; a walking one goes RIDE_LENGTH px and starts
## again.
const RIDERS: Array[Array] = [
	[1, 0, 0, DOWN, false], [2, -150, -50, LEFT, false], [3, -80, -50, RIGHT, false], [4, 60, -50, UP, false],
	[5, -200, 50, RIGHT, true], [6, 120, 60, DOWN, true], [7, 200, 10, LEFT, true], [8, 60, 50, UP, true],
]
const RIDE_LENGTH: float = 46.0
## Fishing page: [player id, tile offset, facing, line offset, wait ticks, bite ticks].
const FISHERS: Array[Array] = [
	[1, Vector2i(0, 3), UP, Vector2i(0, 0), 100, 0], [2, Vector2i(-5, 0), RIGHT, Vector2i(-1, 0), 0, 14],
	[3, Vector2i(5, -1), LEFT, Vector2i(2, -1), 7, 0], [4, Vector2i(1, -3), DOWN, Vector2i(1, -2), 100, 0],
]
## Play page: [seconds, step].
const PLAY: Array[Array] = [
	[0.4, "look"], [1.4, "carrots"], [1.6, "feed"], [2.6, "feed"], [3.6, "feed"], [4.8, "saddle"], [5.0, "put_saddle"],
	[6.0, "ride"], [6.6, "east"], [7.6, "stop"], [7.7, "swing"], [8.4, "off"], [9.4, "face_chicken"], [9.6, "collect"],
	[10.6, "hunt"], [11.0, "hunt"], [11.4, "hunt"], [11.8, "hunt"],
]

@export_enum("herd", "riding", "fishing", "growth", "play", "bench") var page: String = "herd"

var _p: Vector2i = Vector2i.ZERO
var _main: Node = null
var _time: float = 0.0
var _next: int = 0
var _horse: EntityState = null
var _hen: EntityState = null
var _starts: Dictionary[int, Vector2] = {}
var _done: Dictionary[String, bool] = {}


func _ready() -> void:
	GameServer.new_game("", WORLD_SEED)
	var state: GameState = GameServer.state
	_p = ViewerBase.find_origin(state.world.map) + Vector2i(8, 4)
	state.world.enemy_spawning = false
	state.clock.tick_in_day = ClockState.ticks_at(11, 0)
	for id: int in state.entities.keys():
		if state.entities[id].kind == EntityState.KIND_ANIMAL or state.entities[id].kind == EntityState.KIND_ENEMY:
			state.entities.erase(id)
	_meadow(state)
	var player: PlayerState = state.players[1]
	player.position = _at(0, 0)
	player.facing = DOWN
	if page != "play" and page != "bench":
		_freeze()
	match page:
		"herd":
			_herd(state)
		"riding":
			_riding(state)
		"fishing":
			_fishing(state)
		"growth":
			_growth(state)
		"play":
			_play(state)
		"bench":
			_bench_animals(state)
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	if page == "bench":
		_run_bench.call_deferred()


func _process(delta: float) -> void:
	_time += delta
	match page:
		"herd":
			if _once("marks", 0.3):
				_herd_events()
		"fishing":
			if _once("throw", 0.55):
				_emit(&"fishing_started", {"tile": _p + Vector2i(1, -2)}, 4)
				GameServer.state.players[4].fishing = true
			if _once("catch", 1.3):
				GameServer.state.players[1].fishing = false
				_emit(&"fish_caught", {"tile": _p, "item": &"golden_fish", "count": 1}, 1)
				_emit(&"fishing_ended", {"tile": _p, "reason": "caught"}, 1)
		"growth":
			if _once("hatch", 1.4):
				_hatch()
			if _once("dig", 1.4):
				_emit(&"treasure_found", {"tile": _p + Vector2i(4, 3),
						"items": {"coin": 40, "iron_bar": 3, "golden_fish": 1, "frost_crystal": 2}}, 1)
		"play":
			while _next < PLAY.size() and _time >= float(PLAY[_next][0]):
				_play_step(str(PLAY[_next][1]))
				_next += 1


# --- Staging ------------------------------------------------------------------------

func _at(x: float, y: float) -> Vector2:
	return Vector2(_p * TILE) + Vector2(8.0 + x, 12.0 + y)


func _meadow(state: GameState) -> void:
	for y: int in range(MEADOW.position.y, MEADOW.end.y):
		for x: int in range(MEADOW.position.x, MEADOW.end.x):
			var tile: Vector2i = _p + Vector2i(x, y)
			if not state.world.map.in_bounds(tile) or state.world.map.is_footprint(tile):
				continue
			state.world.map.terrain[state.world.map.index_of(tile)] = Terrain.GRASS
			state.world.map.nodes.erase(tile)


func _freeze() -> void:
	var sim: Simulation = GameServer.get("_sim") as Simulation
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if FROZEN.has(StringName(str(entry.get("class")))):
			sim.remove_system(load(str(entry.get("path"))) as Script)


func _herd(state: GameState) -> void:
	state.players[1].position = _at(8, -22)
	for entry: Array in HERD:
		var options: String = entry[4]
		var animal: EntityState = Animals.spawn(state, entry[0], _at(entry[1], entry[2]), 1 if "tamed" in options else 0)
		animal.facing = entry[3]
		var def: AnimalDef = Animals.def_of(animal)
		if "product" in options:
			animal.data[Animals.KEY_PRODUCT] = true
		if "baby" in options:
			animal.data[Animals.KEY_BABY_DAYS] = 2.0
			animal.radius *= Animals.BABY_SIZE
		if "saddled" in options:
			animal.data[Animals.KEY_SADDLED] = true
		if "love" in options:
			animal.data[Animals.KEY_FED_DAYS] = 2.0
		if "stay" in options:
			animal.data[Animals.KEY_STAY] = true
		if "hurt" in options:
			animal.hp = ceili(def.hp * 0.4)
		if "eat" in options:
			animal.ai_state = AnimalSystem.STATE_EAT
		if "down" in options:
			animal.ai_state = AnimalSystem.STATE_DOWN
			animal.hp = 0
		if "look" in options or "hearts" in options or "attack" in options:
			animal.data["demo"] = options


func _herd_events() -> void:
	for animal: EntityState in Animals.all(GameServer.state):
		var options: String = str(animal.data.get("demo", ""))
		if "look" in options:
			_emit(&"animal_looked", {"entity_id": animal.id, "food": Animals.def_of(animal).food}, 1)
		if "hearts" in options:
			_emit(&"animal_fed", {"entity_id": animal.id, "tamed": false, "feedings": 2}, 1)
			_emit(&"animal_hit", {"entity_id": animal.id, "damage": 6, "crit": false, "hp_left": animal.hp}, 1)
		if "attack" in options:
			_attack_soon(animal)
		if animal.def_id == &"cow" and Animals.is_fed(animal):
			_emit(&"animal_petted", {"entity_id": animal.id}, 1)


func _attack_soon(animal: EntityState) -> void:
	await get_tree().create_timer(0.35).timeout
	_emit(&"pet_attacked", {"entity_id": animal.id, "target": 0, "aim": Vector2.RIGHT}, 1)


func _friend(state: GameState, id: int) -> PlayerState:
	if not state.players.has(id):
		var friend: PlayerState = PlayerState.new(id)
		friend.name = ["", "Ben", "Cleo", "Dan", "Eva", "Finn", "Gus", "Hana"][id - 1]
		state.players[id] = friend
	return state.players[id]


func _riding(state: GameState) -> void:
	for entry: Array in RIDERS:
		var player: PlayerState = _friend(state, entry[0])
		player.position = _at(entry[1], entry[2])
		player.facing = entry[3]
		_starts[player.id] = player.position
		var horse: EntityState = Animals.spawn(state, &"horse", player.position, player.id)
		horse.data[Animals.KEY_SADDLED] = true
		horse.data[Animals.KEY_RIDER] = float(player.id)
		horse.facing = player.facing
		player.mount = horse.id
	var walker: PlayerState = _friend(state, 9 - 1)
	walker.facing = UP
	GameServer.pre_step.connect(_ride_on)


## The walking riders go on by one tick.
func _ride_on() -> void:
	var state: GameState = GameServer.state
	for entry: Array in RIDERS:
		if not bool(entry[4]):
			continue
		var player: PlayerState = state.players[int(entry[0])]
		player.position += Vector2(player.facing) * RIDE_STEP
		if player.position.distance_to(_starts[player.id]) > RIDE_LENGTH:
			player.position = _starts[player.id]
		state.entities[player.mount].position = player.position


func _fishing(state: GameState) -> void:
	for y: int in range(POND.position.y, POND.end.y):
		for x: int in range(POND.position.x, POND.end.x):
			state.world.map.terrain[state.world.map.index_of(_p + Vector2i(x, y))] = Terrain.WATER_SHALLOW
	for entry: Array in FISHERS:
		var player: PlayerState = _friend(state, entry[0])
		var tile: Vector2i = entry[1]
		player.position = _at(tile.x * TILE, tile.y * TILE)
		player.facing = entry[2]
		player.inventory.set_slot(0, ItemStack.new(&"fishing_rod", 1))
		player.hotbar_index = 0
		player.fishing = player.id != 4
		player.fishing_tile = _p + Vector2i(entry[3])
		player.fishing_wait_ticks = entry[4]
		player.fishing_bite_ticks = entry[5]


func _growth(state: GameState) -> void:
	state.clock.day = 5
	var world: WorldState = state.world
	var now: int = state.clock.total_ticks()
	var day: int = ClockState.TICKS_PER_DAY
	var kinds: Array[StringName] = [&"oak_tree", &"pine_tree", &"snowy_pine"]
	for i: int in kinds.size():
		for stage: int in 3:
			var tile: Vector2i = _p + Vector2i(-11 + stage * 2, -4 + i * 3)
			world.plant_node(tile, kinds[i], now - stage * day - 10, now + (3 - stage) * day - 10)
		var tree: Vector2i = _p + Vector2i(-5, -4 + i * 3)
		world.plant_node(tree, kinds[i], now - 3 * day, now)
		world.planted[tree]["grown"] = true
		world.node_state.erase(tree)
		var stump: Vector2i = _p + Vector2i(-3, -4 + i * 3)
		world.map.nodes[stump] = kinds[i]
		world.node_state[stump] = WorldState.make_node_entry(3, true, now + day)
	var egg_ticks: Array[int] = [-1, 100, day / 2, day * 8 / 10, day - 200]
	for i: int in egg_ticks.size():
		var tile: Vector2i = _p + Vector2i(1 + i * 2, -3)
		world.structures[tile] = WorldState.make_structure_entry(Pets.EGG)
		world.eggs[tile] = Pets.make_egg(1, now - egg_ticks[i] if egg_ticks[i] >= 0 else -1)
	world.structures[_p + Vector2i(5, -1)] = WorldState.make_structure_entry(&"campfire")


func _hatch() -> void:
	var state: GameState = GameServer.state
	var tile: Vector2i = _p + Vector2i(9, -3)
	state.world.structures.erase(tile)
	state.world.eggs.erase(tile)
	var pet: EntityState = Animals.spawn(state, Pets.EGG_ANIMAL, Vector2(tile * TILE) + Vector2(8, 14), 1)
	_emit(&"structure_removed", {"tile": tile, "id": Pets.EGG}, 0)
	_emit(&"egg_hatched", {"tile": tile, "entity_id": pet.id, "def_id": pet.def_id}, 1)
	_emit(&"animal_tamed", {"entity_id": pet.id, "def_id": pet.def_id}, 1)


# --- Play ---------------------------------------------------------------------------

func _play(state: GameState) -> void:
	var player: PlayerState = state.players[1]
	player.facing = RIGHT
	for i: int in player.inventory.slot_count():
		player.inventory.set_slot(i, null)
	player.inventory.set_slot(0, ItemStack.new(&"iron_sword", 1))
	player.inventory.set_slot(1, ItemStack.new(&"carrot", 10))
	player.inventory.set_slot(2, ItemStack.new(&"saddle", 1))
	player.hotbar_index = 0
	_horse = Animals.spawn(state, &"horse", _at(22, 0))
	_horse.facing = LEFT
	_hen = Animals.spawn(state, &"chicken", _at(-8, 24), 1)
	_hen.data[Animals.KEY_PRODUCT] = true
	for animal: EntityState in [_horse, _hen]:
		EnemyAI.set_num(animal, AnimalSystem.KEY_UNTIL, 1.0e6)


func _play_step(step: String) -> void:
	print("animals_demo %.2f s: %s" % [_time, step])
	match step:
		"look":
			_send(AnimalCommand.new(_horse.id, Animals.ACTION_LOOK))
		"carrots":
			_send(SelectHotbarCommand.new(1))
		"feed":
			if not Animals.is_tamed(_horse):
				_send(AnimalCommand.new(_horse.id, Animals.ACTION_FEED))
		"saddle":
			_send(SelectHotbarCommand.new(2))
		"put_saddle":
			_send(AnimalCommand.new(_horse.id, Animals.ACTION_SADDLE))
		"ride":
			_send(SelectHotbarCommand.new(0))
			_send(AnimalCommand.new(_horse.id, Animals.ACTION_RIDE))
		"east":
			Input.action_press(&"move_right")
		"stop":
			Input.action_release(&"move_right")
		"swing":
			_send(AttackCommand.new(Vector2.DOWN))
		"off":
			_send(DismountCommand.new())
		"face_chicken":
			_hen = Animals.spawn(GameServer.state, &"chicken", GameServer.state.players[1].position + Vector2(-18, 0), 1)
			_hen.data[Animals.KEY_PRODUCT] = true
			EnemyAI.set_num(_hen, AnimalSystem.KEY_UNTIL, 1.0e6)
		"collect":
			_send(AnimalCommand.new(_hen.id, Animals.ACTION_COLLECT))
			var wild: EntityState = Animals.spawn(GameServer.state, &"cow",
					GameServer.state.players[1].position + Vector2(0, 26))
			wild.hp = 16
		"hunt":
			_send(AttackCommand.new(Vector2.DOWN))


func _send(cmd: Command) -> void:
	cmd.player_id = 1
	GameServer.submit(cmd)


func _emit(type: StringName, data: Dictionary, player_id: int) -> void:
	var e: GameEvent = GameEvent.new(type, data, player_id)
	GameServer.event.emit(e)
	if type == &"structure_removed":
		GameServer.structure_removed.emit(player_id, data["tile"], data["id"])


## True once, when `at` seconds have passed.
func _once(key: String, at: float) -> bool:
	if _time < at or _done.has(key):
		return false
	_done[key] = true
	return true


# --- Bench --------------------------------------------------------------------------

func _bench_animals(state: GameState) -> void:
	var kinds: Array[StringName] = [&"chicken", &"cow", &"sheep", &"pig", &"horse"]
	for i: int in 48:
		var at: Vector2 = _at(-200 + (i % 12) * 36, -90 + floorf(i / 12.0) * 52)
		var animal: EntityState = Animals.spawn(state, kinds[i % kinds.size()], at, 1 if i < 40 else 0)
		animal.data[Animals.KEY_PRODUCT] = i % 3 == 0 and i < 40


func _run_bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await get_tree().create_timer(1.0).timeout
	var with_animals: float = await _fps()
	print("animals_demo bench: %.2f ms for one sync of the views, %.2f ms for one tick of the animals' rules"
			% [_sync_ms(), _rules_ms()])
	print("animals_demo bench: %.2f ms to find the target of the E key" % _target_ms())
	# Where the time goes: the views' frames, the drawing, the rest (the rules).
	var views: AnimalsView = _main.get("animals_view") as AnimalsView
	views.process_mode = Node.PROCESS_MODE_DISABLED
	var still: float = await _fps()
	views.visible = false
	var hidden: float = await _fps()
	print("animals_demo bench: %.2f ms with still views, %.2f ms with hidden ones" % [1000.0 / still, 1000.0 / hidden])
	for animal: EntityState in Animals.all(GameServer.state):
		GameServer.state.entities.erase(animal.id)
	await get_tree().create_timer(0.5).timeout
	var without: float = await _fps()
	print("animals_demo bench: %.0f FPS (%.2f ms) with 48 animals on the screen, %.0f FPS (%.2f ms) without"
			% [with_animals, 1000.0 / with_animals, without, 1000.0 / without])
	get_tree().quit(0)


func _sync_ms() -> float:
	var views: AnimalsView = _main.get("animals_view") as AnimalsView
	var state: GameState = GameServer.state
	var tick: int = state.tick
	var start: int = Time.get_ticks_usec()
	for i: int in 200:
		state.tick += 1
		views.sync(state)
	state.tick = tick
	return float(Time.get_ticks_usec() - start) / 200000.0


func _rules_ms() -> float:
	var sim: Simulation = GameServer.get("_sim") as Simulation
	var start: int = Time.get_ticks_usec()
	for i: int in 100:
		sim.step()
	var all: int = Time.get_ticks_usec() - start
	return float(all) / 100000.0


func _target_ms() -> float:
	var start: int = Time.get_ticks_usec()
	for i: int in 200:
		Interaction.target(GameServer.state, 1)
	return float(Time.get_ticks_usec() - start) / 200000.0


func _fps() -> float:
	var frames: int = 0
	var start: int = Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < int(BENCH_SECONDS * 1000000.0):
		await get_tree().process_frame
		frames += 1
	return float(frames) * 1000000.0 / float(Time.get_ticks_usec() - start)

extends TestCase
## Task 28: the way of a new world from start to snow, on three seeds, through the real
## GameServer (own instances, a temporary save folder) and PlaythroughBot's commands:
## - new game; day 1 and the first night of test_playthrough.gd (tools, base, wolves,
##   sleep); save; load: the same state, and both games go on the same;
## - in the loaded game, a walk from the base into the snow without warm clothing: cold
##   there, hunger falls twice as fast, and walking out again ends it without a faint;
## - the same way in fur armor (given, not crafted): never cold; and on to the Ranger, who
##   talks. New enemies are off for these walks: they are about the cold. The Ranger's
##   whole story with enemies: test_ranger_playthrough.gd. Old worlds: test_save_load.gd.

const GameServerScript: GDScript = preload("res://src/game/autoload/game_server.gd")
const DayScript: GDScript = preload("res://tests/core/test_playthrough.gd")
const SEEDS: Array[int] = [7, 99, 2024]
const CONTINUE_TICKS: int = 200
## How far into the snow the walk goes (tiles of its path) and how long it stays there.
const SNOW_DEPTH: int = 5
const STAY_TICKS: int = ClockState.TICKS_PER_HOUR

var _root: String = ""
var _servers: Array[Node] = []
var _cold_ticks: int = 0


func before_each() -> void:
	_root = "user://_test_saves/pass_%d" % Time.get_ticks_usec()


func after_each() -> void:
	for server: Node in _servers:
		server.free()
	_servers.clear()
	var store: SaveStore = SaveStore.new(_root)
	for world: Dictionary in store.list_worlds():
		store.delete_world(world["slug"])
	DirAccess.remove_absolute(_root)
	DirAccess.remove_absolute(_root.get_base_dir()) # only when empty


func test_new_world_seed_a() -> void:
	_pass(SEEDS[0])


func test_new_world_seed_b() -> void:
	_pass(SEEDS[1])


func test_new_world_seed_c() -> void:
	_pass(SEEDS[2])


func _server() -> Node:
	var server: Node = GameServerScript.new()
	server.set("store", SaveStore.new(_root))
	_servers.append(server)
	return server


static func _text(state: GameState) -> String:
	return JSON.stringify(state.to_dict(), "", true, true)


func _pass(world_seed: int) -> void:
	var server: Node = _server()
	assert_true(server.call("new_game", "Pass", world_seed), "new game")
	var sim: Simulation = server.get("_sim")
	assert_eq(sim.state.world.gen_version, WorldGen.VERSION_FROZEN_NORTH)
	_first_day(sim)
	assert_true(server.call("save_now"), "saved")
	var loader: Node = _server()
	if not assert_true(loader.call("load_world", "pass"), str(loader.get("last_load_error"))):
		return
	var loaded: Simulation = loader.get("_sim")
	assert_true(_text(loaded.state) == _text(sim.state), "the loaded state is the saved one")
	assert_true(loaded.state.world.map.terrain == sim.state.world.map.terrain
			and loaded.state.world.map.nodes == sim.state.world.map.nodes, "on the same map")
	for i: int in CONTINUE_TICKS:
		sim.step()
		loaded.step()
	assert_true(_text(loaded.state) == _text(sim.state), "the same after %d more ticks" % CONTINUE_TICKS)
	_into_the_snow(PlaythroughBot.new(loaded))


func _first_day(sim: Simulation) -> void:
	var day: DayScript = DayScript.new()
	day.b = PlaythroughBot.new(sim)
	day.b.tick_limit = 2 * ClockState.TICKS_PER_DAY
	day._day1()
	day._go_to_bed()
	print("    " + day.b.timeline[-1])
	for line: String in day.b.problems:
		print("    problem: " + line)
	assert_eq(sim.state.clock.day, 2, "slept through night 1")
	assert_true(day.b.placed.get(&"wall", 0) > 0 and day.b.crafts_at.get(&"workbench", 0) > 0, "crafted and built")


func _into_the_snow(b: PlaythroughBot) -> void:
	b.state.world.enemy_spawning = false
	var map: WorldMap = b.state.world.map
	var way: Array[Vector2i] = b.path_to(b._free_near(WorldMap.entrance_tile(map.dwellings[&"ranger"])))
	var deep: int = _snow_index(map, way)
	if not assert_true(deep > 0, "the way to the Ranger leads through snow (%d tiles)" % way.size()):
		return
	var inside: Vector2i = way[deep]
	var outside: Vector2i = way[deep - SNOW_DEPTH - 1]

	assert_eq(Warmth.warmth_of(b.player), 0, "no warm clothing yet")
	assert_true(_walk(b, inside), "walked into the snow")
	assert_true(_cold_ticks > 0 and Warmth.is_cold(b.state, 1), "cold without warm clothing")
	var cold_drain: float = _stay(b)
	assert_true(_walk(b, outside), "walked out again")
	assert_false(Warmth.is_cold(b.state, 1), "warm again outside")
	assert_eq(b.faints, 0, "the cold is survivable")
	var hp: int = b.player.hp

	b.player.inventory.set_slot(Inventory.SIZE - 1, ItemStack.new(&"fur_armor", 1))
	assert_true(b.equip(&"fur_armor"), "fur armor on")
	assert_true(_walk(b, inside), "walked in again")
	var warm_drain: float = _stay(b)
	assert_eq(_cold_ticks, 0, "never cold in fur armor")
	assert_almost_eq(cold_drain / warm_drain, Warmth.COLD_HUNGER_MULTIPLIER, 0.01, "hunger in the cold")
	assert_true(b.talk_to(&"ranger"), "talked to the Ranger")
	assert_true(b.player.found_npcs.has(&"ranger"), "found the Ranger")
	assert_eq(b.faints, 0, "no faint")
	print("    seed %d: %d tiles to the Ranger, hunger -%.1f an hour cold, -%.1f warm, HP %d after the cold"
			% [map.world_seed, way.size(), cold_drain, warm_drain, hp])


## Index in `way` of the first tile with SNOW_DEPTH tiles of unbroken snow before it, or -1.
static func _snow_index(map: WorldMap, way: Array[Vector2i]) -> int:
	var run: int = 0
	for i: int in way.size():
		run = run + 1 if map.terrain_at(way[i]) == Terrain.SNOW else 0
		if run > SNOW_DEPTH and i > SNOW_DEPTH:
			return i
	return -1


## Walks to `target`, counting the cold ticks on the way in _cold_ticks.
func _walk(b: PlaythroughBot, target: Vector2i) -> bool:
	_cold_ticks = 0
	return b.travel(target, func() -> bool:
		_cold_ticks += 1 if Warmth.is_cold(b.state, 1) else 0
		return b.player.position.distance_to(PlaythroughBot.stand_position(target)) < 0.1)


## Stands still for STAY_TICKS, well fed at the start; returns the hunger it cost.
func _stay(b: PlaythroughBot) -> float:
	b.player.hunger = SurvivalSystem.HUNGER_MAX
	for i: int in STAY_TICKS:
		b.step()
		_cold_ticks += 1 if Warmth.is_cold(b.state, 1) else 0
	return SurvivalSystem.HUNGER_MAX - b.player.hunger

extends TestCase
## Task 22: a scripted playthrough of a fresh seed-42 world against SPEC 7, played by
## PlaythroughBot through Simulation commands only (like a player: walking, swinging,
## crafting at stations, talking). Prints a timeline (day/time, level, HP, hunger at each
## milestone) and the run's counters, then asserts the SPEC 7 items: the world generates
## in under 3 s; night 1 survived after gathering, crafting tools, building walls + door +
## bed, cooking and sleeping; crafting at all four stations; placing and removing
## structures; a crop farmed to harvest; fights with all five enemy kinds and the troll
## killed; level 5; all three NPCs found; the Hermit chain completed.

const WORLD_SEED: int = 42
## Environment variable that plays another seed instead (for trying the bot elsewhere).
const SEED_ENV: String = "PLAYTHROUGH_SEED"
const GENERATE_LIMIT_MS: float = 3000.0
## The whole run must end within this many in-game days.
const DAY_LIMIT: int = 8
const TREES: Array[StringName] = [&"oak_tree", &"pine_tree"]
## Not needed on trips: kept in the home chest.
const STASH: Array[StringName] = [&"wooden_axe", &"wooden_pickaxe", &"wooden_sword", &"bone", &"slime_gel",
		&"goblin_spear", &"arrow", &"berry_seeds", &"troll_tusk", &"clay", &"copper_ore",
		&"sulfur", &"fire_petal", &"cactus_fruit", &"obsidian"]
const HERMIT_CHAIN: Array[StringName] = [&"hermit_firewood", &"hermit_slimes", &"hermit_shelter",
		&"hermit_wolves", &"hermit_lair", &"hermit_troll"]

var b: PlaythroughBot
var _seed: int = int(OS.get_environment(SEED_ENV)) if OS.has_environment(SEED_ENV) else WORLD_SEED
## Base layout (see _base_site).
var _origin: Vector2i = Vector2i.ZERO
var _workbench: Vector2i = Vector2i.ZERO
var _campfire: Vector2i = Vector2i.ZERO
var _furnace: Vector2i = Vector2i(-1, -1)
var _fields: Array[Vector2i] = []
## Night 1: [survived (no faint before the first sleep), slept, cooked before it].
var _night1: Array[bool] = [false, false, false]
var _troll_attempts: int = 0


func test_playthrough_meets_spec_7() -> void:
	var t0: int = Time.get_ticks_usec()
	var sim: Simulation = Simulation.new_game(_seed)
	var gen_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	b = PlaythroughBot.new(sim)
	b.tick_limit = DAY_LIMIT * ClockState.TICKS_PER_DAY
	b.note("new world, seed %d, generated in %.0f ms" % [_seed, gen_ms])
	var t1: int = Time.get_ticks_usec()
	_play()
	var run_s: float = float(Time.get_ticks_usec() - t1) / 1000000.0
	_report(run_s)
	var p: PlayerState = b.player
	assert_true(gen_ms < GENERATE_LIMIT_MS, "world generated in %.0f ms" % gen_ms)
	assert_true(_night1[0] and _night1[1] and _night1[2], "night 1: survived %s, slept %s, cooked %s" % _night1)
	for station: StringName in [&"hand", &"workbench", &"campfire", &"furnace"]:
		assert_true(b.crafts_at.get(station, 0) > 0, "crafted at %s" % station)
	for id: StringName in [&"wall", &"door", &"bed", &"workbench", &"campfire", &"furnace"]:
		assert_true(b.placed.get(id, 0) > 0, "placed %s" % id)
	assert_true(not b.removed.is_empty(), "removed a structure")
	assert_true(b.harvests > 0, "harvested a crop")
	for kind: StringName in [&"slime", &"wolf", &"skeleton", &"goblin", &"cave_bat", &"forest_troll"]:
		assert_true(b.kills.get(kind, 0) > 0, "killed a %s" % kind)
	assert_true(b.state.world.is_boss_defeated(&"forest_troll"), "troll defeated")
	assert_true(p.level >= 5, "level %d >= 5" % p.level)
	for npc: StringName in [&"hermit", &"smith", &"farmer"]:
		assert_true(p.found_npcs.has(npc), "found %s" % npc)
	for quest_id: StringName in HERMIT_CHAIN:
		assert_eq(b.quest(quest_id), Quests.STATUS_DONE, "hermit quest %s" % quest_id)
	assert_eq(b.rejections.get("move: step too long", 0), 0, "no move corrections")


func _report(run_s: float) -> void:
	print("--- playthrough timeline ---")
	for line: String in b.timeline:
		print("  " + line)
	print("--- problems ---")
	for line: String in b.problems:
		print("  " + line)
	print("--- counters ---")
	print("  ticks %d (%.1f s real run time), kills %s" % [b.ticks_run, run_s, b.kills])
	print("  crafts per station %s" % b.crafts_at)
	print("  placed %s, removed %s, harvests %d" % [b.placed, b.removed, b.harvests])
	print("  faints %d, meals %d, heals %d, min HP %d%%, min hunger %d, troll attempts %d" % [b.faints, b.meals,
			b.heals, roundi(b.min_hp_fraction * 100.0), roundi(b.min_hunger), _troll_attempts])
	print("  enemy wind-ups %d, strikes %d, hits taken %d, damage taken %d" % [b.enemy_windups, b.enemy_strikes,
			b.hits_taken, b.damage_taken])
	print("  XP by source %s" % b.xp_by_source)
	print("  rejections %s" % b.rejections)
	print("  quests %s" % _quest_line())
	print("  inventory %s" % _inventory_line())


func _quest_line() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for quest_id: StringName in ContentDB.quest_ids():
		parts.append("%s=%s" % [quest_id, b.quest(quest_id)])
	return ", ".join(parts)


func _inventory_line() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for i: int in Inventory.SIZE:
		var stack: ItemStack = b.player.inventory.get_slot(i)
		if stack != null:
			parts.append("%s x%d" % [stack.item_id, stack.count])
	return ", ".join(parts) + " | equipped %s" % b.player.equipment


func _play() -> void:
	_day1()
	_steps([_hermit_kit, _hermit_first_visit, _hermit_slimes, _hermit_shelter, _hermit_wolves, _hermit_lair,
			_visit_farmer, _visit_smith, _copper, _smelt_copper, _farm_start, _iron, _troll, _goblin, _skeletons,
			_finish_farm])


## Runs the phases in order; between phases, goes home to sleep when it is late.
func _steps(phases: Array[Callable]) -> void:
	for phase: Callable in phases:
		if b.out_of_time():
			b.problem("out of time before %s" % phase.get_method())
			return
		_evening()
		phase.call()


# --- day 1: tools, base, food, shelter --------------------------------------------------

## Finds the base: a 6 x 3 block near the spawn with a free ring around it. Shelter = the
## left 4 x 3 (walls around a 2 x 1 inside, door below the left inside tile); workbench
## and campfire in the right column.
func _base_site() -> void:
	var spawn: Vector2i = b.state.world.map.spawn_tile
	_origin = b.find_site(spawn + Vector2i(2, 2), Vector2i(6, 3), 1)
	_workbench = _origin + Vector2i(5, 0)
	_campfire = _origin + Vector2i(5, 2)
	b.inside_tile = _origin + Vector2i(1, 1)
	b.bed_tile = _origin + Vector2i(2, 1)
	b.door_tile = _origin + Vector2i(1, 2)
	b.chest_tile = _origin + Vector2i(5, 1)


func _shelter_walls() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in 3:
		for x: int in 4:
			var t: Vector2i = _origin + Vector2i(x, y)
			if t != b.inside_tile and t != b.bed_tile and t != b.door_tile:
				out.append(t)
	return out


func _day1() -> void:
	_base_site()
	b.note("base site at %s" % _origin)
	b.gather([&"fiber_grass"], &"fiber", 18)
	b.gather(TREES, &"wood", 8)
	b.craft(&"workbench")
	b.place(&"workbench", _workbench)
	b.gather(TREES, &"wood", 12)
	b.craft(&"wooden_axe")
	b.craft(&"wooden_pickaxe")
	b.note("wooden tools")
	b.gather([&"rock"], &"stone", 17, &"pickaxe")
	b.gather(TREES, &"wood", 12, &"axe")
	b.craft(&"stone_sword")
	b.craft(&"stone_axe")
	b.craft(&"stone_pickaxe")
	b.equip(&"stone_sword")
	b.craft(&"campfire")
	b.place(&"campfire", _campfire)
	b.note("stone tools, campfire")
	b.gather(TREES, &"wood", 53, &"axe")
	b.craft(&"wall", _shelter_walls().size())
	b.craft(&"door")
	b.craft(&"bed")
	b.craft(&"chest")
	b.place(&"chest", b.chest_tile)
	for t: Vector2i in _shelter_walls():
		b.place(&"wall", t)
	b.note("walls up")
	# A roof keeps the rain off the campfire.
	b.craft(&"thatch_roof")
	b.place(&"thatch_roof", _campfire)
	# Meat: wolves live from ring 1 (40+ tiles out); hunt in the forest towards the hermit.
	var spawn: Vector2i = b.state.world.map.spawn_tile
	var toward: Vector2i = spawn + Vector2i((Vector2(_hermit_home() - spawn).normalized() * 50.0).round())
	var hunting: Vector2i = b.hunting_ground(&"wolf", toward, 24)
	b.travel(hunting)
	b.hunt(&"wolf", 2, hunting)
	b.note("meat: %d raw" % b.count(&"raw_meat"))
	_cook_meat()
	_night1[2] = b.count(&"cooked_meat") > 0
	b.note("cooked: %d" % b.count(&"cooked_meat"))


func _cook_meat() -> void:
	if b.count(&"raw_meat") > 0:
		b.craft(&"cooked_meat", b.count(&"raw_meat"))


## Goes home to sleep when it is 19:00 or later (or night), then runs the morning chores.
func _evening() -> void:
	var hour: int = b.state.clock.hour()
	if hour >= 5 and hour < 19:
		return
	var day: int = b.state.clock.day
	_go_to_bed()
	if b.state.clock.day > day:
		if day == 1:
			_night1[0] = b.faints == 0
			_night1[1] = true
		_morning()


## Walks home, goes inside the shelter (placing bed and door if missing), closes the door
## and sleeps once sleeping is allowed.
func _go_to_bed() -> void:
	_cook_meat()
	b.stash(STASH if b.state.world.structure_id_at(_furnace) == &"furnace" else _unneeded())
	b.travel(b.door_tile + Vector2i.DOWN)
	if b.state.world.structure_id_at(b.door_tile) == &"door" and not b.state.world.is_door_open(b.door_tile):
		b.interact(b.door_tile)
	b.travel(b.inside_tile)
	if b.state.world.structure_id_at(b.bed_tile) != &"bed":
		b.place(&"bed", b.bed_tile)
	if b.state.world.structure_id_at(b.door_tile) != &"door":
		b.place(&"door", b.door_tile)
	elif b.state.world.is_door_open(b.door_tile):
		b.interact(b.door_tile)
	b.note("in the shelter")
	b.hold_position = true
	var can_sleep: Callable = func() -> bool: return Sleep.check(b.state, PlaythroughBot.PLAYER_ID).is_empty()
	@warning_ignore("integer_division")
	if b.wait_until(can_sleep, ClockState.TICKS_PER_DAY / 2) and b.interact(b.bed_tile):
		b.note("slept")
	else:
		b.problem("could not sleep: %s" % Sleep.check(b.state, PlaythroughBot.PLAYER_ID))
	b.hold_position = false
	b.interact(b.door_tile)


## Morning chores at home: harvest the ripe crops, plant again, water.
func _morning() -> void:
	if _fields.is_empty():
		return
	for t: Vector2i in _fields:
		if Farming.is_mature(b.state, t):
			b._wait_action_ready(Farming.STAMINA_COST)
			if b.reach(t) and b.act(HarvestCommand.new(t)):
				b.note("harvested %s" % t)
	_plant_and_water()


# --- the Hermit ----------------------------------------------------------------------------

func _hermit_home() -> Vector2i:
	return WorldMap.entrance_tile(b.state.world.map.dwellings[&"hermit"])


## Wood for the firewood quest and a bed + door + hammer for the shelter quest.
func _hermit_kit() -> void:
	b.gather([&"fiber_grass"], &"fiber", 8)
	b.gather(TREES, &"wood", 30, &"axe")
	b.gather([&"rock"], &"stone", 3, &"pickaxe")
	b.craft(&"bed")
	b.craft(&"door")
	b.craft(&"hammer")
	b.note("kit for the hermit: wood %d, bed %d, door %d" % [b.count(&"wood"), b.count(&"bed"), b.count(&"door")])


func _hermit_first_visit() -> void:
	b.talk_to(&"hermit")
	b.note("hermit: firewood %s, slimes %s" % [b.quest(&"hermit_firewood"), b.quest(&"hermit_slimes")])


func _hermit_slimes() -> void:
	if b.quest(&"hermit_slimes") != Quests.STATUS_ACTIVE:
		b.talk_to(&"hermit")
	# Slimes are common near the spawn (ring 0), rare out here.
	b.hunt(&"slime", 5, b.hunting_ground(&"slime", b.state.world.map.spawn_tile, 24))
	b.talk_to(&"hermit")


## Builds the bed and door near the hermit, turns the quest in, picks them up again.
func _hermit_shelter() -> void:
	if b.quest(&"hermit_shelter") != Quests.STATUS_ACTIVE:
		b.talk_to(&"hermit")
	var site: Vector2i = b.find_site(_hermit_home() + Vector2i(0, 4), Vector2i(2, 1), 1)
	b.place(&"bed", site)
	b.place(&"door", site + Vector2i.RIGHT)
	b.talk_to(&"hermit")
	b.pick_up(site)
	b.pick_up(site + Vector2i.RIGHT)
	b.note("shelter quest %s; picked up bed and door" % b.quest(&"hermit_shelter"))


func _hermit_wolves() -> void:
	if b.quest(&"hermit_wolves") != Quests.STATUS_ACTIVE:
		b.talk_to(&"hermit")
	b.hunt(&"wolf", 4, b.hunting_ground(&"wolf", _hermit_home(), 24))
	b.talk_to(&"hermit")


## Walks to the lair until the reach objective is done, then back to the hermit (the
## troll is left alone for now).
func _hermit_lair() -> void:
	if b.quest(&"hermit_lair") != Quests.STATUS_ACTIVE:
		b.talk_to(&"hermit")
	var lair: Rect2i = b.state.world.map.lair_rect(WorldGen.LAIR_TROLL)
	var ready: Callable = func() -> bool: return b.quest(&"hermit_lair") == Quests.STATUS_READY
	b.travel(b._free_near(WorldMap.entrance_tile(lair) + Vector2i(0, 2)), ready)
	b.note("lair reached: %s" % b.quest(&"hermit_lair"))
	b.talk_to(&"hermit")


# --- the Farmer and the Smith ------------------------------------------------------------

func _visit_farmer() -> void:
	b.talk_to(&"farmer")
	var coins: int = b.count(&"coin")
	if coins >= 8:
		@warning_ignore("integer_division")
		b.buy(&"farmer", &"wheat_seeds", mini(6, coins / 2))
	b.note("farmer: seeds wheat %d carrot %d, coins %d" % [b.count(&"wheat_seeds"), b.count(&"carrot_seeds"),
			b.count(&"coin")])


func _visit_smith() -> void:
	b.talk_to(&"smith")
	b.note("smith: ore quest %s" % b.quest(&"smith_ore"))


# --- metal -------------------------------------------------------------------------------

## Copper ore (pickaxe bars + watering can + the smith's 10), stone and clay for a furnace.
func _copper() -> void:
	b.gather([&"copper_rock"], &"copper_ore", 20, &"pickaxe", 80.0, 14000)
	if b.quest(&"smith_ore") == Quests.STATUS_READY or b.quest(&"smith_ore") == Quests.STATUS_ACTIVE:
		b.talk_to(&"smith")
	if b.count(&"copper_ore") < 10: # the Smith can live where little copper is: mine near the base
		b.travel(_origin)
		b.gather([&"copper_rock"], &"copper_ore", 10, &"pickaxe", 80.0, 14000)
	b.gather([&"rock", &"copper_rock"], &"stone", 16, &"pickaxe")
	b.gather([&"clay"], &"clay", 6, &"", 120.0)
	b.note("copper %d, stone %d, clay %d" % [b.count(&"copper_ore"), b.count(&"stone"), b.count(&"clay")])


## STASH without what the furnace is made of and for: a night can come before it stands.
func _unneeded() -> Array[StringName]:
	return STASH.filter(func(id: StringName) -> bool: return id != &"copper_ore" and id != &"clay")


func _smelt_copper() -> void:
	b.travel(_workbench + Vector2i(-1, 1))
	if b.state.world.structure_id_at(_furnace) != &"furnace":
		_furnace = b.find_site(_campfire + Vector2i(2, 0), Vector2i.ONE, 1)
		b.craft(&"furnace")
		b.place(&"furnace", _furnace)
	b.gather(TREES, &"wood", 16, &"axe", 30.0)
	b.craft(&"coal", 6)
	# Room for what is made now.
	b.stash(_unneeded())
	b.craft(&"copper_bar", 5)
	b.craft(&"copper_pickaxe")
	b.craft(&"watering_can")
	b.note("copper pickaxe %d, watering can %d" % [b.count(&"copper_pickaxe"), b.count(&"watering_can")])


func _iron() -> void:
	# The Hermit shelter kit is done with by now: make room for the ore.
	var extra: Array[StringName] = [&"bed", &"door"]
	extra.append_array(STASH)
	b.stash(extra)
	b.gather([&"iron_rock"], &"iron_ore", 8, &"pickaxe", 120.0, 14000)
	b.travel(_workbench + Vector2i(-1, 1))
	b.gather(TREES, &"wood", 10, &"axe", 30.0)
	b.craft(&"coal", maxi(1, 4 - b.count(&"coal")))
	b.craft(&"iron_bar", 4)
	b.craft(&"iron_sword")
	b.equip(&"iron_sword")
	if b.count(&"leather") + b.count(&"wolf_pelt") >= 6:
		if b.count(&"wolf_pelt") > 0:
			b.craft(&"leather", b.count(&"wolf_pelt"))
		b.gather([&"fiber_grass"], &"fiber", 4)
		b.craft(&"leather_armor")
		b.equip(&"leather_armor")
	b.note("iron sword: equipment %s" % b.player.equipment)


# --- farming -----------------------------------------------------------------------------

func _farm_start() -> void:
	b.gather([&"fiber_grass"], &"fiber", 2)
	if b.count(&"hoe") == 0:
		b.gather([&"rock"], &"stone", 2, &"pickaxe")
		b.gather(TREES, &"wood", 4, &"axe", 30.0)
		if b.player.inventory.first_empty_slot() < 0:
			b.stash(STASH)
			b.travel(_workbench + Vector2i(-1, 1))
		b.craft(&"hoe")
	var seeds: int = b.count(&"wheat_seeds") + b.count(&"carrot_seeds")
	if seeds == 0:
		b.problem("no seeds")
		return
	var spot: Vector2i = b.find_site(_origin + Vector2i(0, 5), Vector2i(4, 1), 1)
	for x: int in mini(4, seeds):
		var t: Vector2i = spot + Vector2i(x, 0)
		b._wait_action_ready(Farming.STAMINA_COST)
		if b.reach(t) and b.hold_tool(&"hoe") and b.act(TillCommand.new(t)):
			_fields.append(t)
	_plant_and_water()
	b.note("fields: %d planted" % b.state.world.crops.size())


## Plants seeds on empty fields, then waters every field not watered today.
func _plant_and_water() -> void:
	for t: Vector2i in _fields:
		if b.state.world.crops.has(t) or not b.state.world.is_tilled(t):
			continue
		var seed: StringName = &"wheat_seeds" if b.count(&"wheat_seeds") > 0 else &"carrot_seeds"
		if b.count(seed) == 0:
			break
		b._wait_action_ready(Farming.STAMINA_COST)
		if b.reach(t) and b.hold(seed):
			b.act(PlantCommand.new(t))
	for t: Vector2i in _fields:
		if not b.state.world.is_tilled(t) or b.state.world.terrain_at(t) == Terrain.TILLED_WET:
			continue
		if not _can_ready():
			b.problem("watering can not filled")
			return
		b._wait_action_ready(Farming.STAMINA_COST)
		if b.reach(t) and b.hold_tool(&"watering_can"):
			b.act(WaterCommand.new(t))


## True when a watering can with uses left is held (refilled at the nearest water).
func _can_ready() -> bool:
	if not b.hold_tool(&"watering_can"):
		return false
	if Farming.can_uses(Farming.held_stack(b.player)) > 0:
		return true
	var water: Vector2i = _nearest_water()
	if water == Vector2i(-1, -1) or not b.reach(water):
		return false
	b._wait_action_ready(Farming.STAMINA_COST)
	b.hold_tool(&"watering_can")
	return b.act(WaterCommand.new(water)) and Farming.can_uses(Farming.held_stack(b.player)) > 0


func _nearest_water() -> Vector2i:
	var map: WorldMap = b.state.world.map
	var here: Vector2i = b.my_tile()
	for r: int in range(1, 60):
		for dy: int in range(-r, r + 1):
			for dx: int in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var t: Vector2i = here + Vector2i(dx, dy)
				if map.terrain_at(t) == Terrain.WATER_SHALLOW and not b.free_neighbours(t).is_empty():
					return t
	return Vector2i(-1, -1)


## Keeps the fields going (mornings) until a harvest happened.
func _finish_farm() -> void:
	while b.harvests == 0 and not b.out_of_time() and not _fields.is_empty() \
			and b.count(&"watering_can") + b.count(&"watering_can_full") > 0:
		b.travel(_workbench + Vector2i(-1, 1))
		var day: int = b.state.clock.day
		# Wait for the evening, sleep; _evening runs the morning chores.
		b.wait_until(func() -> bool: return b.state.clock.hour() >= 19 or b.state.clock.day > day,
				ClockState.TICKS_PER_DAY)
		_evening()


# --- night fights and the troll ----------------------------------------------------------

## Hunts a goblin when none came along on the way.
func _goblin() -> void:
	if b.kills.get(&"goblin", 0) == 0:
		b.hunt(&"goblin", 1, b.hunting_ground(&"goblin", _origin))


## Stays out after dark near home until skeletons were killed (the smith wants 3).
func _skeletons() -> void:
	if b.kills.get(&"skeleton", 0) >= 3:
		return
	var near_home: Vector2i = b.hunting_ground(&"skeleton", _origin, 30)
	b.travel(near_home)
	var night: Callable = func() -> bool: return b.state.clock.is_night()
	b.wait_until(night, ClockState.TICKS_PER_DAY)
	b.hunt(&"skeleton", 3, near_home, 14, 3000)


func _troll() -> void:
	var lair: Rect2i = b.state.world.map.lair_rect(WorldGen.LAIR_TROLL)
	b.allow_boss = true
	if OS.get_environment("PLAYTHROUGH_TRACE") == "1":
		b.trace_every = 20
	while not b.state.world.is_boss_defeated(&"forest_troll") and _troll_attempts < 4 and not b.out_of_time():
		_troll_attempts += 1
		b.note("troll attempt %d" % _troll_attempts)
		b.travel(b._free_near(WorldMap.entrance_tile(lair) + Vector2i(0, 3)),
				func() -> bool: return LairBoss.living_boss(b.state, &"forest_troll") != null)
		var boss: EntityState = LairBoss.living_boss(b.state, &"forest_troll")
		if boss != null:
			b.fight_again(boss, 6000)
		b.collect_loot()
		if not b.state.world.is_boss_defeated(&"forest_troll"):
			b.note("troll HP %d" % (boss.hp if boss != null else -1))
			_evening()
	b.allow_boss = false
	b.talk_to(&"hermit")


# --- balance probes ----------------------------------------------------------------------

## The troll against a level-5 character with iron gear (sword + leather armor; the
## Hermit's potions and bandages), once dodging the telegraphed strikes and once trading
## blows. Spawning is off so only the troll fights. Prints the outcome of each.
func test_troll_probe_level_5_iron_gear() -> void:
	for dodging: bool in [true, false]:
		var result: Dictionary = _troll_probe(5, dodging)
		print("  troll probe L5 %s: %s" % ["dodging" if dodging else "no dodging", result])
		assert_true(result["won"], "level 5 with iron gear beats the troll (%s)" % result)
	if OS.get_environment("PLAYTHROUGH_PROBES") == "1":
		print("  troll probe L5 stone sword, no dodging: %s" % _troll_probe(5, false, &"stone_sword"))
		print("  troll probe L3 iron sword, no dodging: %s" % _troll_probe(3, false))
		print("  troll probe L8 iron sword, no dodging: %s" % _troll_probe(8, false))


func _troll_probe(level: int, dodging: bool, weapon: StringName = &"iron_sword") -> Dictionary:
	var sim: Simulation = Simulation.new_game(_seed)
	var bot: PlaythroughBot = PlaythroughBot.new(sim)
	bot.dodges = dodging
	bot.trace_every = 20 if OS.get_environment("PLAYTHROUGH_TRACE") == "1" else 0
	var state: GameState = sim.state
	state.world.enemy_spawning = false
	var p: PlayerState = bot.player
	p.level = level
	var points: int = (level - 1) * Progression.STAT_POINTS_PER_LEVEL
	for i: int in points:
		var key: StringName = PlaythroughBot.STAT_ORDER[i % PlaythroughBot.STAT_ORDER.size()]
		p.stats[key] += 1
	p.max_hp = Progression.max_hp_for(p.stats[&"vit"])
	p.hp = p.max_hp
	p.max_stamina = Progression.max_stamina_for(p.stats[&"agi"])
	p.skill_slots[0] = &"power_strike"
	if level >= 4:
		p.skill_slots[1] = &"lunge"
	p.equipment[&"weapon"] = weapon
	p.equipment[&"armor"] = &"leather_armor"
	p.inventory.set_slot(0, ItemStack.new(&"cooked_meat", 5))
	p.inventory.set_slot(1, ItemStack.new(&"health_potion", 3))
	p.inventory.set_slot(2, ItemStack.new(&"bandage", 5))
	var lair: Rect2i = state.world.map.lair_rect(WorldGen.LAIR_TROLL)
	bot._build_grid()
	var front: Vector2i = bot._free_near(WorldMap.entrance_tile(lair) + Vector2i(0, 3))
	# Walk up from below, or from another side when the lair stands on a shore.
	for offset: Vector2i in [Vector2i(0, 9), Vector2i(9, 0), Vector2i(-9, 0), Vector2i(0, -9)]:
		var start: Vector2i = bot._free_near(WorldMap.entrance_tile(lair) + offset)
		if start != Vector2i(-1, -1):
			p.position = PlaythroughBot.stand_position(start)
			if bot.path_to(front).size() > 1:
				break
	bot.allow_boss = true
	var hp0: int = p.hp
	var t0: int = state.tick
	bot.travel(front,
			func() -> bool: return LairBoss.living_boss(state, &"forest_troll") != null)
	var boss: EntityState = LairBoss.living_boss(state, &"forest_troll")
	if boss != null:
		bot.fight_again(boss, 3000)
	var won: bool = state.world.is_boss_defeated(&"forest_troll")
	return {"won": won, "troll_hp": boss.hp if boss != null and not won else 0,
			"player_hp": "%d/%d" % [p.hp, p.max_hp], "lost": hp0 - p.hp, "faints": bot.faints,
			"seconds": float(state.tick - t0) / ClockState.TICKS_PER_SECOND, "heals": bot.heals,
			"strikes": bot.enemy_strikes, "hits": bot.hits_taken, "damage": bot.damage_taken,
			"dodges": bot.dodges_done, "rejections": bot.rejections}

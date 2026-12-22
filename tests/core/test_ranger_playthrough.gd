extends TestCase
## The Ranger's quest chain played by PlaythroughBot in a real version 2 world (task 26c):
## from a prepared level-8 character with iron gear near his cabin to his thanks for the
## dead yeti, through commands only. Prints the timeline. PLAYTHROUGH_SEED plays another
## seed, PLAYTHROUGH_TRACE=1 traces the yeti fight.

const WORLD_SEED: int = 42
const LEVEL: int = 8
const START_DISTANCE_TILES: int = 14
const DAY_LIMIT: int = 5
const YETI_ATTEMPTS: int = 4
const CHAIN: Array[StringName] = [&"ranger_snowberries", &"ranger_wolves", &"ranger_lanterns", &"ranger_cave",
	&"ranger_yeti"]

var b: PlaythroughBot


func test_ranger_chain_in_a_real_world() -> void:
	var world_seed: int = int(OS.get_environment("PLAYTHROUGH_SEED")) if OS.has_environment("PLAYTHROUGH_SEED") else WORLD_SEED
	b = PlaythroughBot.new(Simulation.new_game(world_seed))
	b.tick_limit = DAY_LIMIT * ClockState.TICKS_PER_DAY
	assert_eq(b.state.world.gen_version, WorldGen.VERSION_FROZEN_NORTH)
	_prepare()
	b.note("seed %d: Ranger at %s, ice cave at %s" % [world_seed, _door(), _cave().position])
	var attempts: int = _play()
	for line: String in b.timeline:
		print("  " + line)
	for line: String in b.problems:
		print("  problem: " + line)
	print("  ticks %d, kills %s, faints %d, heals %d, yeti attempts %d, rejections %s" % [b.ticks_run, b.kills, b.faints,
			b.heals, attempts, b.rejections])
	print("  inventory %s | equipped %s" % [b.inventory_line(), b.player.equipment])
	for quest_id: StringName in CHAIN:
		assert_eq(b.quest(quest_id), Quests.STATUS_DONE, quest_id)
	assert_true(b.state.world.is_boss_defeated(&"yeti"), "yeti dead")
	assert_eq(b.player.equipment.get(&"armor"), &"fur_armor", "made from the wolves and his leather")
	assert_true(b.count(&"frost_shield") > 0 or b.player.equipment.get(&"shield") == &"frost_shield", "his shield")


func _door() -> Vector2i:
	return WorldMap.entrance_tile(b.state.world.map.dwellings[&"ranger"])


func _cave() -> Rect2i:
	return b.state.world.map.lair_rect(WorldGen.LAIR_ICE_CAVE)


## The character a player has after the Hermit's chain, a walk away from the cabin.
func _prepare() -> void:
	var p: PlayerState = b.player
	p.level = LEVEL
	for i: int in (LEVEL - 1) * Progression.STAT_POINTS_PER_LEVEL:
		p.stats[PlaythroughBot.STAT_ORDER[i % PlaythroughBot.STAT_ORDER.size()]] += 1
	p.max_hp = Progression.max_hp_for(p.stats[&"vit"])
	p.hp = p.max_hp
	p.max_stamina = Progression.max_stamina_for(p.stats[&"agi"])
	p.skill_slots[0] = &"power_strike"
	p.skill_slots[1] = &"lunge"
	p.equipment[&"weapon"] = &"iron_sword"
	p.equipment[&"armor"] = &"iron_armor"
	p.equipment[&"shield"] = &"iron_shield"
	for item: Array in [[&"workbench", 1], [&"iron_axe", 1], [&"cooked_meat", 10], [&"health_potion", 5], [&"bandage", 5]]:
		p.inventory.add(item[0], item[1])
	var start: Vector2i = b._free_near(_door() + Vector2i(0, START_DISTANCE_TILES))
	for turn: Vector2i in [Vector2i(START_DISTANCE_TILES, 0), Vector2i(-START_DISTANCE_TILES, 0), Vector2i(0, -START_DISTANCE_TILES)]:
		if start != Vector2i(-1, -1):
			p.position = PlaythroughBot.stand_position(start)
			if b.path_to(_door()).size() > 1:
				break
		start = b._free_near(_door() + turn)


func _ready(quest_id: StringName) -> bool:
	return b.quest(quest_id) == Quests.STATUS_READY


## Plays the chain; returns how often the yeti was fought.
func _play() -> int:
	b.talk_to(&"ranger")
	for guard: int in 4: # it may eat some berries on the way
		if not _ready(&"ranger_snowberries"):
			b.gather([&"snowberry_bush"], &"snowberries", b.count(&"snowberries") + 2, &"", 80.0)
	b.talk_to(&"ranger")

	b.hunt(&"frost_wolf", 4, b.hunting_ground(&"frost_wolf", _door(), 24), 14, 14000)
	b.talk_to(&"ranger")

	var bench: Vector2i = b.find_site(_door() + Vector2i(0, 4), Vector2i(3, 1), 1)
	b.place(&"workbench", bench)
	if b.craft(&"fur_armor"):
		b.equip(&"fur_armor")
	for guard: int in 6:
		if b.count(&"ice_gel") < 4:
			b.hunt(&"ice_slime", 1, b.hunting_ground(&"ice_slime", _door(), 24), 14, 6000)
	b.gather([&"snowy_pine"], &"wood", 4, &"axe")
	b.craft(&"lantern", 2)
	b.place(&"lantern", bench + Vector2i(1, 0))
	b.place(&"lantern", bench + Vector2i(2, 0))
	b.talk_to(&"ranger")

	b.travel(_cave_front(), func() -> bool: return _ready(&"ranger_cave"))
	b.note("ice cave: %s" % b.quest(&"ranger_cave"))
	b.talk_to(&"ranger")
	if b.craft(&"frost_sword"):
		b.equip(&"frost_sword")

	b.allow_boss = true
	b.trace_every = 20 if OS.get_environment("PLAYTHROUGH_TRACE") == "1" else 0
	var attempts: int = 0
	while not b.state.world.is_boss_defeated(&"yeti") and attempts < YETI_ATTEMPTS and not b.out_of_time():
		attempts += 1
		b.note("yeti attempt %d" % attempts)
		b.travel(_cave_front(), func() -> bool:
			var there: EntityState = LairBoss.living_boss(b.state, &"yeti")
			return there != null and b._dist_to(there) < 120.0)
		var yeti: EntityState = LairBoss.living_boss(b.state, &"yeti")
		if yeti != null:
			b.fight_again(yeti, 6000)
			b.note("yeti HP %d" % maxi(yeti.hp, 0))
	b.allow_boss = false
	b.collect_loot()
	b.talk_to(&"ranger")
	return attempts


## A free tile in front of the ice cave that can be walked to.
func _cave_front() -> Vector2i:
	var entrance: Vector2i = WorldMap.entrance_tile(_cave())
	for offset: Vector2i in [Vector2i(0, 3), Vector2i(3, 0), Vector2i(-4, 0), Vector2i(0, -5)]:
		var tile: Vector2i = b._free_near(entrance + offset)
		if tile != Vector2i(-1, -1) and b.path_to(tile).size() > 1:
			return tile
	return entrance

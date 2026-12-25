extends TestCase
## Things worked out once and kept, so the simulation stays fast in a big fight: they must always
## say the same as working them out again. Results themselves are covered by FIGHT_HASH
## (test_combat_fight.gd) and the tests of each rule.

var f: CombatFixture


func before_each() -> void:
	f = CombatFixture.new()


# --- entities by id and kind (EntityLists) ----------------------------------------------

## What the lists of `state` have to be: found the slow way.
func _check_lists(state: GameState, note: String) -> void:
	var ids: Array[int] = []
	ids.assign(state.entities.keys())
	ids.sort()
	var kinds: Dictionary[StringName, Array] = {}
	var enemy_ids: Array[StringName] = []
	for id: int in ids:
		var e: EntityState = state.entities[id]
		var ids_of_kind: Array = kinds.get_or_add(e.kind, [])
		ids_of_kind.append(id)
		if e.kind == EntityState.KIND_ENEMY and not enemy_ids.has(e.def_id):
			enemy_ids.append(e.def_id)
	assert_eq(_ids(state.sorted_entities()), ids, "%s: all" % note)
	for kind: StringName in [EntityState.KIND_ENEMY, EntityState.KIND_NPC, EntityState.KIND_ANIMAL,
			EntityState.KIND_GROUND_ITEM, EntityState.KIND_PROJECTILE]:
		assert_eq(_ids(state.entities_of(kind)), kinds.get(kind, []), "%s: %s" % [note, kind])
	assert_eq(state.enemy_kinds(), enemy_ids, "%s: kinds of enemies" % note)


static func _ids(list: Array[EntityState]) -> Array:
	return list.map(func(e: EntityState) -> int: return e.id)


func test_entity_lists_follow_every_change() -> void:
	_check_lists(f.state, "empty")
	var slime: EntityState = f.enemy(&"slime", f.center() + Vector2(60, 0))
	var cow: EntityState = Animals.spawn(f.state, &"cow", f.center() + Vector2(0, 60))
	_check_lists(f.state, "an enemy and an animal")
	f.enemy(&"wolf", f.center() + Vector2(-60, 0))
	f.enemy(&"slime", f.center() + Vector2(-80, 0))
	_check_lists(f.state, "more enemies")
	Enemies.despawn(f.state, slime, "test")
	_check_lists(f.state, "one gone")
	# One goes and one comes: as many as before.
	Animals.despawn(f.state, cow, "test")
	f.enemy(&"goblin", f.center() + Vector2(80, 0))
	_check_lists(f.state, "one gone, one new")
	_check_lists(f.reloaded(), "loaded from a save")


func test_a_loop_over_the_entities_survives_changes_to_them() -> void:
	for i: int in 4:
		f.enemy(&"slime", f.center() + Vector2(40 + i * 20, 0))
	var seen: int = 0
	for e: EntityState in f.state.sorted_entities():
		seen += 1
		Enemies.despawn(f.state, e, "test")
		f.enemy(&"wolf", f.center() + Vector2(-60, 0))
		f.state.sorted_entities()
	assert_eq(seen, 4, "the ones that were there when the loop started")
	assert_eq(f.state.entities_of(EntityState.KIND_ENEMY).size(), 4)


func test_living_enemies_leave_out_the_dead() -> void:
	var a: EntityState = f.enemy(&"slime", f.center() + Vector2(60, 0))
	var b: EntityState = f.enemy(&"slime", f.center() + Vector2(80, 0))
	assert_eq(_ids(Enemies.living(f.state)), [a.id, b.id])
	a.hp = 0
	assert_eq(_ids(Enemies.living(f.state)), [b.id], "dead, but still on the map")


# --- the world --------------------------------------------------------------------------

func test_solid_footprints_are_those_of_the_houses_and_lairs() -> void:
	var map: WorldMap = WorldGen.generate(11)
	var solid: Dictionary[Vector2i, bool] = map.solid_footprints()
	var expected: int = 0
	for y: int in map.height:
		for x: int in map.width:
			var tile: Vector2i = Vector2i(x, y)
			var inside: bool = map.is_lair(tile)
			for npc: StringName in map.dwellings:
				inside = inside or WorldMap.dwelling_solid_rect(map.dwellings[npc]).has_point(tile)
			expected += 1 if inside else 0
			if inside != solid.has(tile):
				assert_eq(solid.has(tile), inside, "tile %s" % tile)
	assert_eq(solid.size(), expected)
	map.lairs[&"another"] = Rect2i(2, 2, 2, 2)
	assert_true(map.is_solid_footprint(Vector2i(3, 3)), "a new one counts at once")


func test_next_regrow_tick_is_the_earliest_of_all() -> void:
	var world: WorldState = f.state.world
	assert_eq(world.next_regrow_tick(), WorldState.MAX_TICK, "nothing to wait for")
	for i: int in 3:
		MapFixture.set_node(f.state, Vector2i(3 + i, 3), &"oak_tree")
	world.set_node_entry(Vector2i(3, 3), WorldState.make_node_entry(0, true, 900))
	world.set_node_entry(Vector2i(4, 3), WorldState.make_node_entry(0, true, 700))
	assert_eq(world.next_regrow_tick(), 700)
	world.set_node_entry(Vector2i(5, 3), WorldState.make_node_entry(2, false, 100))
	assert_eq(world.next_regrow_tick(), 700, "one that is only hit does not count")
	world.set_node_entry(Vector2i(4, 3), WorldState.make_node_entry(0, true, 1200))
	assert_eq(world.next_regrow_tick(), 900, "changed, as many as before")
	assert_eq(f.reloaded().world.next_regrow_tick(), 900, "after loading")
	world.node_state.erase(Vector2i(3, 3))
	assert_eq(world.next_regrow_tick(), 1200, "one is back")


## A room, a yard with a gap and the open field, asked for in many orders.
func test_shared_flood_results_are_those_of_a_fresh_flood() -> void:
	f = CombatFixture.new(5, 40)
	for i: int in 7:
		for tile: Vector2i in [Vector2i(4 + i, 4), Vector2i(4 + i, 10), Vector2i(4, 4 + i), Vector2i(10, 4 + i)]:
			f.place_wall(tile)
		for tile: Vector2i in [Vector2i(20 + i, 4), Vector2i(20 + i, 10), Vector2i(20, 4 + i)]:
			f.place_wall(tile)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new() # test setup only
	rng.seed = 3
	for round: int in 4:
		var known: Dictionary[Vector2i, bool] = {}
		for i: int in 40:
			var tile: Vector2i = Vector2i(rng.randi_range(2, 30), rng.randi_range(2, 14))
			var fresh: bool = Enclosure.is_enclosed(f.state, tile)
			assert_eq(Enclosure.is_enclosed(f.state, tile, known), fresh, "tile %s, question %d" % [tile, i])
	assert_true(Enclosure.is_enclosed(f.state, Vector2i(7, 7)), "the room is closed")
	assert_false(Enclosure.is_enclosed(f.state, Vector2i(23, 7)), "the yard is not")


# --- bodies -----------------------------------------------------------------------------

func test_everything_a_shot_can_touch_is_in_reach() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new() # test setup only
	rng.seed = 9
	for def_id: StringName in [&"slime", &"wolf", &"forest_troll", &"dragon"]:
		for i: int in 30:
			f.enemy(def_id, f.center() + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 200.0))
	var start: Vector2 = f.center()
	for travel: float in [0.0, 4.0, 60.0]:
		var near: Array[EntityState] = ProjectileSystem.in_reach(f.state.sorted_entities(), start, travel)
		assert_true(near.size() < f.state.entities.size(), "not everything, %s px" % travel)
		for e: EntityState in f.state.sorted_entities():
			if Enemies.body_center(e).distance_to(start) <= travel + e.radius + ProjectileSystem.PROJECTILE_RADIUS_PX:
				assert_true(near.has(e), "%s, %s px" % [e.def_id, travel])


## Most animals stand or eat most of the time, and are passed over then: whatever the full rules
## would do to one of these is nothing.
func test_a_resting_animal_misses_nothing() -> void:
	f = CombatFixture.new(5, 60)
	for i: int in 24:
		Animals.spawn(f.state, [&"cow", &"rabbit", &"deer", &"chicken", &"horse"][i % 5],
				f.center() + Vector2(-200 + i * 17, 60 if i % 2 == 0 else -60), i % 3 % 2)
	var system: AnimalSystem = AnimalSystem.new()
	var resting: int = 0
	var called: int = 0
	for tick: int in 400:
		f.player.is_sprinting = tick % 200 > 150
		f.player.last_move_tick = f.state.tick
		f.hold(&"wheat" if tick % 100 > 50 else &"wood")
		var holding: Dictionary[StringName, Array] = AnimalSystem._players_holding(f.state)
		var runners: Array[PlayerState] = AnimalSystem._runners(f.state)
		for animal: EntityState in Animals.all(f.state):
			if animal.forced_ticks_left > 0 or not AnimalSystem._is_resting(animal, f.state.tick, holding, runners):
				called += 1
				continue
			resting += 1
			animal.velocity = Vector2.ZERO
			var before: Dictionary = animal.to_dict()
			var events: Array[GameEvent] = []
			system._act(f.state, animal, holding, runners, events)
			if animal.to_dict() != before or not events.is_empty():
				assert_eq(animal.to_dict(), before, "%s, tick %d" % [animal.def_id, tick])
				return
		f.step()
	assert_true(resting > 1000 and called > 1000, "both happen: %d resting, %d not" % [resting, called])


## The same for a raider that stands before a wall.
func test_a_waiting_raider_misses_nothing() -> void:
	f = CombatFixture.new(3, 100)
	f.state.clock.day = 9
	f.state.clock.tick_in_day = ClockState.ticks_at(22)
	f.put_player(WorldState.tile_center(Vector2i(50, 50)))
	f.player.spawn_point = f.player.position
	for i: int in range(-4, 5):
		for tile: Vector2i in [Vector2i(50 + i, 46), Vector2i(50 + i, 54), Vector2i(46, 50 + i), Vector2i(54, 50 + i)]:
			f.state.world.put_structure(tile, WorldState.make_structure_entry(&"wall"))
	f.state.world.events.moon_active = true
	for i: int in 20:
		var def_id: StringName = [&"slime", &"wolf", &"goblin", &"cave_bat", &"skeleton"][i % 5]
		RaidSystem.enlist(f.with_ai(f.enemy(def_id, f.center() + Vector2.from_angle(TAU * i / 20) * 120.0, 100000)))
	var system: RaidSystem = RaidSystem.new()
	var waiting: int = 0
	var acting: int = 0
	for tick: int in 300:
		f.player.hp = 100
		if tick % 20 == 0:
			f.state.sorted_entities()[tick % 7].hp -= 1 # hit: it does not wait
		for e: EntityState in Enemies.living(f.state):
			if not RaidSystem.is_waiting(f.state, e):
				acting += 1
				continue
			waiting += 1
			var before: Dictionary = e.to_dict()
			var events: Array[GameEvent] = []
			system._tick_enemy(f.state, e, Enemies.def_of(e), f.state.rng.stream(EnemyAI.RNG_STREAM), events)
			if e.to_dict() != before or not events.is_empty():
				assert_eq(e.to_dict(), before, "%s, tick %d" % [e.def_id, tick])
				return
		f.step()
	assert_true(waiting > 300 and acting > 300, "both happen: %d waiting, %d not" % [waiting, acting])


# --- definitions ------------------------------------------------------------------------

## ContentHash covers every script variable of a definition. One that is filled in while playing
## (a cache) would tell two friends that they have different games. These are set or worked out
## when ContentDB loads the files, the same for everyone.
const NOT_FROM_THE_FILE: Array[String] = ["biome_ids", "lair_boss"]


func test_definitions_are_not_used_to_keep_things() -> void:
	var db: ContentDB = ContentDB.get_default()
	for kind: Dictionary in [db.items, db.nodes, db.recipes, db.crops, db.structures, db.enemies, db.skills, db.npcs,
			db.dialogues, db.quests, db.shops, db.barks, db.jobs, db.animals, db.buffs, db.loot_tables]:
		var def: Resource = kind.values()[0]
		for property: Dictionary in def.get_property_list():
			var usage: int = property["usage"]
			if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not NOT_FROM_THE_FILE.has(str(property["name"])):
				assert_true(usage & PROPERTY_USAGE_STORAGE != 0, "%s: %s is not exported"
						% [def.resource_path, property["name"]])

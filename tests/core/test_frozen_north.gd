extends TestCase
## The Frozen North's content and snow rules (SPEC 10.2): balance against the content it is
## measured by, gathering on snow, recipes, pumpkins, and what works on snow ground. Cold:
## test_warmth.gd; the yeti: test_lair_boss.gd; the map: worldgen/test_worldgen.gd.

const START: Vector2 = Vector2(168, 168) # feet on tile (10, 10)
const T: Vector2i = Vector2i(11, 10) # right of the player

var _state: GameState
var _sim: Simulation
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 6)
	_state.world.map.terrain.fill(Terrain.SNOW)
	_player = MapFixture.add_player(_state, START)
	_player.facing = Vector2i.RIGHT
	_sim = Simulation.new(_state)


func _hold(item_id: StringName) -> void:
	_player.inventory.set_slot(0, ItemStack.new(item_id, 1))
	_player.hotbar_index = 0
	_player.action_cooldown_ticks = 0


func _enemy(id: StringName) -> EnemyDef:
	return ContentDB.enemy(id)


## Hits that land damage / hits it deals: hp x strength, relative to `base`.
func _strength_ratio(id: StringName, base: StringName) -> Array[float]:
	var a: EnemyDef = _enemy(id)
	var b: EnemyDef = _enemy(base)
	return [float(a.hp) / b.hp, float(a.strength) / b.strength]


func _assert_ratio(id: StringName, base: StringName, want: float) -> void:
	for ratio: float in _strength_ratio(id, base):
		assert_true(absf(ratio - want) <= 0.2, "%s is about %.1f x %s (hp, strength: %s)" % [id, want, base,
				_strength_ratio(id, base)])


func test_enemies_against_their_warmer_cousins() -> void:
	_assert_ratio(&"frost_wolf", &"wolf", 1.7)
	_assert_ratio(&"ice_slime", &"slime", 2.0)
	_assert_ratio(&"frost_archer", &"skeleton", 1.4)
	_assert_ratio(&"yeti", &"forest_troll", 1.5)
	for id: StringName in [&"frost_wolf", &"ice_slime", &"frost_archer"]:
		assert_eq(_enemy(id).biome_ids, [Terrain.SNOW] as Array[int], "%s lives on snow" % id)
	var wolf: EnemyDef = _enemy(&"frost_wolf")
	assert_eq([wolf.pack_min, wolf.pack_max, wolf.pack_alert], [2, 3, true])
	var archer: EnemyDef = _enemy(&"frost_archer")
	assert_true(archer.night_only and archer.keep_min_px > 0.0, "at night, keeps its distance")
	assert_eq(EnemyDef.attack_projectile_item(archer.primary_attack()), &"arrow")


func test_snow_spawns_only_snow_kinds() -> void:
	var rng: RandomNumberGenerator = _state.rng.stream(&"test")
	_state.world.map.ring.fill(3)
	var kinds: Dictionary[StringName, bool] = {}
	for i: int in 200:
		kinds[SpawnSystem.pick_def(_state, T, rng).id] = true
	assert_true(kinds.has(&"frost_wolf") and kinds.has(&"ice_slime") and kinds.size() == 2, "by day: %s" % [kinds])
	_state.clock.tick_in_day = ClockState.ticks_at(23)
	for i: int in 200:
		kinds[SpawnSystem.pick_def(_state, T, rng).id] = true
	assert_true(kinds.has(&"frost_archer") and kinds.size() == 3, "at night: %s" % [kinds])


func test_frost_gear_is_one_tier_above_iron() -> void:
	assert_true(ContentDB.item(&"frost_sword").damage > ContentDB.item(&"iron_sword").damage)
	for kind: String in ["axe", "pickaxe"]:
		assert_eq(ContentDB.item(StringName("frost_" + kind)).tool_tier, ItemDef.TIER_IRON + 1)
	var shield: ItemDef = ContentDB.item(&"frost_shield")
	assert_true(shield.defense > ContentDB.item(&"iron_shield").defense)
	assert_true(shield.block_fraction > ContentDB.item(&"iron_shield").block_fraction)
	assert_eq(ContentDB.recipe(&"frost_bar").inputs, {&"iron_bar": 1, &"frost_crystal": 2})
	assert_eq(ContentDB.recipe(&"frost_bar").station, &"furnace")
	assert_eq(ContentDB.item(&"fur_armor").warmth, 1)
	for id: StringName in ContentDB.item_ids():
		if id != &"fur_armor":
			assert_eq(ContentDB.item(id).warmth, 0, "%s does not warm" % id)


func test_gathering_the_snow_nodes() -> void:
	var expected: Dictionary = {
		&"snowy_pine": [&"stone_axe", &"wood"], &"snowberry_bush": [&"wood", &"snowberries"],
		&"frost_crystal_rock": [&"iron_pickaxe", &"frost_crystal"],
	}
	for node_id: StringName in expected:
		MapFixture.set_node(_state, T, node_id)
		_state.world.node_state.clear()
		_hold(expected[node_id][0])
		var item: StringName = expected[node_id][1]
		var before: int = _player.inventory.count_of(item)
		for i: int in 40:
			_player.action_cooldown_ticks = 0
			_player.stamina = _player.max_stamina
			_sim.submit(GatherCommand.new(T))
			_sim.step()
			if _state.world.is_node_depleted(T):
				break
		assert_true(_state.world.is_node_depleted(T), "%s gathered" % node_id)
		assert_true(_player.inventory.count_of(item) > before, "%s gives %s" % [node_id, item])


func test_frost_crystal_needs_the_iron_pickaxe() -> void:
	MapFixture.set_node(_state, T, &"frost_crystal_rock")
	var works: Dictionary = {&"copper_pickaxe": false, &"iron_pickaxe": true, &"frost_pickaxe": true}
	for tool: StringName in works:
		_state.world.node_state.clear()
		_hold(tool)
		_sim.submit(GatherCommand.new(T))
		_sim.step()
		assert_eq(_state.world.node_state.has(T), works[tool], "%s chips the crystal" % tool)


func test_snow_cannot_be_tilled_or_planted() -> void:
	_hold(&"hoe")
	assert_ne(TillCommand.new(T).validate(_state), "", "snow is no soil")
	_state.world.map.terrain[_state.world.map.index_of(T)] = Terrain.GRASS
	assert_eq(TillCommand.new(T).validate(_state), "", "grass is")
	_state.world.map.terrain[_state.world.map.index_of(T)] = Terrain.SNOW
	_hold(&"pumpkin_seeds")
	assert_ne(PlantCommand.new(T).validate(_state), "", "nothing grows on snow")


func test_building_on_snow() -> void:
	for id: StringName in [&"wall", &"floor", &"campfire", &"lantern"]:
		_state.world.structures.clear()
		_hold(id)
		_sim.submit(PlaceStructureCommand.new(T))
		_sim.step()
		assert_true(_state.world.structure_id_at(T) == id or _state.world.floor_at(T) == id, "%s placed" % id)
	assert_true(ContentDB.structure(&"lantern").light_radius_tiles > ContentDB.structure(&"torch").light_radius_tiles)


func test_pumpkins() -> void:
	var crop: CropDef = ContentDB.crop_for_seed(&"pumpkin_seeds")
	assert_eq(crop.id, &"pumpkin")
	assert_eq(NodeDef.drop_item_id(crop.harvest[0]), &"pumpkin")
	var sold: bool = false
	for entry: Dictionary in ContentDB.shop(&"farmer").entries:
		if ShopDef.entry_item(entry) == &"pumpkin_seeds":
			sold = SerialUtil.to_int(entry.get("buy"), 0) > 0
	assert_true(sold, "the Farmer sells the seeds")


## Every new item can be made, gathered, bought or looted (ice_boulder is only thrown).
func test_every_new_item_is_obtainable() -> void:
	var sources: Dictionary[StringName, bool] = {}
	for id: StringName in ContentDB.recipe_ids():
		sources[ContentDB.recipe(id).output] = true
	for id: StringName in ContentDB.node_ids():
		for drop: Dictionary in ContentDB.node(id).drops:
			sources[NodeDef.drop_item_id(drop)] = true
	for id: StringName in ContentDB.enemy_ids():
		for drop: Dictionary in ContentDB.enemy(id).loot:
			sources[NodeDef.drop_item_id(drop)] = true
	for id: StringName in ContentDB.crop_ids():
		for drop: Dictionary in ContentDB.crop(id).harvest:
			sources[NodeDef.drop_item_id(drop)] = true
	for entry: Dictionary in ContentDB.shop(&"farmer").entries:
		if SerialUtil.to_int(entry.get("buy"), 0) > 0:
			sources[ShopDef.entry_item(entry)] = true
	for id: StringName in [&"snowberries", &"ice_gel", &"frost_pelt", &"frost_crystal", &"yeti_horn", &"frost_bar",
			&"frost_sword", &"frost_axe", &"frost_pickaxe", &"frost_shield", &"fur_armor", &"lantern", &"snowberry_jam",
			&"hot_stew", &"pumpkin", &"pumpkin_seeds", &"pumpkin_soup"]:
		assert_true(sources.has(id), "%s has a source" % id)


## Hooks for the Ranger (task 26c): his quests' reach and kill objectives, and the
## directions tokens.
func test_ranger_and_ice_cave_objectives() -> void:
	var map: WorldMap = _state.world.map
	map.dwellings[&"ranger"] = Rect2i(2, 2, 3, 3)
	map.lairs[WorldGen.LAIR_ICE_CAVE] = Rect2i(15, 10, 2, 2)
	var cave: Dictionary = {"type": &"reach", "target": &"ice_cave", "radius": 3}
	assert_eq(Quests.reach_rect(_state, cave), Rect2i(15, 10, 2, 2))
	assert_false(Quests.reached(_state, _player, cave))
	_player.position = LairBoss.feet_on_tile(Vector2i(13, 10), Collision.PLAYER_BOX)
	assert_true(Quests.reached(_state, _player, cave), "at the ice cave")
	assert_eq(Quests.reach_rect(_state, {"type": &"reach", "target": &"ranger"}), Rect2i(2, 2, 3, 3))
	assert_eq(Quests.reach_rect(_state, {"type": &"reach", "target": &"lair"}), Rect2i(), "no troll lair here")
	assert_eq(Dialogue.format(_state, "{ice_cave_dir}, {ranger_dir}", &"ranger"), "south-east, here")
	var quest: QuestDef = QuestDef.new()
	quest.id = &"q"
	quest.giver = &"ranger"
	quest.title = "Q"
	quest.description = "Q"
	quest.offer_node = &"o"
	quest.progress_node = &"p"
	quest.complete_node = &"c"
	quest.objectives = [cave, {"type": &"kill", "target": &"yeti", "count": 1}, {"type": &"reach", "target": &"ranger"}]
	assert_eq(quest.validate(), PackedStringArray())
	assert_true(NpcDef.HOMES.has(WorldGen.NPC_RANGER))

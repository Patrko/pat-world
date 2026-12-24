extends TestCase
## The special weapons (SPEC 11.7): bombs, staffs, boomerang, war hammer, crossbow, grapple
## hook, star sword and star pickaxe. Rules: SpecialWeapons, ThrownWeapons, Grapple, Blast.

const FAR_ENEMY: StringName = &"slime"

var f: CombatFixture


func before_each() -> void:
	f = CombatFixture.new()
	f.sim.remove_system(EnemyAISystem)
	f.sim.remove_system(AnimalSystem)
	f.sim.remove_system(SpawnSystem)


func _attack(aim: Vector2 = Vector2.RIGHT, distance: int = 0) -> Array[GameEvent]:
	return f.step(AttackCommand.new(aim, distance))


func _staff(item_id: StringName, crystals: int = 2) -> void:
	f.hold(item_id)
	f.player.inventory.set_slot(5, ItemStack.new(&"mana_crystal", crystals) if crystals > 0 else null)


func _friend(at: Vector2) -> PlayerState:
	var friend: PlayerState = MapFixture.add_player(f.state, at, 2)
	return friend


func _count(events: Array[GameEvent], type: StringName) -> int:
	return CombatFixture.of_type(events, type).size()


# --- Bomb ---------------------------------------------------------------------------------

func test_bomb_flies_over_walls_lies_and_explodes() -> void:
	f.hold(&"bomb", 3)
	for y: int in range(8, 13):
		f.place_wall(Vector2i(12, y))
	var enemy: EntityState = f.enemy(&"goblin", f.center() + Vector2(80, 0), 500)
	var events: Array[GameEvent] = _attack(Vector2.RIGHT, 80)
	var thrown: GameEvent = CombatFixture.of_type(events, &"projectile_spawned")[0]
	assert_eq([thrown.data["def_id"], thrown.data["style"], thrown.data["fuse"]], [&"bomb", &"bomb", 24])
	assert_almost_eq((thrown.data["target"] as Vector2).distance_to(f.center() + Vector2(80, 0)), 0.0, 0.01)
	assert_eq(f.player.inventory.count_of(&"bomb"), 2, "one is gone")
	events = f.steps(22)
	assert_eq(_count(events, &"explosion"), 0, "the fuse still burns")
	assert_eq(f.state.entities[int(thrown.data["entity_id"])].velocity, Vector2.ZERO, "it lies there")
	events = f.steps(1)
	var boom: GameEvent = CombatFixture.of_type(events, &"explosion")[0]
	assert_eq([boom.data["source"], boom.player_id], [&"bomb", 1])
	assert_almost_eq((boom.data["position"] as Vector2).x, f.center().x + 80.0, 0.01)
	assert_true(enemy.hp < 500, "hurt behind the wall")
	assert_eq(f.state.world.structure_id_at(Vector2i(12, 10)), &"wall")
	assert_eq(f.state.world.structure_int(Vector2i(12, 10), "hp", -1), -1, "walls are not damaged")


func test_bomb_range_is_cut() -> void:
	f.hold(&"bomb")
	var spawned: GameEvent = CombatFixture.of_type(_attack(Vector2.RIGHT, 5000), &"projectile_spawned")[0]
	assert_almost_eq((spawned.data["target"] as Vector2).x, f.center().x + 112.0, 0.01, "7 tiles")
	assert_eq(AttackCommand.new(Vector2.RIGHT, -4).validate(f.state), "bad distance")


func test_bomb_breaks_nodes_by_tier_and_spares_what_belongs_to_players() -> void:
	f.hold(&"bomb")
	var at: Vector2i = Vector2i(15, 10)
	MapFixture.set_node(f.state, at, &"rock")
	MapFixture.set_node(f.state, at + Vector2i(1, 0), &"iron_rock")
	MapFixture.set_node(f.state, at + Vector2i(0, 1), &"obsidian_rock")
	f.state.world.structures[at + Vector2i(0, -1)] = WorldState.make_structure_entry(&"fence")
	f.state.world.crops[at + Vector2i(-1, 0)] = WorldState.make_crop_entry(&"wheat", 1, 0, false)
	var pet: EntityState = Animals.spawn(f.state, &"sheep", WorldMap.tile_to_world(at + Vector2i(1, 1)), 1)
	var wild: EntityState = Animals.spawn(f.state, &"cow", WorldMap.tile_to_world(at + Vector2i(-1, 1)))
	var friend: PlayerState = _friend(WorldMap.tile_to_world(at + Vector2i(-1, -1)))
	var pet_hp: int = pet.hp
	var wild_hp: int = wild.hp
	var pet_at: Vector2 = pet.position
	var friend_at: Vector2 = friend.position
	_attack(Vector2(1, 0), int(WorldState.tile_center(at).x - f.center().x))
	var events: Array[GameEvent] = f.steps(30)
	assert_true(f.state.world.is_node_depleted(at), "rock broken")
	assert_true(f.state.world.is_node_depleted(at + Vector2i(1, 0)), "iron rock broken")
	assert_false(f.state.world.is_node_depleted(at + Vector2i(0, 1)), "obsidian is too hard")
	assert_eq(_count(events, &"node_depleted"), 2)
	var dropped: Array[StringName] = []
	for entity: EntityState in f.state.entities.values():
		if entity.kind == EntityState.KIND_GROUND_ITEM:
			dropped.append(entity.def_id)
	assert_true(dropped.has(&"stone") and dropped.has(&"iron_ore"), "the drops lie there")
	assert_eq(f.state.world.structure_id_at(at + Vector2i(0, -1)), &"fence")
	assert_true(f.state.world.crops.has(at + Vector2i(-1, 0)))
	assert_eq(pet.hp, pet_hp, "a tamed animal is not hurt")
	assert_ne(pet.position, pet_at, "but pushed")
	assert_true(wild.hp < wild_hp, "a wild one is")
	assert_eq(friend.hp, friend.max_hp, "a friend is not hurt")
	assert_ne(friend.position, friend_at, "but pushed")
	assert_eq(f.player.hp, f.player.max_hp, "the thrower stood far enough away")


func test_bomb_hurts_the_thrower_a_little_and_never_knocks_out() -> void:
	f.hold(&"bomb", 2)
	_attack(Vector2.RIGHT, 1)
	f.steps(30)
	assert_true(f.player.hp < f.player.max_hp and f.player.hp > f.player.max_hp - 20, "a little: %d" % f.player.hp)
	for hp: int in [1, 2, 4, 9]:
		var g: CombatFixture = CombatFixture.new()
		g.hold(&"bomb")
		g.player.hp = hp
		g.step(AttackCommand.new(Vector2.RIGHT, 1))
		g.steps(30)
		assert_true(g.player.hp > 0 and not g.player.fainted, "with %d HP" % hp)


# --- Staffs -------------------------------------------------------------------------------

func test_staff_charges() -> void:
	_staff(&"fire_staff", 0)
	assert_eq(Combat.charges_left(f.player), 0)
	assert_eq(CombatFixture.rejection(_attack()), "needs a mana crystal")
	_staff(&"fire_staff", 2)
	var per_crystal: int = ContentDB.item(&"fire_staff").charge_shots
	assert_eq(Combat.charges_left(f.player), 2 * per_crystal)
	var events: Array[GameEvent] = _attack()
	assert_eq(Combat.charges_left(f.player), 2 * per_crystal - 1)
	assert_eq(f.player.inventory.count_of(&"mana_crystal"), 1, "one crystal went into the staff")
	assert_eq(CombatFixture.of_type(events, &"charges_changed")[0].data,
			{"item": &"fire_staff", "loaded": per_crystal - 1, "left": 2 * per_crystal - 1})
	assert_eq(Combat.charges_left(f.reloaded().players[1]), 2 * per_crystal - 1, "in the save")
	f.player.inventory.set_slot(5, null)
	for i: int in per_crystal - 1:
		f.player.action_cooldown_ticks = 0
		f.player.stamina = 100.0
		assert_eq(CombatFixture.rejection(_attack()), "", "shot %d" % i)
	f.player.action_cooldown_ticks = 0
	assert_eq(CombatFixture.rejection(_attack()), "needs a mana crystal", "empty")
	assert_eq(f.player.inventory.get_slot(0).data, {}, "an empty staff keeps no data")
	f.hold(&"iron_sword")
	assert_eq(Combat.charges_left(f.player), 0, "no staff")


func test_fireball_explodes_and_burns() -> void:
	_staff(&"fire_staff")
	var first: EntityState = f.enemy(&"goblin", f.center() + Vector2(60, 0), 400)
	var second: EntityState = f.enemy(&"goblin", f.center() + Vector2(74, 10), 400)
	var far: EntityState = f.enemy(&"goblin", f.center() + Vector2(120, 0), 400)
	_attack()
	var events: Array[GameEvent] = f.steps(12)
	assert_eq(CombatFixture.of_type(events, &"explosion")[0].data["source"], &"fireball")
	assert_true(first.hp < 400 and second.hp < 400, "both in the blast")
	assert_eq(far.hp, 400)
	assert_true(StatusEffects.has(first, StatusEffects.BURNING) and StatusEffects.has(second, StatusEffects.BURNING))


func test_fireball_stops_at_walls_and_leaves_friends_alone() -> void:
	_staff(&"fire_staff")
	f.place_wall(Vector2i(13, 10))
	var friend: PlayerState = _friend(f.player.position + Vector2(24, 0))
	_attack()
	var events: Array[GameEvent] = f.steps(12)
	var boom: Vector2 = CombatFixture.of_type(events, &"explosion")[0].data["position"]
	assert_eq(WorldMap.world_to_tile(boom), Vector2i(12, 10), "in front of the wall")
	assert_eq(friend.hp, friend.max_hp)
	assert_true(friend.effects.is_empty())


func test_ice_shards_freeze_a_cone() -> void:
	_staff(&"ice_staff")
	var bodies: Array[EntityState] = []
	for degrees: float in [-13.0, 0.0, 13.0]:
		bodies.append(f.enemy(&"goblin", f.center() + Vector2.RIGHT.rotated(deg_to_rad(degrees)) * 60.0, 300))
	assert_eq(_count(_attack(), &"projectile_spawned"), 3)
	f.steps(10)
	for body: EntityState in bodies:
		assert_true(body.hp < 300 and StatusEffects.has(body, StatusEffects.FROZEN))


func test_lightning_jumps_to_three_and_likes_water() -> void:
	_staff(&"lightning_staff")
	var chain: Array[EntityState] = []
	for i: int in 4:
		chain.append(f.enemy(&"goblin", f.center() + Vector2(50 + 40 * i, 0), 1000))
	StatusEffects.apply(chain[1], StatusEffects.WET, 100)
	var events: Array[GameEvent] = _attack()
	var bolt: GameEvent = CombatFixture.of_type(events, &"lightning_struck")[0]
	assert_eq(bolt.data["entity_ids"], [chain[0].id, chain[1].id, chain[2].id])
	assert_eq(bolt.data["wet"], [false, true, false])
	assert_eq((bolt.data["positions"] as Array).size(), 3)
	assert_eq(chain[3].hp, 1000, "three at most")
	var dry: int = 1000 - chain[0].hp
	var wet: int = 1000 - chain[1].hp
	assert_true(wet > roundi(1.5 * dry), "wet: %d against %d" % [wet, dry])


func test_lightning_needs_sight_and_flashes_into_nothing() -> void:
	_staff(&"lightning_staff")
	f.place_wall(Vector2i(12, 10))
	var hidden: EntityState = f.enemy(&"goblin", f.center() + Vector2(60, 0), 100)
	var bolt: GameEvent = CombatFixture.of_type(_attack(), &"lightning_struck")[0]
	assert_eq([bolt.data["entity_ids"], (bolt.data["positions"] as Array).size()], [[], 1])
	assert_eq(hidden.hp, 100)


func test_every_far_weapon_works_in_front_of_a_tree() -> void:
	MapFixture.set_node(f.state, Vector2i(11, 10), &"oak_tree")
	for item_id: StringName in [&"bomb", &"fire_staff", &"ice_staff", &"lightning_staff", &"boomerang", &"grapple_hook"]:
		f.hold(item_id)
		assert_true(HeldItemActions.command_for(f.state, 1, Vector2i(11, 10)) is AttackCommand, String(item_id))
	f.hold(&"war_hammer")
	assert_true(HeldItemActions.command_for(f.state, 1, Vector2i(11, 10)) is GatherCommand, "a swing gathers first")


# --- Boomerang ----------------------------------------------------------------------------

func test_boomerang_hits_twice_and_comes_back() -> void:
	f.hold(&"boomerang")
	var enemy: EntityState = f.enemy(&"goblin", f.center() + Vector2(50, 0), 500)
	var events: Array[GameEvent] = _attack()
	assert_not_null(ThrownWeapons.boomerang_of(f.state, 1))
	assert_eq(f.player.inventory.count_of(&"boomerang"), 1, "it stays in the bag")
	events = f.steps(7)
	assert_eq(CombatFixture.rejection(_attack()), "the boomerang is still flying")
	events.append_array(f.steps(20))
	assert_eq(_count(events, &"enemy_hit"), 2, "out and back")
	assert_eq(_count(events, &"boomerang_turned"), 1)
	assert_eq(CombatFixture.of_type(events, &"projectile_removed")[0].data["reason"], "caught")
	assert_null(ThrownWeapons.boomerang_of(f.state, 1))
	assert_eq(CombatFixture.rejection(_attack()), "", "again")
	assert_true(enemy.hp < 500)


func test_boomerang_turns_at_walls_and_is_never_lost() -> void:
	f.hold(&"boomerang")
	f.place_wall(Vector2i(13, 10))
	_attack()
	var events: Array[GameEvent] = f.steps(12)
	assert_eq(CombatFixture.of_type(events, &"projectile_removed")[0].data["reason"], "caught")
	_attack()
	f.steps(2)
	# It cannot catch up with somebody far away: gone after 4 s, then it can be thrown again.
	f.put_player(f.center() + Vector2(-60, 0))
	ThrownWeapons.boomerang_of(f.state, 1).velocity = Vector2(0.01, 0)
	events = f.steps(ThrownWeapons.BOOMERANG_TICKS)
	assert_eq(CombatFixture.of_type(events, &"projectile_removed")[0].data["reason"], "lost")
	assert_eq(CombatFixture.rejection(_attack()), "")


# --- War hammer, crossbow -----------------------------------------------------------------

func test_war_hammer_slams_and_stuns() -> void:
	f.hold(&"war_hammer")
	var front: EntityState = f.enemy(&"goblin", f.center() + Vector2(20, 0), 900)
	var behind: EntityState = f.enemy(&"goblin", f.center() + Vector2(-20, 0), 900)
	var boss: EntityState = f.enemy(&"forest_troll", f.center() + Vector2(0, 30), 900)
	var frozen: EntityState = f.enemy(&"goblin", f.center() + Vector2(0, -20), 900)
	StatusEffects.apply(frozen, StatusEffects.FROZEN, 200)
	var events: Array[GameEvent] = _attack()
	assert_eq(CombatFixture.of_type(events, &"ground_slam")[0].data["radius"], 26.0)
	assert_eq(_count(events, &"enemy_hit"), 4, "all around")
	assert_eq(StatusEffects.ticks_left(front, StatusEffects.STUNNED), 29, "1.5 s")
	assert_eq(StatusEffects.ticks_left(behind, StatusEffects.STUNNED), 29)
	assert_eq(StatusEffects.ticks_left(boss, StatusEffects.STUNNED), 7, "0.4 s for a boss")
	assert_true(900 - frozen.hp > roundi(1.2 * (900 - front.hp)), "harder on the frozen")


func test_crossbow_goes_through_one_enemy() -> void:
	f.hold(&"crossbow")
	assert_eq(CombatFixture.rejection(_attack()), "no ammo")
	f.player.inventory.set_slot(3, ItemStack.new(&"arrow", 5))
	var row: Array[EntityState] = []
	for i: int in 3:
		row.append(f.enemy(&"goblin", f.center() + Vector2(40 + 30 * i, 0), 300))
	var spawned: GameEvent = CombatFixture.of_type(_attack(), &"projectile_spawned")[0]
	assert_eq([spawned.data["def_id"], spawned.data["style"]], [&"arrow", &"bolt"])
	assert_eq(f.player.inventory.count_of(&"arrow"), 4)
	f.steps(15)
	assert_true(row[0].hp < 300 and row[1].hp < 300, "two hit")
	assert_eq(row[2].hp, 300, "the third is safe")


# --- Grapple hook -------------------------------------------------------------------------

func _water_row(from_x: int, to_x: int) -> void:
	for x: int in range(from_x, to_x + 1):
		for y: int in range(0, 30):
			MapFixture.set_water(f.state, Vector2i(x, y))


func test_hook_pulls_the_player_over_water() -> void:
	f.hold(&"grapple_hook")
	_water_row(12, 14)
	MapFixture.set_node(f.state, Vector2i(16, 10), &"oak_tree")
	var events: Array[GameEvent] = _attack()
	var used: GameEvent = CombatFixture.of_type(events, &"grapple_used")[0]
	assert_eq(used.data["entity_id"], 0)
	var over_water: bool = false
	while f.player.forced_ticks_left > 0:
		over_water = over_water or Collision.is_box_blocked(f.state, f.player.position, Collision.PLAYER_BOX)
		f.steps(1)
	assert_true(over_water)
	assert_almost_eq(f.player.position.distance_to(used.data["landing"]), 0.0, 0.01)
	assert_false(Collision.is_box_blocked(f.state, f.player.position, Collision.PLAYER_BOX), "on dry land")
	assert_eq(WorldMap.world_to_tile(f.center()), Vector2i(15, 10), "at the tree")


func test_hook_never_drops_the_player_into_water() -> void:
	for how: String in ["hit", "faint", "leave", "save"]:
		before_each()
		f.hold(&"grapple_hook")
		_water_row(12, 14)
		MapFixture.set_node(f.state, Vector2i(16, 10), &"oak_tree")
		_attack()
		f.steps(1)
		assert_true(f.player.forced_ticks_left > 0, how)
		var player: PlayerState = f.player
		var state: GameState = f.state
		match how:
			"hit":
				Combat.damage_player(state, 1, 20, f.center() + Vector2(10, 0))
			"faint":
				SurvivalSystem.faint(player)
			"leave":
				Presence.leave(state, 1)
			"save":
				state = f.reloaded()
				SaveSanitizer.drop_unknown_content(state)
				player = state.players[1]
				var sim: Simulation = Simulation.new(state)
				while player.forced_ticks_left > 0:
					sim.step()
		if how == "hit":
			f.steps(12)
		assert_false(Collision.is_box_blocked(state, player.position, Collision.PLAYER_BOX), how)


func test_hook_says_why_not() -> void:
	f.hold(&"grapple_hook")
	assert_eq(CombatFixture.rejection(_attack()), "nothing to grab there")
	# A tree on an island of its own: nowhere to stand.
	_water_row(11, 20)
	f.put_player(Vector2(150, 165))
	MapFixture.set_node(f.state, Vector2i(14, 10), &"oak_tree")
	assert_eq(CombatFixture.rejection(_attack()), "no room to land there")
	var golem: EntityState = f.enemy(&"lava_golem", f.center() + Vector2(-60, 0))
	assert_eq(CombatFixture.rejection(_attack(Vector2.LEFT)), "it is too heavy")
	f.state.entities.erase(golem.id)
	f.place_wall(Vector2i(8, 10))
	assert_eq(CombatFixture.rejection(_attack(Vector2.LEFT)), "it is too close")
	f.player.mount = 77
	assert_eq(AttackCommand.new(Vector2.LEFT).validate(f.state), "you are riding")


func test_hook_pulls_light_things() -> void:
	f.hold(&"grapple_hook")
	var goblin: EntityState = f.enemy(&"goblin", f.center() + Vector2(80, 0))
	var used: GameEvent = CombatFixture.of_type(_attack(), &"grapple_used")[0]
	assert_eq(used.data["entity_id"], goblin.id)
	assert_true(StatusEffects.has(goblin, StatusEffects.STUNNED))
	f.steps(10)
	assert_almost_eq(Enemies.body_center(goblin).distance_to(f.center()), Grapple.PULLED_TO_PX, 0.1)
	assert_eq(f.player.position, CombatFixture.START, "the player stays")
	f.steps(10)
	var friend_pet: EntityState = Animals.spawn(f.state, &"sheep", f.player.position + Vector2(0, 60), 2)
	assert_eq(CombatFixture.rejection(_attack(Vector2.DOWN)), "nothing to grab there", "a friend's sheep")
	friend_pet.data[Animals.KEY_OWNER] = 0.0
	assert_eq(CombatFixture.rejection(_attack(Vector2.DOWN)), "", "a wild one")


# --- Star gear ----------------------------------------------------------------------------

func test_every_third_hit_sends_a_star() -> void:
	f.hold(&"star_sword")
	var near: EntityState = f.enemy(&"goblin", f.center() + Vector2(18, 0), 5000)
	var row: Array[EntityState] = []
	for i: int in 3:
		row.append(f.enemy(&"goblin", f.center() + Vector2(60 + 25 * i, 0), 500))
	var stars: Array[int] = []
	for i: int in 6:
		near.position = f.player.position + Vector2(18, 0)
		f.player.action_cooldown_ticks = 0
		f.player.stamina = 100.0
		var events: Array[GameEvent] = _attack()
		stars.append(_count(events, &"projectile_spawned"))
		if i == 2:
			assert_eq(CombatFixture.of_type(events, &"projectile_spawned")[0].data["style"], &"star")
		f.steps(14)
	assert_eq(stars, [0, 0, 1, 0, 0, 1])
	for body: EntityState in row:
		assert_true(body.hp < 500, "it flies through all of them")
	assert_eq(f.player.combo_hits, 0)
	f.state.entities.clear()
	f.player.action_cooldown_ticks = 0
	_attack()
	assert_eq(f.player.combo_hits, 0, "a miss does not count")


func test_star_pickaxe_mines_three_in_a_row() -> void:
	f.hold(&"star_pickaxe")
	for x: int in range(11, 15):
		MapFixture.set_node(f.state, Vector2i(x, 10), &"rock")
	var events: Array[GameEvent] = f.step(GatherCommand.new(Vector2i(11, 10)))
	assert_eq(_count(events, &"node_hit"), 3)
	assert_false(f.state.world.node_state.has(Vector2i(14, 10)), "not the fourth")
	f.hold(&"obsidian_pickaxe")
	f.player.action_cooldown_ticks = 0
	assert_eq(_count(f.step(GatherCommand.new(Vector2i(11, 10))), &"node_hit"), 1, "others mine one")


# --- Everything ---------------------------------------------------------------------------

func test_same_commands_same_state_also_through_a_save() -> void:
	var hashes: Array[String] = []
	for reload: bool in [false, false, true]:
		before_each()
		# Hunger and stamina are long fractions; a save rounds their last digit.
		f.sim.remove_system(SurvivalSystem)
		f.enemy(&"goblin", f.center() + Vector2(60, 5), 400)
		f.enemy(&"wolf", f.center() + Vector2(70, -10), 400)
		MapFixture.set_node(f.state, Vector2i(14, 11), &"rock")
		for item_id: StringName in [&"bomb", &"boomerang", &"fire_staff", &"ice_staff", &"lightning_staff", &"star_sword",
				&"war_hammer"]:
			_staff(item_id, 3)
			f.player.action_cooldown_ticks = 0
			f.player.stamina = 100.0
			_attack(Vector2.RIGHT, 60)
			f.steps(3)
			if reload:
				var hash_before: String = StateHash.of_state(f.state)
				f.state = f.reloaded()
				assert_eq(StateHash.of_state(f.state), hash_before, "round trip with a %s in the air" % item_id)
				f.player = f.state.players[1]
				f.sim = Simulation.new(f.state)
				f.sim.remove_system(EnemyAISystem)
				f.sim.remove_system(AnimalSystem)
				f.sim.remove_system(SpawnSystem)
				f.sim.remove_system(SurvivalSystem)
		f.steps(40)
		hashes.append(StateHash.of_state(f.state))
	assert_eq(hashes[0], hashes[1])
	assert_eq(hashes[0], hashes[2], "a save in between changes nothing")


func test_hostile_commands_are_refused() -> void:
	f.hold(&"bomb")
	for bad: Vector2 in [Vector2(NAN, 0), Vector2(INF, 1)]:
		assert_eq(AttackCommand.new(bad).validate(f.state), "aim is not finite")
	f.player.inventory.set_slot(0, ItemStack.new(&"fire_staff", 1, {"charges": 1.0e9}))
	assert_eq(Combat.charges_left(f.player), ContentDB.item(&"fire_staff").charge_shots, "bad data is cut")
	f.player.fainted = true
	assert_eq(AttackCommand.new(Vector2.RIGHT).validate(f.state), "player fainted")

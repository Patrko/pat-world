extends TestCase
## Companions (Pets), the dragon egg and riding (Riding), SPEC 11.3.

var f: CombatFixture


func before_each() -> void:
	f = CombatFixture.new()


func _animal(def_id: StringName, offset: Vector2, owner: int = 1) -> EntityState:
	return Animals.spawn(f.state, def_id, f.player.position + offset, owner)


func _press_e() -> Array[GameEvent]:
	return f.step(HeldItemActions.interact_for(f.state, 1, CombatInput.tile_in_front(f.player.position, f.player.facing)))


func _verb() -> String:
	return HudModel.interaction_verb(Interaction.target(f.state, 1))


# --- the wolf ---------------------------------------------------------------------------

func test_a_weak_wolf_can_be_tamed_with_a_bone() -> void:
	var wolf: EntityState = f.enemy(&"wolf", f.center() + Vector2(16, 0))
	f.hold(&"bone", 3)
	assert_eq(CombatFixture.rejection(f.step(AnimalCommand.new(wolf.id, Animals.ACTION_FEED))), "it is still too strong")
	wolf.hp = floori(ContentDB.enemy(&"wolf").hp * 0.4) - 1
	wolf.position = f.player.position + Vector2(16, 0)
	assert_eq(_verb(), "Feed")
	var events: Array[GameEvent] = _press_e()
	assert_false(f.state.entities.has(wolf.id), "no enemy any more")
	assert_eq(CombatFixture.of_type(events, &"enemy_despawned")[0].data["reason"], "tamed")
	var pet: EntityState = Pets.following(f.state, 1)
	if not assert_not_null(pet):
		return
	assert_eq([pet.kind, pet.def_id, Animals.owner_of(pet)], [EntityState.KIND_ANIMAL, &"wolf", 1])
	assert_eq(f.player.inventory.count_of(&"bone"), 2)
	assert_true(Enemies.living(f.state).is_empty())
	f.hold(&"")
	pet.position = f.player.position + Vector2(16, 0)
	assert_eq(_verb(), "Stay")


func test_other_enemies_cannot_be_tamed() -> void:
	var slime: EntityState = f.enemy(&"slime", f.center() + Vector2(14, 0), 1)
	f.hold(&"bone")
	assert_eq(CombatFixture.rejection(f.step(AnimalCommand.new(slime.id, Animals.ACTION_FEED))), "that does not work")
	assert_eq(_verb(), "")


func test_a_pet_follows_and_stays() -> void:
	var pet: EntityState = _animal(&"wolf", Vector2(100, 0))
	f.steps(60)
	assert_true(pet.position.distance_to(f.player.position) < 32.0, "it came")
	pet.position = f.player.position + Vector2(16, 0)
	assert_eq(CombatFixture.of_type(_press_e(), &"pet_following")[0].data, {"entity_id": pet.id, "following": false})
	f.player.position = Vector2(400, 168)
	f.steps(120)
	assert_true(pet.position.distance_to(Vector2(184, 168)) < 40.0, "it stays")
	f.player.position = pet.position - Vector2(16, 0)
	f.player.facing = Vector2i.RIGHT
	assert_eq(_verb(), "Follow")
	_press_e()
	assert_eq(Pets.following(f.state, 1), pet)


func test_only_one_pet_follows() -> void:
	var first: EntityState = _animal(&"wolf", Vector2(20, 0))
	var second: EntityState = _animal(&"penguin", Vector2(-20, 0))
	Pets.set_following(f.state, second, true)
	assert_eq([Animals.is_staying(first), Animals.is_staying(second)], [true, false])
	Pets.set_following(f.state, first, true)
	assert_eq([Animals.is_staying(first), Animals.is_staying(second)], [false, true])
	var other: PlayerState = MapFixture.add_player(f.state, Vector2(300, 300), 2)
	var theirs: EntityState = _animal(&"wolf", Vector2(30, 30), other.id)
	Pets.set_following(f.state, theirs, true)
	assert_eq(Pets.following(f.state, 1), first, "everybody has his own")


## A wild one that was there before the pet it takes the place of (its id is lower).
func test_a_new_pet_sends_the_old_one_home() -> void:
	var penguin: EntityState = _animal(&"penguin", Vector2(-20, 0), 0)
	var wolf: EntityState = _animal(&"wolf", Vector2(20, 0))
	Animals.tame(f.state, penguin, 1)
	assert_eq([Animals.is_staying(penguin), Animals.is_staying(wolf)], [false, true])


func test_a_pet_far_away_comes_at_once() -> void:
	var state: GameState = MapFixture.grass_state(100, 40, 2)
	var player: PlayerState = MapFixture.add_player(state, Vector2(1400, 300))
	var pet: EntityState = Animals.spawn(state, &"wolf", Vector2(200, 300), 1)
	var sim: Simulation = Simulation.new(state)
	sim.step()
	assert_true(pet.position.distance_to(player.position) < 40.0)
	assert_false(Collision.is_box_blocked(state, pet.position, Enemies.box_of(pet)))


func test_a_pet_that_cannot_reach_its_owner_comes_after_a_while() -> void:
	for x: int in range(18, 23):
		for y: int in range(18, 23):
			if x == 18 or x == 22 or y == 18 or y == 22:
				f.place_wall(Vector2i(x, y))
	f.player.position = WorldMap.tile_to_world(Vector2i(5, 5))
	var pet: EntityState = Animals.spawn(f.state, &"wolf", WorldMap.tile_to_world(Vector2i(20, 20)), 1)
	f.steps(Pets.FAR_TICKS + 5)
	assert_true(pet.position.distance_to(f.player.position) < 40.0)


func test_a_pet_fights_what_its_owner_fights() -> void:
	var pet: EntityState = _animal(&"wolf", Vector2(-20, 0))
	var calm: EntityState = f.enemy(&"slime", f.center() + Vector2(0, 90))
	f.sim.remove_system(EnemyAISystem)
	f.steps(40)
	assert_eq(calm.hp, ContentDB.enemy(&"slime").hp, "it leaves the others alone")
	f.engage(calm)
	var events: Array[GameEvent] = []
	for i: int in 400:
		events.append_array(f.step())
		if not f.state.entities.has(calm.id):
			break
	assert_false(f.state.entities.has(calm.id), "the slime is gone")
	assert_true(CombatFixture.of_type(events, &"pet_attacked").size() >= 1)
	assert_eq(CombatFixture.of_type(events, &"enemy_killed")[0].data["killer"], 1, "its owner's kill")
	assert_true(pet.hp > 0)


func test_a_pet_falls_and_gets_up() -> void:
	var pet: EntityState = _animal(&"wolf", Vector2(16, 0))
	pet.hp = 3
	var events: Array[GameEvent] = Pets.strike(f.state, f.player.position, Vector2.RIGHT, 40.0, 360.0, 30)
	assert_eq([CombatFixture.of_type(events, &"pet_hit").size(), CombatFixture.of_type(events, &"pet_fell").size()], [1, 1])
	assert_true(Pets.is_down(pet) and f.state.entities.has(pet.id))
	assert_true(Pets.strike(f.state, f.player.position, Vector2.RIGHT, 40.0, 360.0, 30).is_empty(), "left alone now")
	f.steps(Pets.DOWN_TICKS - 5)
	assert_true(Pets.is_down(pet))
	assert_eq(CombatFixture.of_type(f.steps(10), &"pet_got_up").size(), 1)
	assert_true(pet.hp >= 22 and not Pets.is_down(pet))


func test_an_enemy_hits_a_pet_in_its_way() -> void:
	var pet: EntityState = _animal(&"wolf", Vector2(10, 0))
	Pets.set_following(f.state, pet, true)
	var wolf: EntityState = f.enemy(&"wolf", f.center() + Vector2(22, 0), 500)
	f.engage(wolf)
	var events: Array[GameEvent] = f.steps_until(&"pet_hit", 200)
	assert_eq(CombatFixture.of_type(events, &"pet_hit").size(), 1)
	assert_true(pet.hp < 45)


func test_a_pet_waits_while_its_owner_is_away() -> void:
	MapFixture.add_player(f.state, Vector2(200, 200), 2)
	var pet: EntityState = _animal(&"wolf", Vector2(16, 0), 2)
	Presence.leave(f.state, 2)
	f.steps(100)
	assert_true(f.state.entities.has(pet.id) and pet.position.distance_to(f.player.position) < 60.0)


# --- the egg ----------------------------------------------------------------------------

func test_a_dragon_egg_hatches_by_a_fire_after_a_day() -> void:
	f.hold(&"dragon_egg")
	var tile: Vector2i = Vector2i(11, 10)
	assert_true(CombatFixture.rejection(f.step(PlaceStructureCommand.new(tile))).is_empty())
	assert_eq(f.state.world.eggs[tile], {"owner": 1, "warm_since": -1})
	f.steps(30)
	assert_eq(Pets.egg_progress(f.state, tile), 0.0, "it is cold")
	f.state.world.structures[Vector2i(11, 8)] = WorldState.make_structure_entry(&"campfire")
	assert_eq(CombatFixture.of_type(f.steps(20), &"egg_warm")[0].data, {"tile": tile, "warm": true})
	f.state.clock.day += 1
	f.state.clock.tick_in_day = maxi(f.state.clock.tick_in_day - 200, 0)
	f.steps(20)
	assert_true(Pets.egg_progress(f.state, tile) > 0.9)
	assert_true(f.state.world.structures.has(tile), "not quite")
	var events: Array[GameEvent] = f.steps(400)
	assert_eq(CombatFixture.of_type(events, &"egg_hatched").size(), 1)
	var dragon: EntityState = Pets.following(f.state, 1)
	if assert_not_null(dragon):
		assert_eq(dragon.def_id, &"baby_dragon")
	assert_false(f.state.world.structures.has(tile) or f.state.world.eggs.has(tile))


func test_an_egg_that_gets_cold_starts_again_and_can_be_taken_back() -> void:
	var tile: Vector2i = Vector2i(11, 10)
	f.state.world.structures[tile] = WorldState.make_structure_entry(&"dragon_egg")
	Pets.on_placed(f.state, 1, tile, &"dragon_egg")
	f.state.world.structures[Vector2i(11, 8)] = WorldState.make_structure_entry(&"campfire")
	f.steps(21)
	assert_true(f.state.world.eggs[tile]["warm_since"] >= 0)
	f.state.world.structures.erase(Vector2i(11, 8))
	f.steps(21)
	assert_eq(f.state.world.eggs[tile]["warm_since"], -1)
	f.hold(&"hammer")
	assert_true(CombatFixture.rejection(f.step(RemoveStructureCommand.new(tile))).is_empty())
	assert_eq(f.player.inventory.count_of(&"dragon_egg"), 1)
	f.steps(21)
	assert_false(f.state.world.eggs.has(tile))


# --- riding -----------------------------------------------------------------------------

func _horse() -> EntityState:
	var horse: EntityState = _animal(&"horse", Vector2(20, 0))
	horse.data[Animals.KEY_SADDLED] = true
	return horse


func test_saddle_and_ride() -> void:
	var horse: EntityState = _animal(&"horse", Vector2(18, 0))
	assert_eq(_verb(), "Pet", "no saddle yet")
	assert_eq(CombatFixture.rejection(f.step(AnimalCommand.new(horse.id, Animals.ACTION_RIDE))), "needs a saddle")
	f.hold(&"saddle")
	assert_eq(_verb(), "Saddle")
	_press_e()
	assert_eq([Animals.is_saddled(horse), f.player.inventory.count_of(&"saddle")], [true, 0])
	assert_eq(_verb(), "Ride")
	assert_eq(CombatFixture.of_type(_press_e(), &"mounted")[0].data["entity_id"], horse.id)
	assert_eq([f.player.mount, Animals.rider_of(horse), horse.position], [horse.id, 1, f.player.position])
	assert_eq(_verb(), "Get off")
	var from: Vector2 = f.player.position
	var stamina: float = f.player.stamina
	var step: float = MoveCommand.WALK_SPEED * 1.8 / 20.0
	for i: int in 20:
		assert_eq(CombatFixture.rejection(f.step(MoveCommand.new(f.player.position + Vector2(step, 0), Vector2i.RIGHT, true))), "")
	assert_almost_eq(f.player.position.x, from.x + 20 * step, 0.01)
	assert_eq([horse.position, f.player.stamina, f.player.is_sprinting], [f.player.position, stamina, false])
	assert_eq(CombatFixture.of_type(_press_e(), &"dismounted")[0].data["reason"], "off")
	assert_eq([f.player.mount, Animals.rider_of(horse)], [0, 0])
	assert_eq(CombatFixture.rejection(f.step(MoveCommand.new(f.player.position + Vector2(step, 0), Vector2i.RIGHT))),
			"step too long", "on foot again")


func test_what_a_rider_can_and_cannot_do() -> void:
	var horse: EntityState = _horse()
	f.step(AnimalCommand.new(horse.id, Animals.ACTION_RIDE))
	f.hold(&"wooden_shield")
	assert_eq(CombatFixture.rejection(f.step(DodgeCommand.new(Vector2.RIGHT))), "you are riding")
	assert_eq(CombatFixture.rejection(f.step(SetBlockCommand.new(true))), "you are riding")
	var slime: EntityState = f.enemy(&"slime", f.center() + Vector2(14, 0), 100)
	f.hold(&"iron_sword")
	f.step(AttackCommand.new(Vector2.RIGHT))
	assert_true(slime.hp < 100, "hitting works")
	assert_eq(horse.hp, 40)


func test_a_hard_hit_throws_the_rider_off() -> void:
	var horse: EntityState = _horse()
	f.step(AnimalCommand.new(horse.id, Animals.ACTION_RIDE))
	Combat.damage_player(f.state, 1, 12, f.center() + Vector2(10, 0))
	assert_eq(f.player.mount, horse.id, "a small one does not")
	f.player.invulnerable_ticks = 0
	var events: Array[GameEvent] = Combat.damage_player(f.state, 1, 40, f.center() + Vector2(10, 0))
	assert_eq(CombatFixture.of_type(events, &"dismounted")[0].data["reason"], "thrown")
	assert_eq([f.player.mount, Animals.rider_of(horse)], [0, 0])


func test_getting_off_is_always_on_free_ground() -> void:
	var horse: EntityState = _horse()
	f.step(AnimalCommand.new(horse.id, Animals.ACTION_RIDE))
	f.place_wall(WorldMap.world_to_tile(f.center()))
	f.step(DismountCommand.new())
	assert_false(Collision.is_box_blocked(f.state, f.player.position, Collision.PLAYER_BOX))


func test_fainting_and_leaving_end_a_ride() -> void:
	var horse: EntityState = _horse()
	Riding.mount(f.state, f.player, horse)
	f.player.hp = 0
	SurvivalSystem.faint(f.player)
	f.step()
	assert_eq([f.player.mount, Animals.rider_of(horse)], [0, 0])
	var ann: PlayerState = MapFixture.add_player(f.state, Vector2(200, 200), 2)
	horse.data[Animals.KEY_OWNER] = 2.0
	Riding.mount(f.state, ann, horse)
	Presence.leave(f.state, 2)
	assert_eq([ann.mount, Animals.rider_of(horse)], [0, 0])


func test_a_ride_ends_when_the_horse_is_missing() -> void:
	f.player.mount = 4711
	f.step()
	assert_eq(f.player.mount, 0)


func test_a_friend_on_a_horse_is_predicted_right() -> void:
	var ann: PlayerState = MapFixture.add_player(f.state, Vector2(200, 200), 2)
	var horse: EntityState = Animals.spawn(f.state, &"horse", Vector2(200, 200), 2)
	horse.data[Animals.KEY_SADDLED] = true
	Riding.mount(f.state, ann, horse)
	var prediction: MovePrediction = MovePrediction.new()
	prediction.reset(ann.position)
	var input: PeerInput = PeerInput.new(2)
	var motion: Vector2 = Vector2(MoveCommand.speed_of(ann, false) / 20.0, 0)
	assert_almost_eq(motion.x, 5.76, 0.001)
	for seq: int in range(1, 21):
		prediction.add(f.state, ann, seq, motion, true)
		input.add_move(seq, motion, Vector2i.RIGHT, true)
		for cmd: Command in input.take(f.state):
			assert_true(CombatFixture.rejection(f.step(cmd)).is_empty())
	while input.waiting_moves() > 0:
		for cmd: Command in input.take(f.state):
			f.step(cmd)
	assert_almost_eq(ann.position, prediction.position, 0.01)
	assert_almost_eq(ann.position.x, 200.0 + 20.0 * 5.76, 0.01)

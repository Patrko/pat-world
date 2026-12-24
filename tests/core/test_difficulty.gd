extends TestCase
## Difficulty (SPEC 11.7): what it changes, who may change it, and that a peaceful world hurts
## nobody; also what the NPCs know about the weather, blood moons and companions.

var _f: CombatFixture
var _state: GameState


func before_each() -> void:
	_f = CombatFixture.new(5, 60)
	_state = _f.state
	_state.world.events.enabled = true
	_state.world.events.moon_day = 40
	_state.world.events.weather_until = 100000000
	_state.clock.day = 3
	_state.clock.tick_in_day = ClockState.ticks_at(22)
	_f.put_player(WorldState.tile_center(Vector2i(30, 30)))


func _change(difficulty: StringName, player_id: int = 1) -> Array[GameEvent]:
	var cmd: SetDifficultyCommand = SetDifficultyCommand.new(difficulty)
	cmd.player_id = player_id
	return _f.step(cmd)


func test_numbers() -> void:
	var expected: Dictionary[StringName, Array] = {
		Difficulty.PEACEFUL: [0, 8, 40, 10], Difficulty.NORMAL: [10, 10, 40, 10],
		Difficulty.HARD: [13, 13, 50, 13], Difficulty.CRAZY: [15, 15, 60, 15],
	}
	for id: StringName in Difficulty.IDS:
		_state.world.events.difficulty = id
		assert_eq([Difficulty.cap(_state, 10), Difficulty.power(_state, 10), Difficulty.hp(_state, 40),
				Difficulty.xp(_state, 10)], expected[id], id)
		assert_ne(Difficulty.title(id), "")
		assert_ne(Difficulty.text(id), "")
	assert_eq(Difficulty.next(Difficulty.CRAZY), Difficulty.PEACEFUL)
	assert_eq(Difficulty.clean(&"impossible"), Difficulty.NORMAL)
	assert_eq(Difficulty.moon_nights(_state), Vector2i(4, 4))


func test_new_enemies_and_xp_follow_it() -> void:
	_state.world.events.difficulty = Difficulty.CRAZY
	var wolf: EntityState = _f.enemy(&"wolf", _f.center() + Vector2(60, 0))
	var def: EnemyDef = ContentDB.enemy(&"wolf")
	assert_eq(wolf.hp, roundi(def.hp * 1.5))
	assert_eq(Enemies.max_hp(wolf), wolf.hp)
	assert_eq(SpawnSystem.cap(_state), roundi(SpawnSystem.NIGHT_CAP * 1.5))
	var killed: GameEvent = CombatFixture.of_type(Combat.hit_enemy(_state, 1, wolf, 9999, 0.0, Vector2.RIGHT), &"enemy_killed")[0]
	assert_eq(killed.data["xp"], roundi(def.xp * 1.5))
	assert_eq(_f.player.xp, killed.data["xp"], "what the event says is what the player got")
	var gained: Array[GameEvent] = Progression.add_xp(_state, 1, 10, Progression.SOURCE_GATHER)
	assert_eq(CombatFixture.of_type(gained, &"xp_gained")[0].data["amount"], 15)


func test_enemies_hit_harder() -> void:
	var damage: Dictionary[StringName, int] = {}
	for id: StringName in [Difficulty.NORMAL, Difficulty.CRAZY]:
		var f: CombatFixture = CombatFixture.new(4)
		f.state.world.events.difficulty = id
		f.state.clock.tick_in_day = ClockState.ticks_at(22)
		f.player.max_hp = 1000
		f.player.hp = 1000
		var e: EntityState = f.enemy(&"skeleton", f.center() + Vector2(12, 0))
		f.engage(e)
		damage[id] = CombatFixture.of_type(f.steps_until(&"player_hit", 100), &"player_hit")[0].data["damage"]
	assert_true(damage[Difficulty.CRAZY] > damage[Difficulty.NORMAL], str(damage))


func test_only_the_owner_changes_it() -> void:
	MapFixture.add_player(_state, Vector2(400, 400), 2)
	assert_eq(CombatFixture.rejection(_change(Difficulty.HARD, 2)), "only the owner of the world can do that")
	assert_eq(CombatFixture.rejection(_change(&"impossible")), "unknown difficulty")
	assert_eq(_state.world.events.difficulty, Difficulty.NORMAL)
	var events: Array[GameEvent] = _change(Difficulty.HARD)
	assert_eq(CombatFixture.of_type(events, &"difficulty_changed")[0].data, {"difficulty": Difficulty.HARD})
	assert_eq(_f.reloaded().world.events.difficulty, Difficulty.HARD, "saved")
	_change(Difficulty.CRAZY)
	assert_eq(BloodMoon.nights_until(_state), 4, "blood moons come sooner")


func test_command_survives_the_network() -> void:
	var cmd: SetDifficultyCommand = SetDifficultyCommand.new(Difficulty.CRAZY)
	cmd.player_id = 1
	var back: Command = CommandRegistry.from_dict(cmd.to_dict())
	assert_true(back is SetDifficultyCommand)
	assert_eq((back as SetDifficultyCommand).difficulty, Difficulty.CRAZY)
	assert_true(CommandCodec.CLIENT_TYPES.has(SetDifficultyCommand.TYPE))


func test_new_game_takes_it() -> void:
	assert_eq(Simulation.new_game(3, Difficulty.PEACEFUL).state.world.events.difficulty, Difficulty.PEACEFUL)
	assert_eq(Simulation.new_game(3).state.world.events.difficulty, Difficulty.NORMAL)


func test_turning_peaceful_ends_the_trouble() -> void:
	_state.world.events.moon_day = 3
	_f.steps(300)
	assert_true(BloodMoon.is_active(_state))
	assert_false(Enemies.living(_state).is_empty())
	var events: Array[GameEvent] = _change(Difficulty.PEACEFUL)
	assert_true(Enemies.living(_state).is_empty())
	assert_eq(CombatFixture.of_type(events, &"blood_moon_ended").size(), 1)
	assert_true(CombatFixture.of_type(events, &"blood_moon_survived").is_empty(), "no chest for that")
	assert_eq(BloodMoon.nights_until(_state), -1)


func test_nothing_hurts_in_a_peaceful_world() -> void:
	_change(Difficulty.PEACEFUL)
	_state.world.events.moon_day = 3
	var hp: int = _f.player.hp
	Strikes.mark(_state, Strikes.METEOR, _f.center(), 50.0, 0, 50)
	Strikes.mark(_state, Strikes.LIGHTNING, _f.center(), 50.0, 0, 50)
	var events: Array[GameEvent] = _f.steps(4000)
	assert_eq(_f.player.hp, hp)
	for type: StringName in [&"enemy_spawned", &"blood_moon_started", &"player_hit"]:
		assert_true(CombatFixture.of_type(events, type).is_empty(), type)


# --- What the NPCs know -----------------------------------------------------------------


func test_npcs_know_the_sky() -> void:
	assert_eq(Npcs.sky_of(_state), &"")
	assert_false(Npcs.is_bad_weather(_state))
	_state.world.events.weather = Weather.STORM
	assert_true(Npcs.is_bad_weather(_state))
	assert_eq(Npcs.sky_of(_state, _f.player), Weather.STORM)
	_state.world.map.terrain.fill(Terrain.SNOW)
	assert_eq(Npcs.sky_of(_state, _f.player), Weather.SNOW, "where the player is")
	_state.world.events.weather = Weather.FOG
	assert_false(Npcs.is_bad_weather(_state))
	assert_eq(Npcs.blood_moon_in(_state), 37)


func test_npcs_see_a_companion() -> void:
	assert_false(Npcs.has_pet(_state, _f.player))
	var wolf: EntityState = Animals.spawn(_state, &"wolf", _f.player.position, 1)
	Pets.set_following(_state, wolf, true)
	assert_true(Npcs.has_pet(_state, _f.player))


func test_npcs_go_home_in_the_rain() -> void:
	var n: NpcFixture = NpcFixture.new()
	n.state.world.events.enabled = true
	n.state.world.events.moon_day = 40
	WeatherSystem.change(n.state, Weather.RAIN, 100000000)
	var hermit: NpcDef = ContentDB.npc(&"hermit")
	var hours: int = 0
	for hour: int in 24:
		n.state.clock.tick_in_day = ClockState.ticks_at(hour)
		assert_ne(NpcLife.activity(n.state, hermit), NpcDef.DO_WORK, "at %d:00" % hour)
		n.state.world.events.weather = Weather.CLEAR
		hours += 1 if NpcLife.activity(n.state, hermit) == NpcDef.DO_WORK else 0
		n.state.world.events.weather = Weather.RAIN
	assert_true(hours > 0, "it works outside when it is dry")


func test_the_hermit_warns_the_day_before() -> void:
	var n: NpcFixture = NpcFixture.new()
	n.freeze_npcs()
	n.state.world.events.enabled = true
	n.state.clock.day = 5
	n.state.world.events.moon_day = 6
	var bond: NpcBond = Friendship.bond_of(n.player, &"hermit")
	var first: StringName = Barks.pick(n.state, n.player, bond, &"hermit")
	assert_true(_is_about_the_moon(first), "the first thing it says: %s" % first)
	bond.recent_barks = [first]
	assert_false(_is_about_the_moon(Barks.pick(n.state, n.player, bond, &"hermit")), "then something else")
	n.state.world.events.moon_day = 9
	bond.recent_barks = []
	for i: int in 30:
		assert_false(_is_about_the_moon(Barks.pick(n.state, n.player, bond, &"hermit")), "not four days before")


func _is_about_the_moon(bark_id: StringName) -> bool:
	for condition: Dictionary in DialogueDef.conditions_of(ContentDB.bark(&"hermit").line(bark_id)):
		if DialogueDef.type_of(condition) == DialogueDef.CONDITION_BLOOD_MOON:
			return true
	return false

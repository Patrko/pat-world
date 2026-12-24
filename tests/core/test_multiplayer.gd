extends TestCase
## Rules with several players (SPEC 10.3): coming into and leaving the world (Presence,
## JoinCommand, LeaveCommand), who is away, sleeping together, a shared boss kill, no
## friendly fire, and two players at one chest, item, NPC or shop. No network here.

var _c: CombatFixture
var _state: GameState
var _sim: Simulation


func before_each() -> void:
	_c = CombatFixture.new()
	_state = _c.state
	_sim = _c.sim
	_state.world.map.spawn_tile = Vector2i(15, 15)


func _run(cmd: Command, player_id: int) -> Array[GameEvent]:
	cmd.player_id = player_id
	return _c.step(cmd)


func _join(player_id: int, player_name: String = "Ann") -> PlayerState:
	_run(JoinCommand.new(player_name), player_id)
	return _state.players.get(player_id, null)


func _add(player_id: int, at: Vector2) -> PlayerState:
	return MapFixture.add_player(_state, at, player_id)


# --- names and ids ---------------------------------------------------------------------

func test_names() -> void:
	assert_eq(Presence.clean_name("  Ann\t\n "), "Ann")
	assert_eq(Presence.clean_name("A\u0007n\u200bn\u202e"), "Ann", "control, zero-width and direction characters")
	assert_eq(Presence.clean_name("J\u00fcrgen \u00c7"), "J\u00fcrgen \u00c7", "letters of other languages stay")
	assert_true(Presence.is_valid_name("0123456789abcdef"), "16 characters")
	for bad: String in ["", " ", "0123456789abcdefg", " Ann", "An\nn", "\u200b"]:
		assert_false(Presence.is_valid_name(bad), "%s is refused" % bad.c_escape())


func test_ids_are_never_used_twice() -> void:
	assert_eq(Presence.next_player_id(_state), 2)
	_join(2)
	_run(LeaveCommand.new(), 2)
	assert_eq(Presence.next_player_id(_state), 3, "player 2 is only away")


# --- coming and going ------------------------------------------------------------------

func test_new_player_stands_near_the_spawn_on_a_free_tile() -> void:
	_c.place_wall(Vector2i(15, 15))
	var events: Array[GameEvent] = _run(JoinCommand.new("Ann"), 2)
	var ann: PlayerState = _state.players[2]
	var joined: GameEvent = CombatFixture.of_type(events, &"player_joined")[0]
	assert_eq([joined.player_id, joined.data["name"], joined.data["returning"]], [2, "Ann", false])
	assert_eq(ann.name, "Ann")
	assert_eq(ann.spawn_point, WorldMap.tile_to_world(Vector2i(15, 15)))
	assert_true(ann.position.distance_to(ann.spawn_point) < 2.0 * WorldMap.TILE_SIZE)
	assert_false(Collision.is_box_blocked(_state, ann.position, Collision.PLAYER_BOX))
	_join(3, "Ben")
	assert_true(_state.players[3].position.distance_to(ann.position) >= WorldMap.TILE_SIZE * 0.9, "not on top of Ann")


func test_join_is_refused() -> void:
	for id: int in [2, 3, 4]:
		_join(id)
	assert_eq(CombatFixture.rejection(_run(JoinCommand.new("Eve"), 5)).is_empty(), false, "a fifth player")
	assert_eq(_state.players.size(), 4)
	_run(LeaveCommand.new(), 4)
	assert_false(CombatFixture.rejection(_run(JoinCommand.new("Eve"), 3)).is_empty(), "already there")
	assert_false(CombatFixture.rejection(_run(JoinCommand.new("  "), 4)).is_empty(), "no name")
	assert_false(CombatFixture.rejection(_run(LeaveCommand.new(), 9)).is_empty(), "nobody there")


func test_returning_player_gets_the_character_back() -> void:
	var ann: PlayerState = _join(2)
	ann.position = Vector2(100, 100)
	ann.level = 4
	ann.inventory.set_slot(3, ItemStack.new(&"wood", 7))
	var events: Array[GameEvent] = _run(LeaveCommand.new(), 2)
	assert_eq(CombatFixture.of_type(events, &"player_left")[0].data["name"], "Ann")
	assert_false(_state.players.has(2))
	assert_eq(_state.away_players[2], ann)
	_c.steps(5)
	events = _run(JoinCommand.new("Anna"), 2)
	assert_true(CombatFixture.of_type(events, &"player_joined")[0].data["returning"])
	assert_eq(_state.players[2], ann)
	assert_eq([ann.position, ann.level, ann.inventory.count_of(&"wood"), ann.name], [Vector2(100, 100), 4, 7, "Anna"])
	assert_true(_state.away_players.is_empty())


func test_returning_player_is_not_put_into_a_wall() -> void:
	var ann: PlayerState = _join(2)
	ann.position = WorldMap.tile_to_world(Vector2i(8, 8))
	_run(LeaveCommand.new(), 2)
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			_c.place_wall(Vector2i(8 + dx, 8 + dy))
	_run(JoinCommand.new("Ann"), 2)
	assert_false(Collision.is_box_blocked(_state, ann.position, Collision.PLAYER_BOX))


func test_leaving_while_blocking_and_dashing() -> void:
	var ann: PlayerState = _join(2)
	ann.equipment[&"shield"] = &"wooden_shield"
	_run(SetBlockCommand.new(true), 2)
	assert_true(ann.blocking)
	_run(DodgeCommand.new(Vector2.RIGHT), 2)
	assert_true(ann.forced_ticks_left > 0)
	_run(LeaveCommand.new(), 2)
	assert_eq([ann.blocking, ann.forced_ticks_left, ann.is_sprinting, ann.sleeping], [false, 0, false, false])


func test_leaving_while_fainted() -> void:
	var ann: PlayerState = _join(2)
	ann.inventory.set_slot(12, ItemStack.new(&"wood", 7))
	Combat.damage_player(_state, 2, 100000, ann.position)
	_c.steps(2)
	assert_true(ann.fainted)
	_run(LeaveCommand.new(), 2)
	assert_eq([ann.fainted, ann.hp > 0, ann.position], [false, true, ann.spawn_point])
	_join(2)
	assert_false(_state.players[2].fainted)


# --- the others go on without the ones who are away -------------------------------------

func test_enemies_and_spawning_ignore_who_is_away() -> void:
	var ann: PlayerState = _join(2)
	ann.position = Vector2(400, 400)
	var wolf: EntityState = _c.with_ai(_c.enemy(&"wolf", ann.position + Vector2(30, 0)))
	_c.steps(40)
	assert_eq(SerialUtil.to_int(wolf.ai.get(EnemyAI.KEY_TARGET), 0), 2, "the wolf hunts Ann")
	_run(LeaveCommand.new(), 2)
	var hp: int = ann.hp
	_c.steps(100)
	assert_ne(SerialUtil.to_int(wolf.ai.get(EnemyAI.KEY_TARGET), 0), 2, "and forgets her")
	assert_eq(ann.hp, hp)
	assert_eq(ann.hunger, _state.away_players[2].hunger)
	wolf.position = Vector2(-10000, -10000)
	assert_eq(SpawnSystem.despawn_far(_state).size(), 1, "only players in the world keep enemies alive")


func test_nothing_happens_to_a_character_that_is_away() -> void:
	var ann: PlayerState = _join(2)
	_run(LeaveCommand.new(), 2)
	var before: Dictionary = ann.to_dict()
	_c.steps(3000)
	assert_eq(ann.to_dict(), before)
	assert_eq(CombatFixture.rejection(_run(AttackCommand.new(Vector2.RIGHT), 2)), "unknown player")


func test_every_command_of_an_unknown_player_is_refused() -> void:
	for type: StringName in CommandRegistry.type_names():
		var cmd: Command = CommandRegistry.from_dict({"type": type, "player_id": 77, "args": {}})
		assert_false(cmd.validate(_state).is_empty(), type)
		cmd.on_rejected(_state)


# --- sleeping --------------------------------------------------------------------------

func _beds(count: int) -> void:
	_state.clock.tick_in_day = ClockState.ticks_at(21, 30)
	for i: int in count:
		_state.world.structures[Vector2i(5 + i * 4, 5)] = WorldState.make_structure_entry(&"bed")
		if i > 0:
			_add(i + 1, Vector2.ZERO)
		_state.players[i + 1].position = WorldMap.tile_to_world(Vector2i(5 + i * 4, 6))


func _bed(player_id: int) -> Array[GameEvent]:
	return _run(InteractCommand.new(Vector2i(1 + player_id * 4, 5)), player_id)


func test_the_night_is_skipped_when_everybody_sleeps() -> void:
	_beds(3)
	var events: Array[GameEvent] = _bed(1)
	assert_eq(CombatFixture.rejection(events), "")
	assert_eq(CombatFixture.of_type(events, &"sleeping_changed")[0].data, {"sleeping": 1, "needed": 3})
	assert_true(CombatFixture.of_type(events, &"slept").is_empty())
	assert_eq([_state.clock.day, Sleep.sleeping_count(_state), Sleep.needed_count(_state)], [1, 1, 3])
	_bed(2)
	_c.steps(20)
	assert_eq([_state.clock.day, _state.clock.hour()], [1, 21], "still night")
	events = _bed(3)
	assert_eq([_state.clock.day, _state.clock.hour()], [2, 6])
	assert_eq(CombatFixture.of_type(events, &"slept").size(), 3, "everybody slept")
	assert_eq(CombatFixture.of_type(events, &"day_started").size(), 1, "the night passed once")
	assert_eq(Sleep.sleeping_count(_state), 0)


func test_moving_and_being_hit_get_you_up() -> void:
	_beds(2)
	var ben: PlayerState = _state.players[2]
	_bed(2)
	assert_true(ben.sleeping)
	_run(SelectHotbarCommand.new(3), 2)
	assert_true(ben.sleeping, "looking into the bag does not")
	var events: Array[GameEvent] = _run(MoveCommand.new(ben.position + Vector2(0, 3), Vector2i.DOWN, false), 2)
	assert_false(ben.sleeping)
	assert_eq(CombatFixture.of_type(events, &"sleeping_changed")[0].data, {"sleeping": 0, "needed": 2})
	_bed(2)
	assert_true(ben.sleeping)
	Combat.damage_player(_state, 2, 1, ben.position + Vector2(20, 0))
	assert_false(ben.sleeping)


func test_the_last_one_awake_leaves_or_faints() -> void:
	_beds(3)
	_bed(1)
	_bed(2)
	var events: Array[GameEvent] = _run(LeaveCommand.new(), 3)
	assert_eq(CombatFixture.of_type(events, &"slept").size(), 2)
	assert_eq(_state.clock.day, 2)
	_beds(3)
	_bed(1)
	_bed(2)
	Combat.damage_player(_state, 3, 100000, Vector2.ZERO)
	_c.steps(3)
	assert_eq(_state.clock.day, 3, "a fainted player is not waited for")


func test_morning_and_a_removed_bed_get_you_up() -> void:
	_beds(2)
	_bed(2)
	_state.world.structures.erase(Vector2i(9, 5))
	_c.steps(1)
	assert_false(_state.players[2].sleeping, "the bed is gone")
	_beds(2)
	_bed(2)
	_state.clock.tick_in_day = ClockState.TICKS_PER_DAY - 2
	_c.steps(5)
	assert_false(_state.players[2].sleeping, "morning came")


# --- quests ----------------------------------------------------------------------------

func test_a_boss_kill_counts_for_everybody_near() -> void:
	var quest: StringName = _quest_with_kill(true)
	if not assert_false(quest.is_empty(), "a quest to kill a lair boss exists"):
		return
	var boss_id: StringName = _kill_target(quest)
	_add(2, _c.player.position + Vector2(15 * 16, 0))
	_add(3, _c.player.position + Vector2(0, 25 * 16))
	for id: int in [1, 2, 3]:
		_state.players[id].quests.active[quest] = _zeros(quest)
	var boss: EntityState = _c.enemy(boss_id, _c.center() + Vector2(20, 0), 1)
	var events: Array[GameEvent] = QuestSystem.process(_state, Combat.kill_enemy(_state, boss, 1))
	var near: Array[int] = []
	for e: GameEvent in CombatFixture.of_type(events, &"quest_progress"):
		near.append(e.player_id)
	assert_true(near.has(1) and near.has(2), "the killer and the friend 15 tiles away: %s" % str(near))


func test_an_ordinary_kill_counts_for_the_killer_only() -> void:
	var quest: StringName = _quest_with_kill(false)
	if not assert_false(quest.is_empty(), "a quest to kill something exists"):
		return
	_add(2, _c.player.position + Vector2(16, 0))
	for id: int in [1, 2]:
		_state.players[id].quests.active[quest] = _zeros(quest)
	var enemy: EntityState = _c.enemy(_kill_target(quest), _c.center() + Vector2(20, 0), 1)
	var events: Array[GameEvent] = Combat.kill_enemy(_state, enemy, 2)
	QuestSystem.process(_state, events)
	assert_eq(_state.players[1].quests.active[quest], _zeros(quest))
	assert_ne(_state.players[2].quests.active[quest], _zeros(quest))
	assert_eq([_state.players[1].xp, _state.players[2].xp > 0], [0, true], "XP too")


func _zeros(quest: StringName) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(ContentDB.quest(quest).objectives.size())
	return out


func _kill_target(quest: StringName) -> StringName:
	for objective: Dictionary in ContentDB.quest(quest).objectives:
		if SerialUtil.to_string_name(objective.get("type")) == QuestDef.OBJ_KILL:
			return SerialUtil.to_string_name(objective.get("target"))
	return &""


func _quest_with_kill(boss: bool) -> StringName:
	for quest: StringName in ContentDB.quest_ids():
		var target: StringName = _kill_target(quest)
		if not target.is_empty() and ContentDB.enemy(target).lair_boss == boss:
			return quest
	return &""


# --- no friendly fire ------------------------------------------------------------------

func test_no_friendly_fire() -> void:
	var ann: PlayerState = _add(2, _c.player.position + Vector2(14, 0))
	_c.hold(&"iron_sword")
	_run(AttackCommand.new(Vector2.RIGHT), 1)
	_c.steps(20)
	assert_eq(ann.hp, ann.max_hp, "sword")
	_c.hold(&"bow")
	_c.player.inventory.set_slot(1, ItemStack.new(&"arrow", 5))
	ann.position = _c.player.position + Vector2(40, 0)
	var events: Array[GameEvent] = _run(AttackCommand.new(Vector2.RIGHT), 1)
	assert_eq(CombatFixture.of_type(events, &"projectile_spawned").size(), 1)
	_c.steps(40)
	assert_eq(ann.hp, ann.max_hp, "arrow")
	_c.player.level = 20
	_c.player.stats[&"str"] = 20
	for skill_id: Variant in ContentDB.get_default().skills:
		ann.position = _c.player.position + Vector2(14, 0)
		_c.player.skill_slots[0] = skill_id
		_c.player.stamina = 100.0
		_c.player.skill_cooldowns.clear()
		# A shadow step looks for an enemy: a friend is none.
		assert_eq(CombatFixture.rejection(_run(UseSkillCommand.new(0, Vector2.RIGHT, 14), 1)),
				"no enemy there" if skill_id == &"shadow_step" else "", str(skill_id))
		_c.steps(45)
	assert_eq([ann.hp, ann.position.distance_to(_c.player.position) < 200.0], [ann.max_hp, true], "skills")


# --- two players, one thing ------------------------------------------------------------

func _total(item_id: StringName) -> int:
	var count: int = 0
	for player: PlayerState in _state.players.values():
		count += player.inventory.count_of(item_id)
	for tile: Vector2i in _state.world.structures:
		var contents: Inventory = _state.world.container_at(tile)
		if contents != null:
			count += contents.count_of(item_id)
	for entity: EntityState in _state.entities.values():
		if entity.kind == EntityState.KIND_GROUND_ITEM and entity.def_id == item_id:
			count += GroundItems.count_of(entity)
	return count


func test_two_players_at_one_chest() -> void:
	var tile: Vector2i = Vector2i(11, 10)
	_state.world.structures[tile] = WorldState.make_structure_entry(&"chest")
	var chest: Inventory = _state.world.container_at(tile)
	chest.set_slot(0, ItemStack.new(&"wood", 9))
	_add(2, _c.player.position + Vector2(0, 12))
	# Both take the same stack in the same tick.
	for id: int in [1, 2]:
		var take: ContainerMoveCommand = ContainerMoveCommand.new(tile, 0, ContainerMoveCommand.PLAYER, 5)
		take.player_id = id
		_sim.submit(take)
	var events: Array[GameEvent] = _sim.step()
	assert_eq(CombatFixture.of_type(events, &"command_rejected").size(), 1, "the second is told no")
	assert_eq([_total(&"wood"), _state.players[1].inventory.count_of(&"wood")], [9, 9])
	# A long random fight over the chest.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3
	chest.set_slot(3, ItemStack.new(&"stone", 40))
	for i: int in 400:
		for id: int in [1, 2]:
			var from_chest: bool = rng.randf() < 0.5
			var move: ContainerMoveCommand = ContainerMoveCommand.new(tile if from_chest else ContainerMoveCommand.PLAYER,
					rng.randi_range(0, 7), ContainerMoveCommand.PLAYER if from_chest else tile, rng.randi_range(0, 7),
					rng.randi_range(-1, 6))
			move.player_id = id
			_sim.submit(move)
		_sim.step()
	assert_eq([_total(&"wood"), _total(&"stone")], [9, 40], "nothing doubled, nothing lost")


func test_a_chest_with_somebody_at_it_can_be_taken_away() -> void:
	var tile: Vector2i = Vector2i(11, 10)
	_state.world.structures[tile] = WorldState.make_structure_entry(&"chest")
	_add(2, _c.player.position + Vector2(0, 12))
	_run(InteractCommand.new(tile), 2)
	_state.world.structures.erase(tile)
	assert_false(CombatFixture.rejection(_run(ContainerMoveCommand.new(tile, 0, ContainerMoveCommand.PLAYER, 0), 2)).is_empty())


func test_two_players_at_one_item() -> void:
	_add(2, _c.player.position + Vector2(4, 0))
	GroundItems.spawn(_state, &"wood", 5, _c.center() + Vector2(2, 0))
	_c.steps(3)
	assert_eq([_total(&"wood"), _state.players[1].inventory.count_of(&"wood")], [5, 5], "one of them has it, once")


func test_two_players_gather_one_node() -> void:
	MapFixture.set_node(_state, Vector2i(11, 10), &"oak_tree")
	_add(2, _c.player.position + Vector2(0, 8)).facing = Vector2i.RIGHT
	for player: PlayerState in _state.players.values():
		player.inventory.set_slot(0, ItemStack.new(&"stone_axe", 1))
	var gained: int = 0
	var depleted: int = 0
	for i: int in 200:
		for id: int in [1, 2]:
			var gather: GatherCommand = GatherCommand.new(Vector2i(11, 10))
			gather.player_id = id
			_sim.submit(gather)
		for e: GameEvent in _sim.step():
			depleted += int(e.type == &"node_depleted")
			gained += int(e.type == &"items_gained" and e.data.get("source") == "gather")
	assert_eq(depleted, 1, "felled once")
	assert_true(gained >= 1)


func test_two_players_at_one_npc() -> void:
	var f: NpcFixture = NpcFixture.new()
	f.freeze_npcs()
	var smith: EntityState = f.npc(&"smith")
	var ann: PlayerState = MapFixture.add_player(f.state, smith.position + Vector2(10, 12), 2)
	f.player.position = smith.position + Vector2(-10, 12)
	for id: int in [1, 2]:
		var talk: TalkCommand = TalkCommand.new(smith.id)
		talk.player_id = id
		assert_eq(NpcFixture.rejection(f.run(talk)), "", "player %d" % id)
	assert_eq([f.player.dialogue_npc, ann.dialogue_npc], [smith.id, smith.id], "each has an own dialogue")
	assert_true(ann.found_npcs.has(&"smith"))
	var close: CloseDialogueCommand = CloseDialogueCommand.new()
	close.player_id = 1
	f.run(close)
	assert_eq([f.player.dialogue_npc, ann.dialogue_npc], [0, smith.id])
	# Buying at the same time: each pays for the own things.
	for player: PlayerState in [f.player, ann]:
		player.inventory.set_slot(0, ItemStack.new(&"coin", 50))
	for id: int in [1, 2]:
		var buy: TradeCommand = TradeCommand.new(smith.id, 0, 1, true)
		buy.player_id = id
		f.sim.submit(buy)
	var traded: Array[GameEvent] = NpcFixture.of_type(f.sim.step(), &"traded")
	assert_eq(traded.size(), 2)
	for e: GameEvent in traded:
		assert_eq(f.state.players[e.player_id].inventory.count_of(&"coin"), 50 - SerialUtil.to_int(e.data["price"], 0))
	# Leaving in the middle of a talk.
	var leave: LeaveCommand = LeaveCommand.new()
	leave.player_id = 2
	var events: Array[GameEvent] = f.run(leave)
	assert_eq(NpcFixture.of_type(events, &"dialogue_closed").size(), 1)
	assert_eq(ann.dialogue_npc, 0)


# --- spawning --------------------------------------------------------------------------

func test_enemies_come_around_every_player() -> void:
	var state: GameState = MapFixture.grass_state(200, 60, 11)
	state.world.enemy_spawning = true
	state.world.map.spawn_tile = Vector2i(100, 5)
	state.clock.day = 3
	state.clock.tick_in_day = ClockState.ticks_at(23)
	MapFixture.add_player(state, Vector2(30, 30) * 16.0, 1, Vector2(100, 5) * 16.0)
	MapFixture.add_player(state, Vector2(170, 30) * 16.0, 2, Vector2(100, 5) * 16.0)
	state.world.map.ring.fill(1)
	var sim: Simulation = Simulation.new(state)
	sim.remove_system(EnemyAISystem)
	for i: int in 1500:
		sim.step()
	for id: int in [1, 2]:
		var near: int = SpawnSystem.count_near(state, state.players[id].position)
		assert_true(near >= 5 and near <= SpawnSystem.NIGHT_CAP + 2, "player %d has %d enemies around" % [id, near])


# --- saving ----------------------------------------------------------------------------

func test_a_save_sends_friends_away() -> void:
	var sim: Simulation = Simulation.new_game(3)
	var info: SaveInfo = SaveInfo.new()
	info.player_keys["ab".repeat(32)] = 2
	for id: int in [2, 3]:
		Presence.enter(sim.state, id, "Friend %d" % id)
	sim.state.players[2].inventory.set_slot(4, ItemStack.new(&"stone", 3))
	Presence.leave(sim.state, 3)
	sim.state.players[1].name = "Owner"
	var result: SaveFormat.LoadResult = SaveFormat.decode(SaveFormat.encode(sim.state, info))
	if not assert_true(result.ok(), result.error):
		return
	assert_eq(result.state.players.keys(), [1], "only the owner is in a loaded world")
	assert_eq(result.state.players[1].name, "Owner")
	var away: Array = result.state.away_players.keys()
	away.sort()
	assert_eq(away, [2, 3])
	assert_eq(result.state.away_players[2].inventory.count_of(&"stone"), 3)
	assert_eq(result.info.player_keys, info.player_keys)
	assert_true(sim.state.players.has(2), "saving does not touch the running game")

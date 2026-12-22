extends TestCase
## The lair bosses (tasks 15b, 26a). The troll: spawns once near its lair, two attack
## patterns with different telegraphs, leashed to the lair, never respawns once defeated.
## The yeti: the same rules at its own lair, a circle slam and a thrown boulder.

const LAIR: Rect2i = Rect2i(40, 10, 2, 2)

var f: CombatFixture


func before_each() -> void:
	f = CombatFixture.new(3, 60)
	f.state.world.map.lairs[WorldGen.LAIR_TROLL] = LAIR


func _bosses() -> Array[EntityState]:
	var out: Array[EntityState] = []
	for e: EntityState in Enemies.living(f.state):
		if LairBoss.is_boss(e):
			out.append(e)
	return out


func _near_lair() -> void:
	f.put_player(LairBoss.lair_center(f.state, WorldGen.LAIR_TROLL) + Vector2(0, 150)) # < 12 tiles


func test_spawns_once_when_a_player_comes_near() -> void:
	var events: Array[GameEvent] = f.steps(5)
	assert_true(_bosses().is_empty(), "far away: no boss")
	_near_lair()
	events = f.step()
	var spawned: Array[GameEvent] = CombatFixture.of_type(events, &"enemy_spawned")
	if not assert_eq(spawned.size(), 1, "spawned on approach"):
		return
	assert_eq(spawned[0].data["def_id"], &"forest_troll")
	var troll: EntityState = _bosses()[0]
	var box: Vector2 = Enemies.box_of(troll)
	assert_eq(troll.position, LairBoss.feet_on_tile(WorldMap.entrance_tile(LAIR), box), "at the lair entrance")
	assert_eq(EnemyAI.home_of(troll), troll.position, "home = the lair")
	f.steps(30)
	assert_eq(_bosses().size(), 1, "only one")
	f.put_player(Vector2(100, 800))
	f.steps(20)
	_near_lair()
	f.steps(20)
	assert_eq(_bosses().size(), 1, "still the same one")
	assert_eq(_bosses()[0].id, troll.id)


func test_spawn_spot_avoids_blocked_entrance() -> void:
	f.place_wall(WorldMap.entrance_tile(LAIR))
	var pos: Vector2 = LairBoss.spawn_position(f.state, ContentDB.enemy(&"forest_troll"))
	assert_true(pos.is_finite())
	assert_false(Collision.is_box_blocked(f.state, pos, Enemies.box_for_radius(12.0)), "free spot")
	assert_true(WorldMap.world_to_tile(pos).distance_to(LairBoss.lair_center(f.state, WorldGen.LAIR_TROLL) / 16.0) < 6.0, "next to the lair")


func test_no_boss_without_a_lair_or_when_fainted() -> void:
	f.state.world.map.lairs.clear()
	_near_lair()
	f.steps(5)
	assert_true(_bosses().is_empty(), "no lair: no boss")
	f.state.world.map.lairs[WorldGen.LAIR_TROLL] = LAIR
	SurvivalSystem.faint(f.player)
	f.step()
	assert_true(_bosses().is_empty(), "a fainted player does not wake it")


## A troll left of the player at `dx` px, wound up with attack `index`; returns it.
func _troll_windup(index: int, dx: float = 24.0) -> EntityState:
	var troll: EntityState = f.enemy(&"forest_troll", f.center() + Vector2(-dx, 0))
	f.engage(troll, index)
	var events: Array[GameEvent] = f.step()
	var windups: Array[GameEvent] = CombatFixture.of_type(events, &"enemy_windup")
	if assert_eq(windups.size(), 1, "winds up"):
		var attack: Dictionary = ContentDB.enemy(&"forest_troll").attacks[index]
		assert_eq(windups[0].data["attack_id"], EnemyDef.attack_id(attack))
		assert_eq(windups[0].data["ticks"], EnemyDef.attack_windup_ticks(attack))
	return troll


func _strike() -> Array[GameEvent]:
	return f.steps_until(&"enemy_attacked", 60)


func test_smash_hits_in_front() -> void:
	var troll: EntityState = _troll_windup(0)
	assert_eq(EnemyAI.attack_id_of(troll), &"smash")
	assert_eq(EnemyAI.windup_left_of(troll), 24, "long wind-up")
	var events: Array[GameEvent] = _strike()
	var hits: Array[GameEvent] = CombatFixture.of_type(events, &"player_hit")
	if assert_eq(hits.size(), 1, "smash hits the player in front"):
		# str 30 x 1.0 - def 5 = 25 +-10%.
		var damage: int = hits[0].data["damage"]
		assert_true(damage >= 22 and damage <= 28, "damage %d" % damage)
	assert_eq(EnemyAI.get_int(troll, EnemyAI.KEY_NEXT_ATTACK), 1, "the slam comes next")


func test_smash_misses_behind() -> void:
	var troll: EntityState = _troll_windup(0)
	f.put_player(Enemies.body_center(troll) + Vector2(-24, 0))
	var events: Array[GameEvent] = _strike()
	assert_eq(CombatFixture.of_type(events, &"enemy_attacked").size(), 1)
	assert_true(CombatFixture.of_type(events, &"player_hit").is_empty(), "120 degree arc: behind is safe")


func test_slam_hits_all_around() -> void:
	var troll: EntityState = _troll_windup(1)
	assert_eq(EnemyAI.windup_left_of(troll), 36, "longer wind-up")
	f.put_player(Enemies.body_center(troll) + Vector2(-35, 0)) # behind, inside 40 px
	var events: Array[GameEvent] = _strike()
	var hits: Array[GameEvent] = CombatFixture.of_type(events, &"player_hit")
	if assert_eq(hits.size(), 1, "the slam hits behind it too"):
		# str 30 x 1.5 = 45 - 5 = 40 +-10%.
		var damage: int = hits[0].data["damage"]
		assert_true(damage >= 36 and damage <= 44, "damage %d" % damage)


func test_slam_misses_outside_its_circle() -> void:
	var troll: EntityState = _troll_windup(1)
	f.put_player(Enemies.body_center(troll) + Vector2(0, 50))
	var events: Array[GameEvent] = _strike()
	assert_eq(CombatFixture.of_type(events, &"enemy_attacked").size(), 1)
	assert_true(CombatFixture.of_type(events, &"player_hit").is_empty(), "out of the 40 px circle")


func test_patterns_alternate() -> void:
	var troll: EntityState = _troll_windup(0, 20)
	f.player.max_hp = 100000
	f.player.hp = 100000
	var events: Array[GameEvent] = []
	for i: int in 400:
		events.append_array(f.step())
	var ids: Array = []
	for e: GameEvent in CombatFixture.of_type(events, &"enemy_attacked"):
		if e.data["entity_id"] == troll.id:
			ids.append(e.data["attack_id"])
	assert_true(ids.size() >= 4, "%s" % [ids])
	assert_eq(ids.slice(0, 4), [&"smash", &"slam", &"smash", &"slam"])


func test_leashed_to_the_lair() -> void:
	_near_lair()
	f.step()
	var troll: EntityState = _bosses()[0]
	var home: Vector2 = EnemyAI.home_of(troll)
	troll.position = home + Vector2(0, EnemyAI.BOSS_LEASH_PX + 8.0)
	f.engage(troll)
	f.put_player(Enemies.body_center(troll) + Vector2(0, 60))
	f.step()
	assert_eq(EnemyAI.state_of(troll), EnemyAI.STATE_RETURN, "beyond its leash: back to the lair")
	f.put_player(Vector2(100, 800))
	for i: int in 200:
		f.step()
		if EnemyAI.state_of(troll) != EnemyAI.STATE_RETURN:
			break
	assert_eq(EnemyAI.state_of(troll), EnemyAI.STATE_IDLE)
	assert_true(troll.position.distance_to(home) <= EnemyAI.HOME_REACHED_PX, "home at the lair")


func test_defeated_for_good() -> void:
	_near_lair()
	f.step()
	var troll: EntityState = _bosses()[0]
	var events: Array[GameEvent] = Combat.kill_enemy(f.state, troll, 1)
	var types: Array = events.map(func(e: GameEvent) -> StringName: return e.type)
	assert_eq(types.filter(func(t: StringName) -> bool: return t != &"level_up" and t != &"skill_unlocked" \
			and t != &"skill_assigned"), [&"enemy_killed", &"xp_gained", &"boss_defeated"],
			"level-ups and skill unlocks come between the XP and the boss event")
	assert_eq(events[-1].data, {"def_id": &"forest_troll", "entity_id": troll.id})
	assert_eq(events[-1].player_id, 0, "global event")
	assert_eq(events[1].data["amount"], 250, "big XP")
	assert_eq([f.player.level, f.player.xp], [3, 130], "250 XP from level 1: level 3 and 130 XP into it")
	assert_true(events[0].data["loot"].size() >= 2, "tusks and ore")
	assert_true(f.state.world.is_boss_defeated(&"forest_troll"))
	f.steps(60)
	assert_true(_bosses().is_empty(), "never respawns")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(f.state.world.to_dict()))
	assert_true(WorldState.from_dict(saved).is_boss_defeated(&"forest_troll"), "the flag is saved")
	var normal: EntityState = f.enemy(&"slime", f.center() + Vector2(100, 0))
	assert_eq(CombatFixture.of_type(Combat.kill_enemy(f.state, normal, 1), &"boss_defeated").size(), 0,
			"other kills are not the boss")


# --- the yeti ---------------------------------------------------------------------------

const CAVE: Rect2i = Rect2i(12, 40, 2, 2)


func _near_cave() -> void:
	f.state.world.map.lairs[WorldGen.LAIR_ICE_CAVE] = CAVE
	f.put_player(LairBoss.lair_center(f.state, WorldGen.LAIR_ICE_CAVE) + Vector2(0, 100))


func test_each_lair_wakes_its_own_boss() -> void:
	_near_cave()
	var spawned: Array[GameEvent] = CombatFixture.of_type(f.step(), &"enemy_spawned")
	if not assert_eq(spawned.size(), 1, "only the lair the player is near"):
		return
	assert_eq(spawned[0].data["def_id"], &"yeti")
	assert_null(LairBoss.living_boss(f.state, &"forest_troll"))
	_near_lair()
	spawned = CombatFixture.of_type(f.step(), &"enemy_spawned")
	if assert_eq(spawned.size(), 1, "a living yeti does not keep the troll away"):
		assert_eq(spawned[0].data["def_id"], &"forest_troll")
	f.steps(20)
	assert_eq(_bosses().size(), 2)


func test_defeating_one_boss_leaves_the_other() -> void:
	_near_cave()
	f.step()
	var yeti: EntityState = LairBoss.living_boss(f.state, &"yeti")
	var events: Array[GameEvent] = Combat.kill_enemy(f.state, yeti, 1)
	assert_eq(events[-1].type, &"boss_defeated")
	assert_eq(events[-1].data, {"def_id": &"yeti", "entity_id": yeti.id})
	assert_eq(f.state.world.defeated_bosses, {&"yeti": true} as Dictionary[StringName, bool])
	f.steps(20)
	assert_null(LairBoss.living_boss(f.state, &"yeti"), "never respawns")
	_near_lair()
	f.step()
	assert_not_null(LairBoss.living_boss(f.state, &"forest_troll"), "the troll still comes")


func _yeti_windup(index: int, dx: float) -> EntityState:
	var yeti: EntityState = f.enemy(&"yeti", f.center() + Vector2(-dx, 0))
	f.engage(yeti, index)
	f.player.max_hp = 1000
	f.player.hp = 1000
	assert_eq(CombatFixture.of_type(f.step(), &"enemy_windup").size(), 1, "winds up")
	return yeti


func test_yeti_slam_is_a_wider_circle() -> void:
	var yeti: EntityState = _yeti_windup(0, 24.0)
	f.put_player(Enemies.body_center(yeti) + Vector2(-44, 0)) # behind, inside 48 px
	var hits: Array[GameEvent] = CombatFixture.of_type(_strike(), &"player_hit")
	if assert_eq(hits.size(), 1, "hits all around"):
		# str 40 x 1.4 = 56 - def 5 = 51 +-10%.
		var damage: int = hits[0].data["damage"]
		assert_true(damage >= 45 and damage <= 57, "damage %d" % damage)


func test_yeti_throws_a_boulder() -> void:
	_yeti_windup(1, 100.0)
	var events: Array[GameEvent] = _strike()
	var boulders: Array[EntityState] = []
	for id: int in f.state.entities:
		if f.state.entities[id].kind == EntityState.KIND_PROJECTILE:
			boulders.append(f.state.entities[id])
	if not assert_eq(boulders.size(), 1, "one boulder in the air"):
		return
	assert_eq(boulders[0].def_id, &"ice_boulder")
	events = f.steps_until(&"player_hit", 40)
	var hits: Array[GameEvent] = CombatFixture.of_type(events, &"player_hit")
	if assert_eq(hits.size(), 1, "it hits a player that stands still"):
		# str 40 - def 5 = 35 +-10%.
		var damage: int = hits[0].data["damage"]
		assert_true(damage >= 31 and damage <= 39, "damage %d" % damage)


func test_yeti_uses_both_attacks_in_turn() -> void:
	var yeti: EntityState = _yeti_windup(0, 30.0)
	f.player.max_hp = 100000
	f.player.hp = 100000
	var ids: Array = []
	for i: int in 400:
		for e: GameEvent in CombatFixture.of_type(f.step(), &"enemy_attacked"):
			if e.data["entity_id"] == yeti.id:
				ids.append(e.data["attack_id"])
	assert_eq(ids.slice(0, 4), [&"slam", &"boulder", &"slam", &"boulder"])


func test_defeated_bosses_are_told_apart() -> void:
	assert_false(f.state.world.is_boss_defeated(&"yeti"))
	f.state.world.defeated_bosses[&"forest_troll"] = true
	assert_false(f.state.world.is_boss_defeated(&"yeti"), "the troll's death is not the yeti's")

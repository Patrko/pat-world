extends TestCase
## A scripted fight with a fixed seed: sword swings, arrows, a dodge, skills, a block and
## enemy hits on the player (Combat.damage_player stands in for the task 15b AI). The
## same script always gives the same end state; its hash is pinned so any rule change
## that alters combat results shows up here (update FIGHT_HASH deliberately then).

const FIGHT_HASH: String = "d19879c1403a455d"


## Runs the fight; returns [end state dict, event log, state, enemy ids, {id: def id}].
func _run_fight(rng_seed: int) -> Array:
	var f: CombatFixture = CombatFixture.new(rng_seed, 40)
	var p: PlayerState = f.player
	p.level = 6
	p.skill_slots[0] = &"power_strike"
	p.skill_slots[1] = &"spin_slash"
	p.equipment[&"shield"] = &"wooden_shield"
	p.equipment[&"armor"] = &"leather_armor"
	p.inventory.set_slot(0, ItemStack.new(&"iron_sword", 1))
	p.inventory.set_slot(1, ItemStack.new(&"bow", 1))
	p.inventory.set_slot(10, ItemStack.new(&"arrow", 5))
	f.place_wall(Vector2i(14, 9))
	var c: Vector2 = f.center()
	var wolf_a: EntityState = f.enemy(&"wolf", c + Vector2(14, 0))
	var wolf_b: EntityState = f.enemy(&"wolf", c + Vector2(12, -9))
	var slime: EntityState = f.enemy(&"slime", c + Vector2(-15, 4))
	var skeleton: EntityState = f.enemy(&"skeleton", c + Vector2(0, 90))
	var log: Array = []
	for t: int in 240:
		var sim_tick: int = f.state.tick
		if t % 11 == 0 and t < 120:
			f.sim.submit(AttackCommand.new(Vector2(1.0, -0.3 + 0.05 * float(t % 7))))
		if t == 30:
			f.sim.submit(UseSkillCommand.new(1, Vector2.LEFT))
		if t == 44:
			f.sim.submit(UseSkillCommand.new(0, Vector2.RIGHT))
		if t == 60:
			f.sim.submit(DodgeCommand.new(Vector2(-1, 1)))
		if t == 130:
			f.sim.submit(SelectHotbarCommand.new(1))
		if t >= 132 and t % 17 == 0:
			f.sim.submit(AttackCommand.new(Vector2.DOWN))
		if t == 150:
			f.sim.submit(SetBlockCommand.new(true))
		# Enemy hits on the player (from whatever is still alive).
		if t % 23 == 5:
			for e: EntityState in Enemies.living(f.state):
				for ev: GameEvent in Combat.damage_player(f.state, 1, ContentDB.enemy(e.def_id).strength,
						Enemies.body_center(e)):
					log.append([sim_tick, String(ev.type), str(ev.data), ev.player_id])
		for ev: GameEvent in f.sim.step():
			log.append([sim_tick, String(ev.type), str(ev.data), ev.player_id])
	var defs: Dictionary = {}
	for e: EntityState in [wolf_a, wolf_b, slime, skeleton]:
		defs[e.id] = e.def_id
	return [f.state.to_dict(), log, f.state, [wolf_a.id, wolf_b.id, slime.id, skeleton.id], defs]


func _hash(result: Array) -> String:
	var text: String = JSON.stringify(result[0], "", true, true) + JSON.stringify(result[1])
	return SerialUtil.int64_to_hex(RngService.fnv1a64_string(text))


func test_scripted_fight_is_fixed() -> void:
	var a: Array = _run_fight(2024)
	var b: Array = _run_fight(2024)
	assert_eq(a[0], b[0], "same end state")
	assert_eq(a[1], b[1], "same event log")
	var state: GameState = a[2]
	var ids: Array = a[3]
	var player: PlayerState = state.players[1]
	var kills: int = 0
	for entry: Array in a[1]:
		if entry[1] == "enemy_killed":
			kills += 1
	var expected_xp: int = 0
	for id: int in ids:
		if not state.entities.has(id):
			expected_xp += ContentDB.enemy(a[4][id]).xp
	print("    fight: kills=%d xp=%d hp=%d arrows=%d hash=%s" % [kills, player.xp, player.hp,
			player.inventory.count_of(&"arrow"), _hash(a)])
	assert_eq(kills, 4 - ids.filter(func(id: int) -> bool: return state.entities.has(id)).size(),
			"one enemy_killed per dead enemy")
	assert_eq(player.xp, expected_xp, "XP = sum of the dead enemies' xp")
	assert_eq([kills, player.xp, player.hp, player.inventory.count_of(&"arrow")], [2, 17, 91, 0], "fixed result")
	assert_eq(_hash(a), FIGHT_HASH, "pinned fight result")
	var other: Array = _run_fight(77)
	assert_ne(_hash(other), _hash(a), "another seed rolls differently")

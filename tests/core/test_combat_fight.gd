extends TestCase
## A scripted fight with a fixed seed against AI enemies (a wolf pack, a slime and a
## spear-throwing goblin): sword swings, arrows, a dodge, skills and a block, while the
## enemies notice, chase, wind up and strike. The same script always gives the same end
## state; its hash is pinned so any rule change that alters combat or AI results shows up
## here (update FIGHT_HASH and the fixed result deliberately then).

## Re-pinned in task 17a: only the new PlayerState.stat_points field in the end state
## changed it (with that key removed the old hash 4a5205d1af16ce7c comes out again).
## Re-pinned in task 18: only the new keys changed it (GameState "npcs"; PlayerState
## "quests", "found_npcs", "unlocked_recipes", "dialogue_npc", "dialogue_node"); with
## them removed the 17a hash 18795f25191de31e comes out again.
## Re-pinned in task 20: only GameState.VERSION 1 -> 2 changed it (with "version" set
## back to 1 the task 18 hash 7b47824539fcf1ec comes out again).
## Re-pinned in task 22: only SurvivalSystem.HUNGER_EMPTY_TICKS 21600 -> 14400 changed it
## (the player's hunger in the end state); with it set back the task 20 hash
## 35f6f532ac8f9207 comes out again (the XP curve and troll changes do not touch it).
## Re-pinned for the blocked-chase fix: only the goblin's new no-progress window keys in
## the end state (ai "stall_tick", "stall_dist") changed it; with them removed the task 22
## hash a3cafe83aa3e0993 comes out again (same event log: nothing planned a path here).
## Re-pinned in task 26a: only the save shape changed it (GameState.VERSION 2 -> 3; WorldState
## "gen_version" new, "defeated_bosses" instead of the bool "boss_defeated"); in the old
## shape the hash 0357ee1d0942e090 comes out again.
## Re-pinned in task 27a: only the save shape changed it (GameState.VERSION 3 -> 4; new keys
## GameState "away_players", PlayerState "name", "sleeping", "bed_tile"); in the old shape
## the hash 4675317fe7de1a1b comes out again.
## Re-pinned for update 3 (SPEC 11): the save shape changed (GameState.VERSION 4 -> 5 and new
## keys); each part of the update checked that the old hash comes out again in the old shape.
## Re-pinned for the special weapons: only PlayerState "skill_ticks", "skill_targets",
## "sure_crit_ticks", "combo_hits" and "style" in `attack_swung` changed it (without them the
## old hash 79467ff4f2694b33 comes out again).
## Re-pinned for marked places (SPEC 11.10): only the new PlayerState.last_ping_tick changed it
## (with that key removed the hash 058d6470965b07eb comes out again).
## Re-pinned for the world events: the third kill is part of a streak now (KillStreak: twice
## the slime's 5 XP, its events), and there are new keys (WorldState "events", PlayerState
## "kill_streak", "kill_streak_until"). With the streak off and the keys removed the hash
## 11e78277f963d9a0 comes out again.
## Re-pinned for the returning dragon: only the new key WorldState "boss_returns" changed it
## (with that key removed the hash 461014b83f10ab02 comes out again).
const FIGHT_HASH: String = "921c458da9c1e553"


## The third kill (the slime) counts double.
const KILL_STREAK_XP: int = 5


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
	f.with_ai(wolf_a, wolf_a.id)
	var wolf_b: EntityState = f.with_ai(f.enemy(&"wolf", c + Vector2(12, -9)), wolf_a.id)
	var slime: EntityState = f.enemy(&"slime", c + Vector2(-15, 4))
	var goblin: EntityState = f.enemy(&"goblin", c + Vector2(0, 90))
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
		for ev: GameEvent in f.sim.step():
			log.append([sim_tick, String(ev.type), str(ev.data), ev.player_id])
	var defs: Dictionary = {}
	for e: EntityState in [wolf_a, wolf_b, slime, goblin]:
		defs[e.id] = e.def_id
	return [f.state.to_dict(), log, f.state, [wolf_a.id, wolf_b.id, slime.id, goblin.id], defs]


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
	var expected_xp: int = KILL_STREAK_XP
	for id: int in ids:
		if not state.entities.has(id):
			expected_xp += ContentDB.enemy(a[4][id]).xp
	print("    fight: kills=%d xp=%d hp=%d arrows=%d hash=%s" % [kills, player.xp, player.hp,
			player.inventory.count_of(&"arrow"), _hash(a)])
	assert_eq(kills, 4 - ids.filter(func(id: int) -> bool: return state.entities.has(id)).size(),
			"one enemy_killed per dead enemy")
	assert_eq(player.xp, expected_xp, "XP = sum of the dead enemies' xp and the streak")
	var types: Dictionary = {}
	for entry: Array in a[1]:
		types[entry[1]] = true
	for t: String in ["enemy_windup", "enemy_attacked", "player_hit", "enemy_state_changed"]:
		assert_true(types.has(t), "the AI fought back: %s" % t)
	assert_eq([kills, player.xp, player.hp, player.inventory.count_of(&"arrow")], [3, 34, 97, 0], "fixed result")
	assert_eq(_hash(a), FIGHT_HASH, "pinned fight result")
	var other: Array = _run_fight(77)
	assert_ne(_hash(other), _hash(a), "another seed rolls differently")

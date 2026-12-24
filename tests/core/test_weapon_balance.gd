extends TestCase
## Balance of the weapons (SPEC 11.7) at equal level: damage per second on training dummies,
## and a simple bot that fights a wolf pack and the forest troll with each of them. Prints
## the table.

const LEVEL: int = 12
const STRENGTH: int = 12
const TICKS: int = 400
## Weapon -> how far from the body the bot stands.
const WEAPONS: Dictionary[StringName, float] = {
	&"iron_sword": 16.0, &"frost_sword": 16.0, &"obsidian_sword": 16.0, &"dragon_sword": 16.0, &"star_sword": 16.0,
	&"war_hammer": 18.0, &"bow": 90.0, &"crossbow": 90.0, &"boomerang": 60.0, &"fire_staff": 80.0, &"ice_staff": 60.0,
	&"lightning_staff": 70.0, &"bomb": 70.0,
}
const NEW_WEAPONS: Array[StringName] = [&"star_sword", &"war_hammer", &"crossbow", &"boomerang", &"fire_staff",
	&"ice_staff", &"lightning_staff", &"bomb"]


func _arm(f: CombatFixture, item_id: StringName) -> void:
	f.player.level = LEVEL
	f.player.stats[&"str"] = STRENGTH
	f.hold(item_id, 20 if item_id == &"bomb" else 1)
	f.player.inventory.set_slot(4, ItemStack.new(&"arrow", 50))
	f.player.inventory.set_slot(5, ItemStack.new(&"mana_crystal", 20))


## Damage per second on `count` still dummies side by side, with endless breath.
func _dps(item_id: StringName, count: int) -> float:
	var f: CombatFixture = CombatFixture.new(11)
	for system: Script in [EnemyAISystem, SpawnSystem, AnimalSystem] as Array[Script]:
		f.sim.remove_system(system)
	_arm(f, item_id)
	var dummies: Array[EntityState] = []
	var places: Array[Vector2] = []
	for i: int in count:
		var side: float = float((i + 1) >> 1) * (1.0 if i % 2 == 1 else -1.0)
		dummies.append(f.enemy(&"wolf", f.center() + Vector2(WEAPONS[item_id], side * 14.0), 1000000))
		places.append(dummies[i].position)
	var hurt: int = 0
	for tick: int in TICKS:
		f.player.stamina = 100.0
		if f.player.inventory.get_slot(0) != null and f.player.inventory.get_slot(0).item_id == &"bomb":
			f.player.inventory.get_slot(0).count = 20
		for i: int in count:
			dummies[i].position = places[i]
			dummies[i].forced_ticks_left = 0
			hurt += 1000000 - dummies[i].hp
			dummies[i].hp = 1000000
		var attack: AttackCommand = AttackCommand.new(Vector2.RIGHT, int(WEAPONS[item_id]))
		f.step(attack if attack.validate(f.state).is_empty() else null)
	return float(hurt) * 20.0 / float(TICKS)


## Seconds until the bot has killed everything; INF when it fell or took over two minutes.
func _fight(item_id: StringName, enemy_ids: Array[StringName]) -> float:
	var f: CombatFixture = CombatFixture.new(5, 40)
	f.sim.remove_system(SpawnSystem)
	f.sim.remove_system(AnimalSystem)
	_arm(f, item_id)
	f.player.equipment[&"armor"] = &"iron_armor"
	f.player.inventory.set_slot(6, ItemStack.new(&"health_potion", 5))
	f.put_player(Vector2(320, 320))
	var pack: Array[EntityState] = []
	for i: int in enemy_ids.size():
		var enemy: EntityState = f.enemy(enemy_ids[i], f.center() + Vector2(110, -30 + 25 * i))
		pack.append(f.with_ai(enemy))
	for tick: int in 2400:
		var nearest: EntityState = null
		for enemy: EntityState in pack:
			if f.state.entities.has(enemy.id) and enemy.hp > 0 and (nearest == null \
					or Enemies.body_center(enemy).distance_to(f.center()) < Enemies.body_center(nearest).distance_to(f.center())):
				nearest = enemy
		if nearest == null:
			return float(tick) / 20.0
		if f.player.fainted:
			return INF
		var to: Vector2 = Enemies.body_center(nearest) - f.center()
		var cmds: Array[Command] = []
		if f.player.hp * 2 < f.player.max_hp and f.player.inventory.has(&"health_potion"):
			cmds.append(UseItemCommand.new(6))
		var wanted: float = WEAPONS[item_id] + (nearest.radius - 6.0 if WEAPONS[item_id] < 20.0 else 0.0)
		var step: Vector2 = Vector2.ZERO
		if to.length() > wanted + 6.0:
			step = to.normalized()
		elif to.length() < wanted - 20.0:
			step = -to.normalized()
		if step != Vector2.ZERO and f.player.forced_ticks_left == 0:
			var motion: Vector2 = step * MoveCommand.speed_of(f.player, false, false) / 20.0
			cmds.append(MoveCommand.new(Collision.move_and_slide(f.state, f.player.position, motion, Collision.PLAYER_BOX),
					Combat.cardinal(to)))
		var reach: float = Combat.weapon_of(f.player).reach_px + nearest.radius
		var attack: AttackCommand = AttackCommand.new(to, maxi(int(to.length()), 1))
		if to.length() < reach and attack.validate(f.state).is_empty():
			cmds.append(attack)
		for cmd: Command in cmds:
			f.sim.submit(cmd)
		f.sim.step()
	return INF


func test_damage_per_second() -> void:
	var one: Dictionary[StringName, float] = {}
	var four: Dictionary[StringName, float] = {}
	print("    weapon            1 enemy  4 enemies   (damage per second, level %d)" % LEVEL)
	for item_id: StringName in WEAPONS:
		one[item_id] = _dps(item_id, 1)
		four[item_id] = _dps(item_id, 4)
		print("    %-16s %8.1f %10.1f" % [item_id, one[item_id], four[item_id]])
	for item_id: StringName in NEW_WEAPONS:
		assert_true(one[item_id] > one[&"iron_sword"] * 0.35, "%s is no toy" % item_id)
		if item_id != &"star_sword":
			assert_true(one[item_id] < one[&"obsidian_sword"], "%s: a sidegrade against one enemy" % item_id)
			assert_true(four[item_id] < four[&"dragon_sword"] * 1.3, "%s does not beat the top gear by far" % item_id)
	assert_true(one[&"star_sword"] >= one[&"obsidian_sword"], "star gear is at the top")
	assert_true(four[&"war_hammer"] > one[&"war_hammer"] * 2.0, "the hammer is for crowds")
	assert_true(four[&"lightning_staff"] > one[&"lightning_staff"] * 2.0, "so is lightning")


func test_a_bot_wins_with_each() -> void:
	print("    weapon           wolf pack   forest troll   (seconds)")
	for item_id: StringName in NEW_WEAPONS:
		var wolves: float = _fight(item_id, [&"wolf", &"wolf", &"wolf"])
		var troll: float = _fight(item_id, [&"forest_troll"])
		print("    %-16s %9.1f %14.1f" % [item_id, wolves, troll])
		assert_true(wolves <= 45.0, "%s against wolves: %.1f s" % [item_id, wolves])
		assert_true(troll <= 90.0, "%s against the troll: %.1f s" % [item_id, troll])

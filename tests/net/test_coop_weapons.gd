extends TestCase
## The special weapons and big skills used by a co-op client over 127.0.0.1: the commands
## arrive, everybody ends up with the same world, and friends are never hurt.

var _coop: CoopFixture


func after_each() -> void:
	if _coop != null:
		_coop.close()
		_coop = null


func test_a_client_uses_everything() -> void:
	_coop = CoopFixture.new()
	_coop.pump(10)
	var ann: Node = _coop.join("Ann")
	_coop.pump(20)
	assert_eq(_coop.differences(), "", "same tick, same world")
	var items: Array[StringName] = [&"bomb", &"fire_staff", &"ice_staff", &"lightning_staff", &"boomerang", &"war_hammer",
			&"star_sword", &"grapple_hook"]
	# The same gifts in both copies of the world.
	for server: Node in [_coop.host, ann] as Array[Node]:
		var state: GameState = CoopFixture.state_of(server)
		var player: PlayerState = state.players[2]
		for i: int in items.size():
			player.inventory.set_slot(i, ItemStack.new(items[i], 1))
		player.inventory.set_slot(20, ItemStack.new(&"mana_crystal", 9))
		player.level = 18
		player.skill_slots.assign([&"meteor_strike", &"whirlwind"])
		var goblin: EntityState = Enemies.spawn(state, &"goblin", player.position + Vector2(30, 0))
		goblin.hp = 5000
		StatusEffects.apply(goblin, StatusEffects.STUNNED, StatusEffects.MAX_TICKS)
	assert_eq(_coop.differences(), "", "still the same")
	var on_host: GameState = CoopFixture.state_of(_coop.host)
	var seen: Dictionary[StringName, bool] = {}
	var styles: Dictionary[StringName, bool] = {}
	_coop.host.connect("event", func(e: GameEvent) -> void:
		seen[e.type] = true
		if e.type == &"attack_swung":
			styles[e.data["style"]] = true)
	for i: int in items.size():
		ann.call("submit", SelectHotbarCommand.new(i))
		ann.call("submit", AttackCommand.new(Vector2.RIGHT, 40))
		_coop.pump(45)
	for slot: int in 2:
		ann.call("submit", UseSkillCommand.new(slot, Vector2.RIGHT, 30))
		_coop.pump(45)
	assert_eq(_coop.differences(), "")
	assert_true(styles.size() >= 7, "styles used: %s" % [styles.keys()])
	for type: StringName in [&"explosion", &"lightning_struck", &"skill_marked", &"skill_ended"]:
		assert_true(seen.has(type), type)
	assert_eq(on_host.players[1].hp, on_host.players[1].max_hp, "the friend beside it is not hurt")


## Beaten before the friend came: the friend gets the wait with the world, both hear of the
## return in the same tick, and both find it in its nest.
func test_the_dragon_comes_back_for_everybody() -> void:
	_coop = CoopFixture.new()
	_coop.pump(5)
	var dragon: EnemyDef = ContentDB.enemy(&"dragon")
	LairBoss.mark_defeated(CoopFixture.state_of(_coop.host), dragon)
	var ann: Node = _coop.join("Ann")
	_coop.pump(20)
	assert_eq(_coop.differences(), "", "same tick, same world")
	assert_eq(CoopFixture.state_of(ann).world.boss_returns.size(), 1, "the friend knows of the wait")
	var heard: Dictionary[Node, Array] = {}
	for server: Node in [_coop.host, ann] as Array[Node]:
		heard[server] = []
		server.connect("event", func(e: GameEvent) -> void:
			if e.type == &"boss_returned":
				heard[server].append(CoopFixture.state_of(server).tick))
		CoopFixture.state_of(server).clock.day += dragon.returns_after_days
	_coop.pump(20)
	assert_eq(heard[_coop.host].size(), 1)
	assert_eq(heard[ann], heard[_coop.host], "in the same tick")
	assert_eq(_coop.differences(), "", "at the same tick again, before both are changed")
	for server: Node in [_coop.host, ann] as Array[Node]:
		var state: GameState = CoopFixture.state_of(server)
		state.players[1].position = LairBoss.home_center(state, WorldGen.LAIR_DRAGON_NEST) + Vector2(0, -130)
	_coop.pump(10)
	assert_not_null(LairBoss.living_boss(CoopFixture.state_of(ann), &"dragon"), "it is there")
	assert_eq(_coop.differences(), "", "still the same")

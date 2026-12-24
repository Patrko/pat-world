extends TestCase
## What a blood moon costs: 40 raiders around a wooden base with somebody in it, next to an
## ordinary fight with 40 enemies in the open, measured one after the other in the same process
## (so other programs slow both). Prints both medians.

const TICKS: int = 600
const ENEMIES: int = 40
const KINDS: Array[StringName] = [&"slime", &"wolf", &"goblin", &"cave_bat", &"skeleton"]
## A raid may take this many times as long as ordinary enemies.
const MAX_FACTOR: float = 1.6


func test_forty_raiders_around_a_base() -> void:
	# The first round only warms up.
	_run(false)
	var normal: int = _run(false)
	var raid: int = _run(true)
	print("    raid bench: %d enemies, ordinary fight median %d us/tick, raid on a base %d us/tick" % [ENEMIES, normal, raid])
	assert_true(raid < normal * MAX_FACTOR, "raiders %d us, ordinary %d us" % [raid, normal])


## Median time of a tick in microseconds.
func _run(raid: bool) -> int:
	var f: CombatFixture = CombatFixture.new(3, 100)
	var state: GameState = f.state
	state.clock.day = 9
	state.clock.tick_in_day = ClockState.ticks_at(22)
	f.put_player(WorldState.tile_center(Vector2i(50, 50)))
	f.player.spawn_point = f.player.position
	for y: int in range(-4, 5):
		for x: int in range(-4, 5):
			if raid and maxi(absi(x), absi(y)) == 4:
				state.world.put_structure(Vector2i(50 + x, 50 + y), WorldState.make_structure_entry(&"wall"))
	state.world.events.moon_active = raid
	for i: int in ENEMIES:
		var at: Vector2 = f.center() + Vector2.from_angle(TAU * i / ENEMIES) * (100.0 + 3.0 * i)
		var enemy: EntityState = f.with_ai(f.enemy(KINDS[i % KINDS.size()], at, 100000))
		if raid:
			RaidSystem.enlist(enemy)
		else:
			f.engage(enemy)
	var times: PackedInt64Array = PackedInt64Array()
	for i: int in TICKS:
		f.player.hp = 100
		var start: int = Time.get_ticks_usec()
		f.sim.step()
		times.append(Time.get_ticks_usec() - start)
	times.sort()
	return times[TICKS / 2]

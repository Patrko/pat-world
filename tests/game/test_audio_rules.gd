extends TestCase
## The pure rules of the sound (task 25, SPEC 10.1): music choice and crossfade, distance
## and pan, voice limits, footsteps, and which sound a command, button or node makes.


# --- Music ---

func test_music_priorities() -> void:
	assert_eq(MusicRules.pick(true, true, true), SoundBank.MUSIC_BOSS)
	assert_eq(MusicRules.pick(false, true, true), SoundBank.MUSIC_SNOW)
	assert_eq(MusicRules.pick(false, false, true), SoundBank.MUSIC_NIGHT)
	assert_eq(MusicRules.pick(false, false, false), SoundBank.MUSIC_DAY)
	assert_true(MusicRules.is_night(ClockState.PHASE_DUSK), "from dusk")
	assert_true(MusicRules.is_night(ClockState.PHASE_NIGHT))
	assert_false(MusicRules.is_night(ClockState.PHASE_DAWN), "to dawn")
	assert_false(MusicRules.is_night(ClockState.PHASE_DAY))


func test_snow_music_waits_three_seconds_both_ways() -> void:
	var rules: MusicRules = MusicRules.new()
	assert_eq(rules.update(0.5, false, false, false), SoundBank.MUSIC_DAY)
	for i: int in 5:
		assert_eq(rules.update(0.5, false, true, false), SoundBank.MUSIC_DAY, "%.1f s on snow" % (0.5 * (i + 1)))
	assert_eq(rules.update(0.5, false, true, false), SoundBank.MUSIC_SNOW, "after 3 s")
	for i: int in 5:
		assert_eq(rules.update(0.5, false, false, false), SoundBank.MUSIC_SNOW, "leaving takes 3 s too")
	rules.update(0.5, false, true, false)
	for i: int in 5:
		assert_eq(rules.update(0.5, false, false, false), SoundBank.MUSIC_SNOW, "a step back starts over")
	assert_eq(rules.update(0.5, false, false, false), SoundBank.MUSIC_DAY)


func test_first_look_counts_at_once_and_boss_never_waits() -> void:
	var rules: MusicRules = MusicRules.new()
	assert_eq(rules.update(0.0, false, true, true), SoundBank.MUSIC_SNOW, "loaded standing on snow")
	assert_eq(rules.update(0.01, true, true, true), SoundBank.MUSIC_BOSS)
	assert_eq(rules.update(0.01, false, true, true), SoundBank.MUSIC_SNOW)
	rules.reset()
	assert_eq(rules.update(0.0, false, false, true), SoundBank.MUSIC_NIGHT, "another world")


func test_crossfade_takes_two_seconds_at_even_power() -> void:
	var fader: MusicFader = MusicFader.new(3)
	assert_false(fader.advance(1.0), "nothing wanted: nothing moves")
	fader.wanted = 0
	fader.advance(2.0)
	assert_almost_eq(fader.gain(0), 1.0)
	fader.wanted = 1
	for i: int in 19:
		assert_true(fader.advance(0.1), "still fading")
		assert_almost_eq(pow(fader.gain(0), 2.0) + pow(fader.gain(1), 2.0), 1.0, 0.0001)
	fader.advance(0.11)
	assert_eq(fader.gain(0), 0.0)
	assert_almost_eq(fader.gain(1), 1.0)


func test_changing_the_mind_mid_fade_never_jumps() -> void:
	var fader: MusicFader = MusicFader.new(3)
	fader.wanted = 0
	fader.advance(2.0)
	var before: Array[float] = [1.0, 0.0, 0.0]
	for i: int in 60:
		fader.wanted = [1, 2, 0][(i / 7) % 3]
		fader.advance(0.05)
		for t: int in 3:
			assert_true(absf(fader.level(t) - before[t]) <= 0.0251, "track %d step %d" % [t, i])
			before[t] = fader.level(t)


# --- Places ---

func test_gain_falls_to_silence_at_sixteen_tiles() -> void:
	assert_eq(SpatialRules.gain(Vector2.ZERO), 1.0)
	assert_eq(SpatialRules.gain(Vector2(SpatialRules.NEAR_PX, 0)), 1.0)
	assert_eq(SpatialRules.gain(Vector2(0, 16 * 16)), 0.0)
	assert_eq(SpatialRules.gain(Vector2(4000, 0)), 0.0)
	var last: float = 1.0
	for tiles: int in range(3, 17):
		var gain: float = SpatialRules.gain(Vector2(tiles * 16, 0))
		assert_true(gain < last, "%d tiles: %.3f quieter than %.3f" % [tiles, gain, last])
		last = gain


func test_pan_follows_the_side_and_keeps_both_ears() -> void:
	assert_eq(SpatialRules.pan(Vector2(0, 90)), 0.0)
	assert_almost_eq(SpatialRules.pan(Vector2(80, 0)), -SpatialRules.pan(Vector2(-80, 0)))
	assert_true(SpatialRules.pan(Vector2(80, 0)) > 0.0, "right is positive")
	assert_almost_eq(SpatialRules.pan(Vector2(9000, 0)), SpatialRules.MAX_PAN)
	assert_true(SpatialRules.MAX_PAN < 1.0)


# --- Voices ---

func test_forty_milliseconds_between_copies() -> void:
	var limiter: VoiceLimiter = VoiceLimiter.new(8)
	assert_true(limiter.claim(&"hit", 1000, 300) >= 0)
	assert_eq(limiter.claim(&"hit", 1039, 300), VoiceLimiter.REFUSED)
	assert_true(limiter.claim(&"crit", 1039, 300) >= 0, "another effect may")
	assert_true(limiter.claim(&"hit", 1040, 300) >= 0)
	# Also when the first is already over.
	assert_true(limiter.claim(&"blip", 2000, 10) >= 0)
	assert_eq(limiter.claim(&"blip", 2020, 10), VoiceLimiter.REFUSED)
	assert_true(limiter.claim(&"blip", 2040, 10) >= 0)


func test_three_copies_at_most() -> void:
	var limiter: VoiceLimiter = VoiceLimiter.new(8)
	for i: int in 3:
		assert_true(limiter.claim(&"hit", 1000 + i * 50, 400) >= 0)
	assert_eq(limiter.claim(&"hit", 1200, 400), VoiceLimiter.REFUSED)
	assert_true(limiter.claim(&"hit", 1400, 400) >= 0, "the first is over")
	assert_eq(limiter.busy(1400), 3)


func test_a_full_pool_drops_the_oldest() -> void:
	var limiter: VoiceLimiter = VoiceLimiter.new(3)
	var first: int = limiter.claim(&"a", 1000, 900)
	limiter.claim(&"b", 1010, 900)
	limiter.claim(&"c", 1020, 900)
	assert_eq(limiter.claim(&"d", 1030, 900), first)
	assert_eq(limiter.busy(1030), 3)
	limiter.reset()
	assert_eq(limiter.busy(1030), 0)


# --- Footsteps ---

func test_the_ground_decides_the_footstep() -> void:
	assert_eq(FootstepRules.effect_for(&"grass", &""), SoundBank.STEP_GRASS)
	assert_eq(FootstepRules.effect_for(&"forest", &""), SoundBank.STEP_GRASS)
	assert_eq(FootstepRules.effect_for(&"sand", &""), SoundBank.STEP_SAND)
	assert_eq(FootstepRules.effect_for(&"rocky", &""), SoundBank.STEP_STONE)
	assert_eq(FootstepRules.effect_for(&"snow", &""), SoundBank.STEP_SNOW)
	assert_eq(FootstepRules.effect_for(&"snow", &"floor"), SoundBank.STEP_WOOD, "a floor covers the ground")
	assert_eq(FootstepRules.effect_for(&"ash", &""), SoundBank.STEP_SAND)
	assert_eq(FootstepRules.effect_for(&"basalt", &""), SoundBank.STEP_STONE)
	assert_eq(FootstepRules.effect_for(&"cheese", &""), SoundBank.STEP_GRASS, "unknown ground")
	for id: int in Terrain.ALL_COUNT:
		assert_true(FootstepRules.GROUND.has(Terrain.name_of(id)), "%s has a footstep" % Terrain.name_of(id))


func test_two_steps_per_walk_cycle() -> void:
	var steps: int = 0
	var previous: int = -1
	for frame: int in [0, 0, 1, 1, 2, 3, 3, 0, 1, 2, 3, -1]:
		if FootstepRules.lands(previous, frame):
			steps += 1
		previous = frame
	assert_eq(steps, 4, "two cycles")
	assert_false(FootstepRules.lands(3, -1), "stopping is no step")


# --- Events ---

func test_gathering_sounds_by_tool() -> void:
	var node: NodeDef = NodeDef.new()
	assert_eq(SoundRules.gather_effect(node), SoundBank.PLUCK)
	assert_eq(SoundRules.depleted_effect(node), SoundBank.PLUCK)
	node.tool_kind = &"axe"
	assert_eq(SoundRules.gather_effect(node), SoundBank.CHOP)
	assert_eq(SoundRules.depleted_effect(node), SoundBank.NODE_DEPLETED)
	node.tool_kind = &"pickaxe"
	assert_eq(SoundRules.gather_effect(node), SoundBank.MINE)
	assert_eq(SoundRules.gather_effect(null), SoundBank.PLUCK)


func test_interface_sounds() -> void:
	assert_eq(SoundRules.button_effect("Back"), SoundBank.UI_BACK)
	assert_eq(SoundRules.button_effect("Play"), SoundBank.UI_CONFIRM)
	assert_eq(SoundRules.command_effect(&"move_item"), SoundBank.INVENTORY_MOVE)
	assert_eq(SoundRules.command_effect(&"craft"), SoundRules.HANDLED)
	assert_eq(SoundRules.panel_effect(PanelRules.NONE, PanelRules.INVENTORY), SoundBank.UI_CONFIRM)
	assert_eq(SoundRules.panel_effect(PanelRules.INVENTORY, PanelRules.NONE), SoundBank.UI_BACK)
	assert_eq(SoundRules.panel_effect(PanelRules.NONE, PanelRules.CHEST), &"", "chest_opened sounds")
	assert_eq(SoundRules.panel_effect(PanelRules.DIALOGUE, PanelRules.NONE), &"")


func test_dialogue_blips_every_third_character() -> void:
	var blips: int = 0
	for typed: int in 30:
		if SoundRules.blips(typed, typed + 1):
			blips += 1
	assert_eq(blips, 10)
	assert_false(SoundRules.blips(20, 0), "a new line of text")


func test_nearest_two_fires() -> void:
	var fires: Array[Vector2i] = [Vector2i(30, 0), Vector2i(4, 0), Vector2i(9, 0), Vector2i(2, 0)]
	var at: Vector2 = Vector2(8, 8)
	var first: int = SoundRules.nearest_fire(fires, at)
	assert_eq(first, 3)
	assert_eq(SoundRules.nearest_fire(fires, at, first), 1)
	assert_eq(SoundRules.nearest_fire([Vector2i(30, 0)], at), -1, "out of hearing")

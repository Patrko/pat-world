extends TestCase
## The pure rules of the sound (task 25, SPEC 10.1): music choice and crossfade, distance
## and pan, voice limits, footsteps, and which sound a command, button or node makes.


# --- Music ---

func test_music_priorities() -> void:
	const NONE: StringName = &""
	assert_eq(MusicRules.pick(&"dragon", true, &"snow", true), SoundBank.MUSIC_DRAGON, "the dragon first")
	assert_eq(MusicRules.pick(&"slime_king", true, &"snow", true), SoundBank.MUSIC_BOSS)
	assert_eq(MusicRules.pick(NONE, true, &"snow", true), SoundBank.MUSIC_BLOOD_MOON, "a blood moon in the snow")
	assert_eq(MusicRules.pick(NONE, false, &"snow", true), SoundBank.MUSIC_SNOW)
	assert_eq(MusicRules.pick(NONE, false, &"wastes", true), SoundBank.MUSIC_EMBER)
	assert_eq(MusicRules.pick(NONE, false, NONE, true), SoundBank.MUSIC_NIGHT)
	assert_eq(MusicRules.pick(NONE, false, NONE, false), SoundBank.MUSIC_DAY)
	for ground: StringName in [&"ash", &"basalt", &"lava"]:
		assert_eq(MusicRules.land_of(ground), MusicRules.LAND_WASTES, String(ground))
	assert_eq(MusicRules.land_of(&"grass"), NONE)
	assert_true(MusicRules.is_night(ClockState.PHASE_DUSK), "from dusk")
	assert_true(MusicRules.is_night(ClockState.PHASE_NIGHT))
	assert_false(MusicRules.is_night(ClockState.PHASE_DAWN), "to dawn")
	assert_false(MusicRules.is_night(ClockState.PHASE_DAY))


func test_land_music_waits_three_seconds_both_ways() -> void:
	for land: Array in [[&"snow", SoundBank.MUSIC_SNOW], [&"ash", SoundBank.MUSIC_EMBER]]:
		var rules: MusicRules = MusicRules.new()
		assert_eq(rules.update(0.5, &"", false, &"grass", false), SoundBank.MUSIC_DAY)
		for i: int in 5:
			assert_eq(rules.update(0.5, &"", false, land[0], false), SoundBank.MUSIC_DAY, "%.1f s there" % (0.5 * (i + 1)))
		assert_eq(rules.update(0.5, &"", false, land[0], false), land[1], "after 3 s")
		for i: int in 5:
			assert_eq(rules.update(0.5, &"", false, &"grass", false), land[1], "leaving takes 3 s too")
		rules.update(0.5, &"", false, land[0], false)
		for i: int in 5:
			assert_eq(rules.update(0.5, &"", false, &"grass", false), land[1], "a step back starts over")
		assert_eq(rules.update(0.5, &"", false, &"grass", false), SoundBank.MUSIC_DAY)


func test_first_look_counts_at_once_and_fights_never_wait() -> void:
	var rules: MusicRules = MusicRules.new()
	assert_eq(rules.update(0.0, &"", false, &"snow", true), SoundBank.MUSIC_SNOW, "loaded standing on snow")
	assert_eq(rules.update(0.01, &"dragon", true, &"snow", true), SoundBank.MUSIC_DRAGON)
	assert_eq(rules.update(0.01, &"", true, &"snow", true), SoundBank.MUSIC_BLOOD_MOON)
	assert_eq(rules.update(0.01, &"", false, &"snow", true), SoundBank.MUSIC_SNOW)
	rules.reset()
	assert_eq(rules.update(0.0, &"", false, &"basalt", true), SoundBank.MUSIC_EMBER, "another world")


# --- Ambience ---

func _bed(bed: StringName, weather: StringName, ground: StringName, night: bool = false, moon: bool = false) -> float:
	return AmbienceRules.level_of(AmbienceRules.levels(weather, ground, night, moon), bed)


func test_ambience_follows_place_weather_and_time() -> void:
	assert_true(_bed(SoundBank.BIRDS, Weather.CLEAR, &"forest") > _bed(SoundBank.BIRDS, Weather.CLEAR, &"grass"))
	assert_eq(_bed(SoundBank.BIRDS, Weather.CLEAR, &"forest", true), 0.0, "birds sleep")
	assert_true(_bed(SoundBank.INSECTS, Weather.CLEAR, &"grass", true) > 0.0)
	assert_eq(_bed(SoundBank.INSECTS, Weather.CLEAR, &"grass", true, true), 0.0, "silent under a blood moon")
	assert_eq(_bed(SoundBank.BIRDS, Weather.RAIN, &"forest"), 0.0, "and in the rain")
	assert_true(_bed(SoundBank.RAIN, Weather.STORM, &"grass") > _bed(SoundBank.RAIN, Weather.RAIN, &"grass"))
	assert_true(_bed(SoundBank.STORM, Weather.STORM, &"grass") > 0.0)
	assert_eq(_bed(SoundBank.STORM, Weather.RAIN, &"grass"), 0.0)
	assert_true(_bed(SoundBank.SNOW_WIND, Weather.SNOW, &"snow") > _bed(SoundBank.SNOW_WIND, Weather.CLEAR, &"snow"))
	assert_true(_bed(SoundBank.EMBERS, Weather.CLEAR, &"ash") > 0.0)
	assert_eq(_bed(SoundBank.BIRDS, Weather.CLEAR, &"basalt"), 0.0)
	for weather: StringName in Weather.IDS:
		for id: int in Terrain.ALL_COUNT:
			var levels: PackedFloat32Array = AmbienceRules.levels(weather, Terrain.name_of(id), false, false)
			assert_eq(levels.size(), SoundBank.BEDS.size())
			for level: float in levels:
				assert_true(level >= 0.0 and level <= 1.0)


func test_ambience_fades_and_is_dull_inside() -> void:
	var player: AmbiencePlayer = AmbiencePlayer.new()
	var forest: PackedFloat32Array = AmbienceRules.levels(Weather.CLEAR, &"forest", false, false)
	var rain: PackedFloat32Array = AmbienceRules.levels(Weather.RAIN, &"forest", false, false)
	player.update(10.0, forest, false, false)
	assert_almost_eq(player.gain(SoundBank.BIRDS), 1.0, 0.001)
	player.update(1.0, rain, false, false)
	assert_true(player.gain(SoundBank.BIRDS) > 0.3 and player.gain(SoundBank.RAIN) > 0.3, "both for a while")
	player.update(10.0, rain, false, false)
	assert_eq(player.gain(SoundBank.BIRDS), 0.0)
	var outside: float = player.gain(SoundBank.RAIN)
	player.update(10.0, rain, true, false)
	assert_almost_eq(player.gain(SoundBank.RAIN), outside * AmbienceRules.SHELTER_GAIN, 0.001, "inside")
	var bus: int = AudioServer.get_bus_index(SoundBank.BUS_OUTDOORS)
	assert_eq(AudioServer.get_bus_send(bus), SoundBank.BUS_AMBIENCE, "the ambience volume applies")
	assert_almost_eq((AudioServer.get_bus_effect(bus, 0) as AudioEffectLowPassFilter).cutoff_hz, AmbiencePlayer.SHELTER_HZ, 1.0)
	player.update(10.0, rain, false, true)
	assert_almost_eq(player.gain(SoundBank.RAIN), outside * AmbiencePlayer.DUCK, 0.001, "under something important")
	player.silence()
	assert_eq(player.gain(SoundBank.RAIN), 0.0)
	player.free()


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


func test_nothing_important_gives_way() -> void:
	var limiter: VoiceLimiter = VoiceLimiter.new(2)
	var normal: int = limiter.claim(&"hit", 1000, 900)
	var horn: int = limiter.claim(&"horn", 1010, 900, VoiceLimiter.IMPORTANT)
	assert_eq(limiter.claim(&"step", 1020, 900, VoiceLimiter.BACKGROUND), VoiceLimiter.REFUSED, "no room for a footstep")
	assert_eq(limiter.claim(&"crit", 1030, 900), normal, "among equals the oldest")
	assert_eq(limiter.claim(&"bite", 1040, 900, VoiceLimiter.IMPORTANT), normal, "the less important one")
	assert_eq(limiter.claim(&"hit", 1100, 900), VoiceLimiter.REFUSED, "both are important now")
	assert_true(limiter.gives_way(horn, 1100) == false)
	assert_eq(limiter.claim(&"a", 2000, 900, VoiceLimiter.NORMAL, 1), 0)
	assert_eq(limiter.claim(&"a", 2100, 900, VoiceLimiter.NORMAL, 1), VoiceLimiter.REFUSED, "one copy only")


func test_priorities_and_limits_name_real_effects() -> void:
	for list: Array in [SoundBank.IMPORTANT, SoundBank.BACKGROUND, SoundBank.CROWDED.keys(), SoundBank.LOOPING,
			SoundBank.TUNED, SoundBank.PAIRED]:
		for effect: StringName in list:
			assert_true(SoundBank.EFFECTS.has(effect), String(effect))
	var seen: Dictionary[StringName, bool] = {}
	for effect: StringName in SoundBank.EFFECTS:
		assert_false(seen.has(effect), "%s twice" % effect)
		seen[effect] = true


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
	node.depleted_to = NodeDef.DEPLETED_STUMP
	assert_eq(SoundRules.depleted_effect(node), SoundBank.TREE_FALL)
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

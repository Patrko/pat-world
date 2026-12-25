extends TestCase
## Sounds and the game scene are loaded in the background (SoundBank.preload_all(),
## GameSceneLoader): whoever wants one gets it, loaded or not.


func test_every_sound_is_there_after_a_background_load() -> void:
	SoundBank.preload_all([SoundBank.MUSIC_DAY, SoundBank.MUSIC_NIGHT], true)
	# At once, while most of them still load.
	assert_true(SoundBank.track(SoundBank.MUSIC_NIGHT) != null)
	for id: StringName in SoundBank.EFFECTS:
		assert_eq(SoundBank.effect(id).size(), 2 if SoundBank.PAIRED.has(id) else 1, String(id))
	for id: StringName in SoundBank.BEDS:
		assert_true(SoundBank.bed(id) != null, String(id))
	assert_true(SoundBank.track(SoundBank.MUSIC_DAY) != null)
	SoundBank.preload_all([SoundBank.MUSIC_DAY], true)
	assert_eq(SoundBank._requested, {} as Dictionary[String, bool], "nothing is loaded twice")
	# One that nobody asked for before.
	assert_true(SoundBank.track(SoundBank.MUSIC_BOSS) != null)


func test_the_game_scene_is_there_asked_for_or_not() -> void:
	GameSceneLoader.request()
	GameSceneLoader.request()
	assert_true(GameSceneLoader.scene().can_instantiate(), "waited for")
	assert_true(GameSceneLoader.scene().can_instantiate(), "not asked for before")
	GameSceneLoader.request()
	GameSceneLoader.finish()
	assert_false(GameSceneLoader._requested, "nothing left loading")

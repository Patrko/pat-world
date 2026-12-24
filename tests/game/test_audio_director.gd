extends TestCase
## AudioDirector, EffectPlayer and UiSounds off the tree (task 25): which effect an event
## makes and from where, local player against others, silence after loading, campfires,
## footsteps of the walk cycle, one interface sound per frame.

const ME: int = 1
const OTHER: int = 2
const HERE: Vector2 = Vector2(168, 168)

var _state: GameState = null
var _controller: PlayerController = null
var _view: PlayerView = null
var _audio: AudioDirector = null
## Every sound played: [effect, gain, pan].
var _played: Array[Array] = []


func before_each() -> void:
	_state = MapFixture.grass_state(40, 40, 3)
	MapFixture.add_player(_state, HERE)
	var other: PlayerState = PlayerState.new(OTHER)
	other.position = HERE + Vector2(80, 0)
	_state.players[OTHER] = other
	_controller = PlayerController.new()
	_view = PlayerView.new()
	_view.controller = _controller
	_view.position = HERE
	_audio = AudioDirector.new()
	_audio.state_override = _state
	_audio.setup(_view, null, null, null)
	_audio._quiet_until = 0
	_audio.effects.played.connect(func(effect: StringName, gain: float, pan: float) -> void:
		_played.append([effect, gain, pan]))
	_audio.update(_state, 0.01)


func after_each() -> void:
	_audio.free()
	_view.free()
	_controller.free()
	MusicDeck.silence()


func _effects() -> Array:
	return _played.map(func(entry: Array) -> StringName: return entry[0])


func _expect(effect: StringName, msg: String = "") -> void:
	assert_eq(_effects(), [effect], msg)
	_played.clear()


func test_own_events_are_plain_and_others_come_from_their_place() -> void:
	_audio._on_attack_swung(ME, Vector2.RIGHT, &"", false)
	assert_eq(_played, [[SoundBank.SWING, 1.0, 0.0]])
	_played.clear()
	_audio._on_dodged(OTHER, Vector2.RIGHT)
	if assert_eq(_played.size(), 1):
		assert_eq(_played[0][0], SoundBank.DODGE)
		assert_true(float(_played[0][1]) < 1.0, "quieter 5 tiles away")
		assert_true(float(_played[0][2]) > 0.0, "from the right")


func test_what_happens_to_another_player_only_is_silent() -> void:
	_audio._on_quest_started(OTHER, &"q")
	_audio._on_quest_completed(OTHER, &"q", 1, {}, [])
	_audio._on_traded(OTHER, 1, &"wood", 1, true, 1)
	_audio._on_slept(OTHER, 2)
	_audio._on_gather_failed(OTHER, Vector2i.ZERO, "no")
	assert_eq(_effects(), [])
	_audio._on_quest_started(ME, &"q")
	_expect(SoundBank.QUEST_STARTED)
	_audio._on_traded(ME, 1, &"wood", 1, true, 1)
	_expect(SoundBank.COIN)


func test_the_local_player_is_the_controllers() -> void:
	_controller.player_id = OTHER
	var audio: AudioDirector = AudioDirector.new()
	audio.state_override = _state
	audio.setup(_view, null, null, null)
	assert_eq(audio.player_id, OTHER)
	audio.free()


func test_gathering_and_farming() -> void:
	var tile: Vector2i = Vector2i(10, 10)
	_audio._on_node_hit(ME, tile, &"oak_tree", 1, 5)
	_expect(SoundBank.CHOP)
	_audio._on_node_hit(ME, tile, &"rock", 1, 5)
	_expect(SoundBank.MINE)
	_audio._on_node_depleted(tile, &"oak_tree", &"stump")
	_expect(SoundBank.NODE_DEPLETED)
	_audio._on_tile_tilled(ME, tile)
	_expect(SoundBank.TILL)
	_audio._on_crop_watered(ME, tile, &"", 3)
	_expect(SoundBank.WATER)
	_audio._on_door_toggled(tile, true)
	_expect(SoundBank.DOOR)
	_audio._on_door_toggled(Vector2i(39, 39), true)
	assert_eq(_effects(), [], "far away")


func test_new_weapons_use_the_sounds_there_are() -> void:
	var cases: Array[Array] = [[ItemDef.STYLE_FIREBALL, SoundBank.SKILL], [ItemDef.STYLE_BOMB, SoundBank.SWING],
			[ItemDef.STYLE_BOLT, SoundBank.BOW]]
	for case: Array in cases:
		_audio._on_event(GameEvent.new(&"attack_swung", {"style": case[0]}, ME))
		_audio._on_attack_swung(ME, Vector2.RIGHT, &"", true)
		_expect(case[1], str(case[0]))
	assert_eq(_audio._style, &"", "the style is gone after its swing")
	_audio._on_command_rejected(ME, &"attack", WeaponFx.NO_CHARGE)
	_expect(SoundBank.UI_ERROR, "an empty staff")
	_audio._on_event(GameEvent.new(&"explosion", {"position": HERE, "radius": 40.0, "source": &"bomb"}, ME))
	_expect(SoundBank.NODE_DEPLETED)
	_audio._on_event(GameEvent.new(&"shadow_stepped", {"from": HERE, "position": HERE, "entity_id": 3}, ME))
	_expect(SoundBank.DODGE)
	_audio._on_event(GameEvent.new(&"projectile_removed", {"position": HERE, "entity_id": 3, "reason": "caught"}, ME))
	_expect(SoundBank.PLUCK)


func test_only_pickups_sound_like_pickups() -> void:
	_audio._on_event(GameEvent.new(&"items_gained", {"items": {"wood": 1}, "source": "harvest"}, ME))
	assert_eq(_effects(), [])
	_audio._on_event(GameEvent.new(&"items_gained", {"items": {"wood": 1}, "source": "pickup"}, ME))
	_expect(SoundBank.PICKUP)


func test_combat() -> void:
	var slime: EntityState = Enemies.spawn(_state, &"slime", HERE + Vector2(-60, 0))
	_audio._on_enemy_hit(ME, slime.id, 3, false, 5)
	assert_true(_played[0][2] < 0.0, "heard at the enemy, on the left")
	_expect(SoundBank.HIT)
	_audio._on_enemy_hit(ME, slime.id, 9, true, 0)
	_expect(SoundBank.CRIT)
	_audio._on_enemy_hit(ME, 999, 9, true, 0)
	assert_eq(_effects(), [], "crit again within 40 ms")
	_audio._on_player_hit(ME, 4, 60, Vector2.ZERO, false)
	_expect(SoundBank.PLAYER_HURT)
	_audio._on_player_hit(ME, 1, 59, Vector2.ZERO, true)
	_expect(SoundBank.BLOCK)
	_audio._on_player_hit(ME, 90, 0, Vector2.ZERO, false)
	_audio._on_player_fainted(ME)
	_expect(SoundBank.FAINT, "the last hit is only the faint")


func test_enemy_swings_but_shots_sound_once() -> void:
	var melee: EntityState = Enemies.spawn(_state, &"slime", HERE)
	_audio._on_enemy_attacked(melee.id, (Enemies.def_of(melee).attacks[0] as Dictionary)["id"])
	_expect(SoundBank.SWING)
	var archer: EntityState = Enemies.spawn(_state, &"frost_archer", HERE)
	var shots: int = 0
	for attack: Dictionary in Enemies.def_of(archer).attacks:
		if attack.get("kind") == EnemyDef.ATTACK_PROJECTILE:
			shots += 1
			_audio._on_enemy_attacked(archer.id, attack["id"])
	assert_true(shots > 0)
	assert_eq(_effects(), [], "projectile_spawned sounds instead")


func test_loading_is_silent_and_fires_are_found() -> void:
	for x: int in [12, 14, 20]:
		_state.world.structures[Vector2i(x, 10)] = WorldState.make_structure_entry(&"campfire")
	_audio._on_world_loaded("w")
	assert_eq(_audio.campfire_count(), 3)
	_audio._on_level_up(ME, 2, 3)
	_audio._on_structure_placed(ME, Vector2i(11, 11), &"campfire")
	assert_eq(_effects(), [], "quiet right after loading")
	assert_eq(_audio.campfire_count(), 4, "but known")
	_audio.update(_state, 0.3)
	_audio.effects.advance_loops(1.0)
	assert_true(_audio.effects.loop_gain(0) > 0.9 and _audio.effects.loop_gain(1) > 0.5, "two crackle")
	for tile: Vector2i in [Vector2i(11, 11), Vector2i(12, 10), Vector2i(14, 10)]:
		_audio._on_structure_removed(ME, tile, &"campfire")
	_audio.update(_state, 0.3)
	_audio.effects.advance_loops(1.0)
	assert_eq(_audio.effects.loop_gain(1), 0.0, "one is left")


func test_footsteps_follow_the_walk_cycle() -> void:
	_controller.previous = HERE
	_controller.predicted = HERE + Vector2(3, 0)
	_controller.facing = Vector2i.RIGHT
	var player: PlayerState = _state.players[ME]
	var steps: Array[int] = [0]
	_view.stepped.connect(func(_feet: Vector2) -> void: steps[0] += 1)
	for i: int in 60:
		_view._update(1.0 / 60.0, 0.5, player)
		_view.visual._advance(1.0 / 60.0, 1000000 + i)
	assert_true(steps[0] >= 3 and steps[0] <= 5, "about four a second (%d)" % steps[0])
	assert_eq(_effects()[0], SoundBank.STEP_GRASS)
	_played.clear()
	_state.world.floors[WorldMap.world_to_tile(Interaction.feet_center(HERE))] = &"floor"
	_audio.effects._limiter.reset()
	_audio._on_stepped(HERE)
	_expect(SoundBank.STEP_WOOD)


func test_music_follows_the_state() -> void:
	assert_eq(MusicDeck.current(), SoundBank.MUSIC_DAY)
	_state.clock.tick_in_day = ClockState.ticks_at(ClockState.DUSK_HOUR)
	_audio.update(_state, 0.01)
	assert_eq(MusicDeck.current(), SoundBank.MUSIC_NIGHT)


# --- Interface ---

func test_one_interface_sound_per_frame() -> void:
	var ui: UiSounds = _audio.ui
	ui._open_msec = -10000
	var root: Control = Control.new()
	var back: Button = Button.new()
	back.text = "Back"
	root.add_child(back)
	ui.watch(root, true)
	ui.watch(root, true)
	ui.queue(SoundBank.UI_BACK)
	back.pressed.emit()
	ui.queue(SoundBank.UI_FOCUS)
	ui.flush()
	_expect(SoundBank.UI_BACK, "pressing Back, the screen change and the new focus")
	ui.flush()
	assert_eq(_effects(), [], "nothing left over")
	ui.queue(SoundBank.UI_FOCUS)
	ui.flush()
	assert_eq(_effects(), [], "focus right after another sound")
	ui._last_msec = -10000
	ui.queue(SoundBank.UI_FOCUS)
	ui.flush()
	_expect(SoundBank.UI_FOCUS)
	ui.say(SoundRules.HANDLED)
	back.pressed.emit()
	ui.flush()
	assert_eq(_effects(), [], "the craft button leaves it to the craft event")
	root.free()


func test_rejected_panel_commands() -> void:
	_audio._on_command_rejected(ME, &"move", "blocked")
	assert_eq(_effects(), [], "world commands that fail are not announced")

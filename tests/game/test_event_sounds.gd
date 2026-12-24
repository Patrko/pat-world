extends TestCase
## The sounds of version 2.0 (task 42, SPEC 11.3 to 11.8): every event of the simulation has a
## sound or a reason for having none, private events stay private, far ones are silent, loops
## follow their things and stop with them, and a swarm does not drown out what matters.

const AudioCheck := preload("res://tools/audio/audio_check.gd")
const ME: int = 1
const OTHER: int = 2
const HERE: Vector2 = Vector2(328, 328)
const TILE: Vector2i = Vector2i(21, 20)
const FAR_TILE: Vector2i = Vector2i(2, 2)
const FAR: Vector2 = Vector2(40, 40)

## Events AudioDirector and SoundRules have sounded since version 1.
const OLDER: Array[StringName] = [
	&"items_gained", &"command_rejected", &"node_hit", &"node_depleted", &"gather_failed", &"item_used", &"item_crafted",
	&"structure_placed", &"structure_removed", &"door_toggled", &"chest_opened", &"tile_tilled", &"crop_planted", &"crop_watered",
	&"can_refilled", &"crop_harvested", &"skill_used", &"dodged", &"player_hit", &"player_fainted", &"enemy_hit", &"enemy_killed",
	&"enemy_attacked", &"boss_defeated", &"level_up", &"quest_started", &"quest_completed", &"traded", &"slept",
]
## Events that make no sound, and why.
const SILENT: Dictionary[StringName, String] = {
	&"animal_despawned": "it was far away or its own event said it",
	&"animal_grew_up": "nobody has to know at once",
	&"animal_product_ready": "a chorus every morning; a bubble shows it",
	&"animal_spawned": "far away",
	&"block_changed": "the hit on the shield sounds",
	&"blood_moon_ended": "blood_moon_survived for those who lived, and the music",
	&"blood_moon_started": "blood_moon_coming said it, the music changes",
	&"container_changed": "the click sounds",
	&"crop_grew": "quiet growth",
	&"day_started": "the music and the birds",
	&"dialogue_closed": "the panel sounds",
	&"dialogue_node": "the letters blip",
	&"dialogue_opened": "the panel sounds",
	&"difficulty_changed": "the button sounds",
	&"effect_ended": "relief is quiet",
	&"enemy_spawned": "far away; the horn calls the waves",
	&"equipment_changed": "the click sounds",
	&"ground_ignited": "what lit it sounds",
	&"hotbar_changed": "too often",
	&"inventory_changed": "too often",
	&"job_progress": "too often",
	&"lightning_struck": "the staff's swing is the lightning",
	&"meteor_rock_left": "the impact sounds",
	&"node_regrown": "quiet growth",
	&"npc_came_out": "far away or seen",
	&"npc_emote": "the gift, bark or knock behind it sounds",
	&"npc_found": "its quest sounds",
	&"npc_went_inside": "nothing to react to",
	&"pet_teleported": "it only catches up",
	&"phase_changed": "music and ambience change",
	&"player_renamed": "nothing to hear",
	&"player_respawned": "the screen fades in",
	&"position_corrected": "nothing happened",
	&"quest_progress": "too often",
	&"quest_tracked": "the button sounds",
	&"rain_watered": "the rain sounds",
	&"shop_closed": "the panel sounds",
	&"shop_opened": "the panel sounds",
	&"skill_assigned": "the button sounds",
	&"skill_ended": "the loop ends",
	&"skill_struck": "the swing or the explosion sounds",
	&"skill_unlocked": "the button sounds",
	&"sleeping_changed": "the screen shows it",
	&"soil_reverted": "far away or overnight",
	&"starving_started": "being hurt sounds",
	&"stat_spent": "the button sounds",
	&"trader_arrived": "the toast shows it",
	&"trader_left": "nothing to react to",
	&"tree_split": "thunder and the falling tree sound",
	&"weather_changed": "the ambience changes",
	&"xp_gained": "too often",
}

var _state: GameState = null
var _controller: PlayerController = null
var _view: PlayerView = null
var _audio: AudioDirector = null
var _loud: Dictionary[String, float] = {}
## Every sound played: [effect, gain, pan].
var _played: Array[Array] = []


func before_each() -> void:
	_state = MapFixture.grass_state(80, 80, 3)
	MapFixture.add_player(_state, HERE)
	var other: PlayerState = PlayerState.new(OTHER)
	other.position = FAR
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


func _fresh() -> void:
	_played.clear()
	_audio.effects._limiter.reset()
	_audio.effects._duck_until = 0


## Sends the event as GameServer does; returns what sounds within `seconds`.
func _hear(type: StringName, data: Dictionary, id: int = 0, seconds: float = 0.0) -> Array:
	_fresh()
	_audio.events._call = 1000.0
	_audio.events.on_event(GameEvent.new(type, data, id))
	if seconds > 0.0:
		_audio.update(_state, seconds)
	return _effects()


func _animal(kind: StringName, at: Vector2 = HERE + Vector2(20, 0)) -> EntityState:
	return Animals.spawn(_state, kind, at)


# --- The table ---

func test_every_event_has_a_sound_or_a_reason() -> void:
	var types: Dictionary[StringName, bool] = {}
	var pattern: RegEx = RegEx.create_from_string("(?:GameEvent\\.new|_event)\\(\\s*&\"([a-z_]+)\"")
	for path: String in _scripts("res://src/core"):
		for hit: RegExMatch in pattern.search_all(FileAccess.get_file_as_string(path)):
			types[StringName(hit.get_string(1))] = true
	assert_true(types.size() >= 130, "%d types found" % types.size())
	for type: StringName in types:
		var places: int = 0
		for table: Dictionary in [EventRules.PRIVATE, EventRules.DONE_AT_TILE, EventRules.AT_TILE, EventRules.AT_POSITION,
				EventRules.AT_ENTITY, EventRules.FOR_ALL, SILENT]:
			places += 1 if table.has(type) else 0
		places += 1 if EventRules.SPECIAL.has(type) else 0
		places += 1 if OLDER.has(type) else 0
		assert_eq(places, 1, "%s: decided once" % type)


func _scripts(folder: String) -> Array[String]:
	var out: Array[String] = []
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			out.append(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(folder):
		out.append_array(_scripts(folder.path_join(sub)))
	return out


func test_the_tables_play_their_sound() -> void:
	for type: StringName in EventRules.PRIVATE:
		assert_eq(_hear(type, {}, ME), [EventRules.PRIVATE[type]], String(type))
		assert_eq(_hear(type, {}, OTHER), [], "%s of somebody else" % type)
	for type: StringName in EventRules.DONE_AT_TILE:
		assert_eq(_hear(type, {"tile": TILE}, ME), [EventRules.DONE_AT_TILE[type]], String(type))
		assert_eq(_played[0][2], 0.0, "%s: one's own is in the middle" % type)
		assert_eq(_hear(type, {"tile": TILE}, OTHER), [EventRules.DONE_AT_TILE[type]], "%s by a friend next to us" % type)
		assert_true(float(_played[0][2]) > 0.0, "%s: from its place" % type)
		assert_eq(_hear(type, {"tile": FAR_TILE}, OTHER), [], "%s far away" % type)
	for type: StringName in EventRules.AT_TILE:
		assert_eq(_hear(type, {"tile": TILE}), [EventRules.AT_TILE[type]], String(type))
		assert_eq(_hear(type, {"tile": Vector2i(79, 79)}), [], "%s far away" % type)
	for type: StringName in EventRules.AT_POSITION:
		assert_eq(_hear(type, {"position": HERE}), [EventRules.AT_POSITION[type]], String(type))
		assert_eq(_hear(type, {"position": FAR}), [], "%s far away" % type)
	var cow: EntityState = _animal(&"cow")
	var gone: EntityState = _animal(&"cow", FAR)
	for type: StringName in EventRules.AT_ENTITY:
		assert_eq(_hear(type, {"entity_id": cow.id}, ME), [EventRules.AT_ENTITY[type]], String(type))
		assert_eq(_hear(type, {"entity_id": gone.id}, ME), [], "%s far away" % type)
	for type: StringName in EventRules.FOR_ALL:
		assert_eq(_hear(type, {}), [EventRules.FOR_ALL[type]], String(type))


# --- Animals ---

func test_every_animal_has_a_voice() -> void:
	for id: StringName in ContentDB.animal_ids():
		for hurt: bool in [false, true]:
			var voice: StringName = SoundBank.animal_voice(id, hurt)
			assert_true(SoundBank.EFFECTS.has(voice), "%s (%s)" % [id, voice])
	assert_eq(SoundBank.animal_voice(&"cheese", false), &"")


func test_animals_cry_and_call() -> void:
	var sheep: EntityState = _animal(&"sheep")
	assert_eq(_hear(&"animal_hit", {"entity_id": sheep.id}, ME), [SoundBank.HIT, &"hurt_sheep"])
	assert_eq(_hear(&"animal_hit", {"entity_id": sheep.id, "effect": &"burning"}, ME), [], "not at every flame")
	assert_eq(_hear(&"animal_collected", {"entity_id": sheep.id, "item": &"wool"}, ME), [SoundBank.SHEAR])
	assert_eq(_hear(&"animal_killed", {"entity_id": 99, "def_id": &"pig", "position": HERE}, ME), [&"hurt_pig"])
	assert_eq(_hear(&"animal_petted", {"entity_id": sheep.id}, ME, 0.8), [SoundBank.ANIMAL_HEARTS, &"voice_sheep", &"voice_sheep"].slice(0, 2))


func test_animals_call_now_and_then_never_in_a_chorus() -> void:
	for i: int in 20:
		_animal(&"cow", HERE + Vector2(i * 4, 0))
	var calls: int = 0
	for i: int in 600: # a minute among 20 cows
		_fresh()
		_audio.events.update(_state, HERE, 0.1)
		calls += _played.size()
		for call: Array in _played:
			assert_true(float(call[1]) <= EventSounds.CALL_GAIN, "quiet")
	assert_true(calls >= 2 and calls <= 7, "%d calls" % calls)


func test_feet_hooves_and_giants() -> void:
	var player: PlayerState = _state.players[ME]
	_fresh()
	_audio._on_stepped(HERE)
	assert_eq(_effects(), [SoundBank.STEP_GRASS])
	_fresh()
	player.buffs[&"giant"] = 100
	_audio._on_stepped(HERE)
	assert_eq(_effects(), [SoundBank.GIANT_STEP])
	_fresh()
	player.mount = 7
	_audio._on_stepped(HERE)
	assert_eq(_effects(), [SoundBank.HOOF])


# --- Fishing, building ---

func test_fishing_from_cast_to_catch() -> void:
	assert_eq(_hear(&"fishing_started", {"tile": TILE}, ME, 0.4), [SoundBank.FISH_CAST, SoundBank.FISH_PLOP])
	assert_eq(_hear(&"fishing_ended", {"tile": TILE, "reason": "pulled_in"}, ME), [SoundBank.FISH_REEL])
	assert_eq(_hear(&"fishing_ended", {"tile": TILE, "reason": "moved"}, ME), [])


func test_buildings_sound_like_their_material() -> void:
	for id: StringName in ContentDB.get_default().structures:
		var def: StructureDef = ContentDB.structure(id)
		for effect: StringName in [EventRules.place_effect(def), EventRules.damage_effect(def), EventRules.break_effect(def),
				EventRules.door_effect(def)]:
			assert_true(SoundBank.EFFECTS.has(effect), "%s: %s" % [id, effect])
	assert_eq(EventRules.place_effect(ContentDB.structure(&"stone_wall")), SoundBank.PLACE_STONE)
	assert_eq(EventRules.place_effect(ContentDB.structure(&"iron_door")), SoundBank.PLACE_METAL)
	for cloth: StringName in EventRules._CLOTH:
		assert_not_null(ContentDB.structure(cloth), String(cloth))
	assert_eq(EventRules.door_effect(ContentDB.structure(&"fence_gate")), SoundBank.GATE)
	assert_eq(EventRules.door_effect(ContentDB.structure(&"iron_door")), SoundBank.HEAVY_DOOR)
	var data: Dictionary = {"tile": TILE, "id": &"stone_wall", "hp_left": 5}
	assert_eq(_hear(&"structure_damaged", data), [SoundBank.DAMAGE_STONE])
	data["hp_left"] = 0
	assert_eq(_hear(&"structure_damaged", data), [], "it breaks")
	assert_eq(_hear(&"structure_destroyed", data), [SoundBank.BREAK_STONE])
	_fresh()
	_audio._on_structure_removed(0, TILE, &"stone_wall")
	assert_eq(_effects(), [], "destroyed is not taken away")
	assert_eq(_hear(&"turret_fired", {"tile": TILE, "id": &"cannon"}), [SoundBank.CANNON])
	assert_eq(_hear(&"turret_fired", {"tile": TILE, "id": &"ballista"}), [SoundBank.BALLISTA])


# --- Fights ---

func test_weapons() -> void:
	for style: StringName in ItemDef.ATTACK_STYLES:
		assert_eq(_hear(&"attack_swung", {"style": style, "ranged": false}, ME), [EventRules.swing_effect(style, false)], String(style))
	assert_eq(_hear(&"attack_swung", {"style": &"", "ranged": true}, ME), [SoundBank.BOW])
	assert_eq(_hear(&"grapple_used", {"to": HERE, "from": HERE}, ME, 0.2), [SoundBank.GRAPPLE_PULL])
	assert_eq(_hear(&"explosion", {"position": HERE, "source": &"cannon"}), [SoundBank.EXPLOSION])
	assert_eq(_hear(&"explosion", {"position": HERE, "source": &"fireball"}), [SoundBank.FIRE_BURST])
	assert_eq(_hear(&"explosion", {"position": HERE, "source": &"shower"}), [SoundBank.METEOR_HIT])
	assert_eq(_hear(&"shadow_stepped", {"position": HERE}, ME), [SoundBank.SHADOW_STEP])
	assert_eq(_hear(&"projectile_removed", {"position": HERE, "reason": "caught"}, ME), [SoundBank.BOOMERANG_CATCH])
	assert_eq(_hear(&"projectile_removed", {"position": HERE, "reason": "range"}, ME), [])


func test_staffs_run_dry_and_get_a_new_crystal() -> void:
	var staff: ItemDef = ContentDB.item(&"fire_staff")
	assert_eq(_hear(&"charges_changed", {"item": staff.id, "loaded": staff.charge_shots - 1}, ME, 0.3), [SoundBank.STAFF_RELOAD])
	assert_eq(_hear(&"charges_changed", {"item": staff.id, "loaded": staff.charge_shots - 2}, ME, 0.3), [])
	assert_eq(_hear(&"charges_changed", {"item": staff.id, "loaded": staff.charge_shots - 1}, OTHER, 0.3), [])
	_fresh()
	_audio._on_command_rejected(ME, &"attack", WeaponFx.NO_CHARGE)
	assert_eq(_effects(), [SoundBank.NO_CHARGE])
	_fresh()
	_audio._on_command_rejected(ME, &"attack", "cooldown")
	assert_eq(_effects(), [])


func test_falling_things_land_on_time() -> void:
	assert_eq(_hear(&"skill_marked", {"position": HERE, "ticks": 30}, ME, 0.4), [], "too early")
	_audio.update(_state, 0.2)
	assert_eq(_effects(), [SoundBank.METEOR_FALL], "one second before it lands")
	assert_eq(_hear(&"danger_area", {"entity_id": 0, "attack_id": Strikes.LIGHTNING, "position": HERE, "ticks": 20}),
			[SoundBank.STRIKE_WARNING])


func test_thunder_comes_after_the_flash() -> void:
	assert_eq(_hear(&"strike_landed", {"kind": Strikes.LIGHTNING, "position": HERE}), [])
	_audio.update(_state, 0.1)
	assert_eq(_effects(), [SoundBank.THUNDER_NEAR])
	assert_eq(_hear(&"strike_landed", {"kind": Strikes.LIGHTNING, "position": FAR}, 0, 0.5), [], "still on its way")
	_audio.update(_state, 1.0)
	assert_eq(_effects(), [SoundBank.THUNDER_FAR])
	assert_true(float(_played[0][1]) < 0.7, "and softer")


func test_status_effects_once() -> void:
	assert_eq(_hear(&"effect_started", {"effect": &"burning", "entity_id": 0}, ME), [SoundBank.CATCH_FIRE])
	assert_eq(_hear(&"effect_started", {"effect": &"wet", "entity_id": 0}, ME), [])
	_fresh()
	_audio._on_event(GameEvent.new(&"enemy_hit", {"effect": &"burning"}, ME))
	_audio._on_enemy_hit(ME, 0, 1, false, 5)
	assert_eq(_effects(), [], "burning on is silent")
	_audio._on_event(GameEvent.new(&"player_hit", {"effect": &"burning"}, ME))
	_audio._on_player_hit(ME, 1, 50, HERE, false)
	assert_eq(_played, [[SoundBank.PLAYER_HURT, AudioDirector.LASTING_GAIN, 0.0]])


func test_potions_and_stations() -> void:
	assert_eq(EventRules.use_effect(ContentDB.item(&"health_potion")), SoundBank.DRINK)
	assert_eq(EventRules.use_effect(ContentDB.item(&"berries")), SoundBank.EAT)
	var stations: Dictionary[StringName, bool] = {}
	for id: StringName in ContentDB.recipe_ids():
		stations[EventRules.craft_effect(ContentDB.recipe(id))] = true
	for effect: StringName in [SoundBank.CRAFT, SoundBank.CRAFT_FURNACE, SoundBank.CRAFT_FIRE, SoundBank.CRAFT_CAULDRON]:
		assert_true(stations.has(effect), "a recipe makes %s" % effect)


# --- World events ---

func test_the_horn_comes_from_the_wave() -> void:
	assert_eq(_hear(&"blood_moon_wave", {"direction": Vector2.LEFT}), [SoundBank.HORN])
	assert_true(float(_played[0][2]) < -0.3, "from the left")
	assert_eq(_played[0][1], 1.0, "loud however far")
	_hear(&"blood_moon_wave", {"direction": Vector2.UP})
	assert_almost_eq(float(_played[0][2]), 0.0, 0.001)


func test_enemies_that_vanish_are_heard_where_they_were() -> void:
	var slime: EntityState = Enemies.spawn(_state, &"slime", HERE + Vector2(40, 0))
	_audio.update(_state, 0.3)
	_state.entities.erase(slime.id)
	assert_eq(_hear(&"enemy_despawned", {"entity_id": slime.id, "reason": BloodMoon.DESPAWN_SMOKE}), [SoundBank.SMOKE])
	assert_true(float(_played[0][2]) > 0.0)
	assert_eq(_hear(&"enemy_despawned", {"entity_id": slime.id, "reason": Elites.DESPAWN_ESCAPED}), [SoundBank.GOLDEN_AWAY])
	assert_eq(_hear(&"enemy_despawned", {"entity_id": slime.id, "reason": "far"}), [])
	assert_eq(_hear(&"enemy_despawned", {"entity_id": 999, "reason": BloodMoon.DESPAWN_SMOKE}), [], "never seen")


func test_kill_streaks_climb() -> void:
	var before: float = 0.0
	for kills: int in range(2, 9):
		assert_true(EventRules.streak_pitch(kills) > before, "%d kills" % kills)
		before = EventRules.streak_pitch(kills)
	assert_true(before <= 2.3, "never shrill")
	assert_eq(_hear(&"kill_streak", {"kills": 3}, ME), [SoundBank.STREAK])
	assert_eq(_hear(&"kill_streak", {"kills": 3}, OTHER), [])
	assert_eq(_hear(&"kill_streak_ended", {"kills": 5}, ME), [SoundBank.STREAK_END])
	assert_eq(_hear(&"kill_streak_ended", {"kills": 1}, ME), [], "that was none")


# --- People ---

func test_people_and_friends() -> void:
	assert_eq(_hear(&"gift_given", {"taste": Friendship.TASTE_LIKED}, ME), [SoundBank.GIFT_LIKED])
	assert_eq(_hear(&"gift_given", {"taste": Friendship.TASTE_DISLIKED}, ME), [SoundBank.GIFT_DISLIKED])
	assert_eq(_hear(&"gift_given", {"taste": Friendship.TASTE_LIKED}, OTHER), [])
	assert_eq(_hear(&"friendship_changed", {"hearts": 2, "hearts_before": 1}, ME, 1.0), [SoundBank.HEART_GAINED])
	assert_eq(_hear(&"friendship_changed", {"hearts": 1, "hearts_before": 1}, ME, 1.0), [])
	assert_eq(_hear(&"pinged", {"tile": FAR_TILE}, OTHER), [SoundBank.PING], "heard by everybody")
	assert_true(float(_played[0][1]) >= EventSounds.PING_LEAST_GAIN)
	assert_eq(_hear(&"player_joined", {}, OTHER), [SoundBank.FRIEND_JOINED])
	assert_eq(_hear(&"player_joined", {}, ME), [])
	assert_eq(_hear(&"player_left", {}, OTHER), [SoundBank.FRIEND_LEFT])


func test_a_new_hint_sounds_once() -> void:
	_audio.hints = HintGuide.new()
	_fresh()
	_audio.hints.shown = &"move"
	_audio.update(_state, 0.01)
	_audio.update(_state, 0.01)
	assert_eq(_effects(), [SoundBank.HINT])
	_audio.hints.shown = &""
	_audio.update(_state, 0.01)
	assert_eq(_effects(), [SoundBank.HINT])


# --- What goes on ---

func _projectile(style: StringName) -> EntityState:
	var thrown: EntityState = EntityState.new()
	thrown.id = _state.next_entity_id
	_state.next_entity_id += 1
	thrown.kind = EntityState.KIND_PROJECTILE
	thrown.position = HERE
	thrown.velocity = Vector2(100, 0)
	thrown.data[ThrownWeapons.KEY_STYLE] = String(style)
	_state.entities[thrown.id] = thrown
	return thrown


func test_the_boomerang_hums_until_it_is_caught() -> void:
	var thrown: EntityState = _projectile(ItemDef.STYLE_BOOMERANG)
	assert_eq(_hear(&"projectile_spawned", {"entity_id": thrown.id, "style": ItemDef.STYLE_BOOMERANG,
			"team": ProjectileSystem.TEAM_PLAYER, "position": HERE}, ME, 0.01), [], "the throw sounded with the swing")
	_audio.effects.advance_loops(1.0)
	assert_true(_audio.effects.loop_gain(EventSounds.LOOP_BOOMERANG) > 0.9)
	_state.entities.erase(thrown.id)
	_audio.update(_state, 0.01)
	_audio.effects.advance_loops(0.2)
	assert_eq(_audio.effects.loop_gain(EventSounds.LOOP_BOOMERANG), 0.0)


func test_a_bomb_lands_and_hisses_also_after_loading() -> void:
	var bomb: EntityState = _projectile(ItemDef.STYLE_BOMB)
	_hear(&"projectile_spawned", {"entity_id": bomb.id, "style": ItemDef.STYLE_BOMB, "team": ProjectileSystem.TEAM_PLAYER,
			"position": HERE}, ME, 0.01)
	assert_eq(_effects(), [])
	bomb.velocity = Vector2.ZERO
	_audio.update(_state, 0.01)
	_audio.update(_state, 0.01)
	assert_eq(_effects(), [SoundBank.BOMB_LAND])
	_audio.begin()
	_audio._quiet_until = 0
	_fresh()
	_audio.update(_state, 0.01)
	_audio.effects.advance_loops(1.0)
	assert_true(_audio.effects.loop_gain(EventSounds.LOOP_FUSE) > 0.9, "found again")
	assert_eq(_effects(), [], "but it does not land again")


func test_places_sound_and_everything_stops_with_the_world() -> void:
	_state.world.map.nodes[TILE] = NodeTypes.SULFUR_VENT
	_audio.begin()
	_audio.update(_state, 2.0)
	_audio.effects.advance_loops(1.0)
	assert_true(_audio.effects.loop_gain(EventSounds.LOOP_VENT) > 0.5)
	assert_eq(_audio.effects.loop_gain(EventSounds.LOOP_LAVA), 0.0)
	assert_true(_audio.ambience.gain(SoundBank.BIRDS) > 0.5, "birds over the grass")
	_audio.begin()
	for slot: int in EffectPlayer.LOOPS:
		assert_eq(_audio.effects.loop_gain(slot), 0.0, "another world: loop %d" % slot)
	for bed: StringName in SoundBank.BEDS:
		assert_eq(_audio.ambience.gain(bed), 0.0, "another world: %s" % bed)


func test_whirlwind_stops_with_the_skill() -> void:
	var player: PlayerState = _state.players[ME]
	for id: StringName in ContentDB.get_default().skills:
		if ContentDB.skill(id).shape == SkillDef.SHAPE_WHIRL:
			player.skill_ticks[id] = 20
	assert_true(SkillSystem.is_whirling(player))
	_audio.update(_state, 0.3)
	_audio.effects.advance_loops(1.0)
	assert_true(_audio.effects.loop_gain(EventSounds.LOOP_WHIRL) > 0.9)
	player.skill_ticks.clear() # also what fainting does
	_audio.update(_state, 0.01)
	_audio.effects.advance_loops(0.2)
	assert_eq(_audio.effects.loop_gain(EventSounds.LOOP_WHIRL), 0.0)


func test_loading_in_a_blood_moon_plays_its_music() -> void:
	_state.clock.tick_in_day = ClockState.ticks_at(ClockState.DUSK_HOUR)
	_state.world.events.moon_active = true
	_audio.begin()
	_audio.update(_state, 0.01)
	assert_eq(MusicDeck.current(), SoundBank.MUSIC_BLOOD_MOON)
	_state.world.events.moon_active = false
	_audio.update(_state, 0.01)
	assert_eq(MusicDeck.current(), SoundBank.MUSIC_NIGHT)


func test_the_dragon() -> void:
	var dragon: EntityState = Enemies.spawn(_state, &"dragon", HERE + Vector2(60, 0))
	assert_eq(_hear(&"enemy_windup", {"entity_id": dragon.id, "attack_id": &"claw"}), [SoundBank.DRAGON_GROWL])
	assert_eq(_hear(&"enemy_state_changed", {"entity_id": dragon.id, "state": DragonSystem.STATE_TAKEOFF}), [SoundBank.DRAGON_TAKEOFF])
	_fresh()
	_audio._on_enemy_attacked(dragon.id, &"breath")
	assert_eq(_effects(), [SoundBank.DRAGON_BREATH])
	_fresh()
	_audio._on_boss_defeated(EventRules.DRAGON)
	assert_eq(_effects(), [SoundBank.DRAGON_DEATH])
	var bar: BossBar = BossBar.new()
	bar.boss_id = dragon.id
	_audio.boss_bar = bar
	_audio._boss_shown = true
	assert_eq(_audio._boss_id(), EventRules.DRAGON)
	_audio.boss_bar = null
	_audio._boss_shown = false
	bar.free()


func test_own_attack_sounds_of_the_wastes_exist() -> void:
	for key: String in EventRules._ATTACKS:
		var def: EnemyDef = ContentDB.enemy(StringName(key.get_slice("/", 0)))
		assert_true(def.attacks.any(func(attack: Dictionary) -> bool: return EnemyDef.attack_id(attack) == key.get_slice("/", 1)), key)


# --- Swarms ---

## 40 enemies, 3 cannons and rain for 4 seconds: the power of what sounds at once, added up as
## noises add up, against the sounds that must come through. The limiter counts in real
## milliseconds, so its clock is simulated here.
func test_a_swarm_does_not_drown_what_matters() -> void:
	var limiter: VoiceLimiter = VoiceLimiter.new(EffectPlayer.VOICES)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	var swarm: Array[StringName] = [SoundBank.SWING, SoundBank.HIT, SoundBank.CRIT, SoundBank.ENEMY_DEATH, SoundBank.CATCH_FIRE,
			SoundBank.DAMAGE_WOOD, SoundBank.DAMAGE_STONE, SoundBank.STUNNED, SoundBank.POISONED]
	var levels: PackedFloat32Array = PackedFloat32Array()
	var ends: PackedInt32Array = PackedInt32Array()
	levels.resize(EffectPlayer.VOICES)
	ends.resize(EffectPlayer.VOICES)
	var least: float = INF
	for now: int in range(1000, 5000, 10):
		var wanted: Array[StringName] = []
		if rng.randf() < 0.8: # 80 sounds a second want to play
			wanted.append(swarm[rng.randi_range(0, swarm.size() - 1)])
		if now % 700 < 30:
			wanted.append_array([SoundBank.CANNON, SoundBank.EXPLOSION])
		for effect: StringName in wanted:
			var stream: AudioStream = SoundBank.effect(effect)[0]
			var crowd: Vector2i = SoundBank.CROWDED.get(effect, Vector2i(VoiceLimiter.MAX_COPIES, VoiceLimiter.MIN_GAP_MSEC))
			var busy: int = limiter.busy(now)
			var length: int = ceili(stream.get_length() * 1000.0)
			var voice: int = limiter.claim(effect, now, length, EffectPlayer.rank_of(effect), crowd.x, crowd.y)
			if voice >= 0:
				levels[voice] = _loudness(stream) * EffectPlayer.crowd_gain(busy)
				ends[voice] = now + length
		if now % 500 == 0:
			var power: float = pow(_loudness(SoundBank.bed(SoundBank.RAIN)) * AmbiencePlayer.DUCK, 2.0)
			for i: int in EffectPlayer.VOICES:
				if ends[i] > now:
					power += pow(levels[i] * EffectPlayer.DUCK, 2.0)
			for effect: StringName in [SoundBank.FISH_BITE, SoundBank.HORN, SoundBank.PLAYER_HURT]:
				assert_eq(EffectPlayer.rank_of(effect), VoiceLimiter.IMPORTANT, String(effect))
				var over: float = linear_to_db(_loudness(SoundBank.effect(effect)[0]) / sqrt(power))
				least = minf(least, over)
				assert_true(over > 0.0, "%s at %d ms: %.1f dB against the swarm" % [effect, now, over])
			# As if one began now, and stopped again at once so that the swarm goes on.
			var probe: int = limiter.claim(StringName("probe%d" % now), now, 1, VoiceLimiter.IMPORTANT)
			assert_true(probe >= 0, "an important sound always gets a voice")
	print("    important sounds are at least %.1f dB over the swarm" % least)


## RMS of the loudest 50 ms of the file behind `stream`.
func _loudness(stream: AudioStream) -> float:
	var path: String = stream.resource_path
	if not _loud.has(path):
		_loud[path] = AudioCheck.measure(path, path.trim_prefix("res://assets/audio/")).loudness
	return _loud[path]


## The same through the real player: important sounds are full, the rest gives way.
func test_important_sounds_push_the_others_back() -> void:
	_fresh()
	_audio.effects.play(SoundBank.HORN)
	assert_true(_audio.effects.is_ducking())
	_audio.effects.play(SoundBank.HIT)
	assert_eq(_played[0][1], 1.0)
	assert_almost_eq(float(_played[1][1]), EffectPlayer.DUCK, 0.001)
	assert_true(EffectPlayer.crowd_gain(16) < 0.6)
	assert_eq(EffectPlayer.crowd_gain(3), 1.0)

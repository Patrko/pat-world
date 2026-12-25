class_name SoundBank
extends RefCounted
## The generated sounds (tools/gen_audio.gd, assets/audio/) by name: effect ids with
## their files, music track ids, the audio bus names, and the loaded streams. Streams load
## in the background (preload_all()) or on first use, and stay loaded (all effects together
## are about 4 MB, a music track about 0.4 MB QOA, the ambience beds 0.6 MB QOA). Levels
## between sounds are baked into the files, so there is no gain table here. Static only.

const BUS_MASTER: StringName = &"Master"
const BUS_MUSIC: StringName = &"Music"
const BUS_SFX: StringName = &"SFX"
## The looping sounds of a place (campfires; wind, waves, rain), with their own volume in
## the settings.
const BUS_AMBIENCE: StringName = &"Ambience"
## Leads into Ambience, with a low-pass for when the player is inside (AmbiencePlayer).
const BUS_OUTDOORS: StringName = &"Outdoors"

const MUSIC_MENU: StringName = &"menu"
const MUSIC_DAY: StringName = &"day"
const MUSIC_NIGHT: StringName = &"night"
const MUSIC_SNOW: StringName = &"snow"
const MUSIC_BOSS: StringName = &"boss"
const MUSIC_EMBER: StringName = &"ember"
const MUSIC_DRAGON: StringName = &"dragon"
const MUSIC_BLOOD_MOON: StringName = &"blood_moon"
const TRACKS: Array[StringName] = [
	MUSIC_MENU, MUSIC_DAY, MUSIC_NIGHT, MUSIC_SNOW, MUSIC_BOSS, MUSIC_EMBER, MUSIC_DRAGON, MUSIC_BLOOD_MOON,
]

const STEP_GRASS: StringName = &"step_grass"
const STEP_SAND: StringName = &"step_sand"
const STEP_STONE: StringName = &"step_stone"
const STEP_SNOW: StringName = &"step_snow"
const STEP_WOOD: StringName = &"step_wood"
const CHOP: StringName = &"chop"
const MINE: StringName = &"mine"
const PLUCK: StringName = &"pluck"
const NODE_DEPLETED: StringName = &"node_depleted"
const PICKUP: StringName = &"pickup"
const INVENTORY_MOVE: StringName = &"inventory_move"
const UI_FOCUS: StringName = &"ui_focus"
const UI_CONFIRM: StringName = &"ui_confirm"
const UI_BACK: StringName = &"ui_back"
const UI_ERROR: StringName = &"ui_error"
const CRAFT: StringName = &"craft"
const EAT: StringName = &"eat"
const PLACE: StringName = &"place"
const REMOVE: StringName = &"remove"
const DOOR: StringName = &"door"
const CHEST: StringName = &"chest"
const TILL: StringName = &"till"
const PLANT: StringName = &"plant"
const WATER: StringName = &"water"
const HARVEST: StringName = &"harvest"
const SWING: StringName = &"swing"
const BOW: StringName = &"bow"
const HIT: StringName = &"hit"
const CRIT: StringName = &"crit"
const PLAYER_HURT: StringName = &"player_hurt"
const BLOCK: StringName = &"block"
const DODGE: StringName = &"dodge"
const SKILL: StringName = &"skill"
const ENEMY_DEATH: StringName = &"enemy_death"
const FAINT: StringName = &"faint"
const LEVEL_UP: StringName = &"level_up"
const QUEST_STARTED: StringName = &"quest_started"
const QUEST_COMPLETE: StringName = &"quest_complete"
const COIN: StringName = &"coin"
const DIALOGUE_BLIP: StringName = &"dialogue_blip"
const SLEEP: StringName = &"sleep"
const BOSS_ROAR: StringName = &"boss_roar"
## Loops; played by EffectPlayer.set_loop(), not play().
const CAMPFIRE: StringName = &"campfire"

# --- Version 2.0 (task 42) ---

## Animals and pets (SPEC 11.3): voice_<animal> and hurt_<animal> are in VOICED.
const ANIMAL_EAT: StringName = &"animal_eat"
const ANIMAL_HEARTS: StringName = &"animal_hearts"
const EGG_HATCH: StringName = &"egg_hatch"
const PET_CALL: StringName = &"pet_call"
const MOUNT: StringName = &"mount"
const DISMOUNT: StringName = &"dismount"
const HOOF: StringName = &"hoof"
const MILK: StringName = &"milk"
const SHEAR: StringName = &"shear"
## Fishing, digging, trees.
const FISH_CAST: StringName = &"fish_cast"
const FISH_PLOP: StringName = &"fish_plop"
const FISH_BITE: StringName = &"fish_bite"
const FISH_REEL: StringName = &"fish_reel"
const FISH_CATCH: StringName = &"fish_catch"
const FISH_ESCAPE: StringName = &"fish_escape"
const DIG: StringName = &"dig"
const TREASURE: StringName = &"treasure"
const TREE_FALL: StringName = &"tree_fall"
const STUMP_BREAK: StringName = &"stump_break"
const SAPLING: StringName = &"sapling"
## Building (SPEC 11.5).
const PLACE_STONE: StringName = &"place_stone"
const PLACE_METAL: StringName = &"place_metal"
const PLACE_CLOTH: StringName = &"place_cloth"
const PLACE_ROOF: StringName = &"place_roof"
const DAMAGE_WOOD: StringName = &"damage_wood"
const DAMAGE_STONE: StringName = &"damage_stone"
const DAMAGE_METAL: StringName = &"damage_metal"
const BREAK_WOOD: StringName = &"break_wood"
const BREAK_STONE: StringName = &"break_stone"
const BREAK_METAL: StringName = &"break_metal"
const REPAIR: StringName = &"repair"
const GATE: StringName = &"gate"
const HEAVY_DOOR: StringName = &"heavy_door"
const CRAFT_FURNACE: StringName = &"craft_furnace"
const CRAFT_FIRE: StringName = &"craft_fire"
const CRAFT_CAULDRON: StringName = &"craft_cauldron"
const SPRINKLER: StringName = &"sprinkler"
const BEES: StringName = &"bees"
const TRAP: StringName = &"trap"
const BALLISTA: StringName = &"ballista"
const CANNON: StringName = &"cannon"
const ALARM_BELL: StringName = &"alarm_bell"
const TELEPORT: StringName = &"teleport"
## Weapons, skills, potions, status effects (SPEC 11.7).
const EXPLOSION: StringName = &"explosion"
const FIRE_BURST: StringName = &"fire_burst"
const STAFF_FIRE: StringName = &"staff_fire"
const STAFF_ICE: StringName = &"staff_ice"
const STAFF_LIGHTNING: StringName = &"staff_lightning"
const BOOMERANG_CATCH: StringName = &"boomerang_catch"
const SLAM: StringName = &"slam"
const THROW: StringName = &"throw"
const BOMB_LAND: StringName = &"bomb_land"
const BOOMERANG_TURN: StringName = &"boomerang_turn"
const STAFF_RELOAD: StringName = &"staff_reload"
const GIANT_STEP: StringName = &"giant_step"
const CROSSBOW: StringName = &"crossbow"
const GRAPPLE_SHOT: StringName = &"grapple_shot"
const GRAPPLE_PULL: StringName = &"grapple_pull"
const NO_CHARGE: StringName = &"no_charge"
const STAR_SHOT: StringName = &"star_shot"
const METEOR_FALL: StringName = &"meteor_fall"
const METEOR_HIT: StringName = &"meteor_hit"
const SHADOW_STEP: StringName = &"shadow_step"
const DRINK: StringName = &"drink"
const POTION_START: StringName = &"potion_start"
const POTION_END: StringName = &"potion_end"
const CATCH_FIRE: StringName = &"catch_fire"
const FREEZE: StringName = &"freeze"
const POISONED: StringName = &"poisoned"
const STUNNED: StringName = &"stunned"
## The Ember Wastes and the dragon (SPEC 11.6).
const FIRE_HOP: StringName = &"fire_hop"
const IMP_THROW: StringName = &"imp_throw"
const IMP_BLINK: StringName = &"imp_blink"
const SCORPION_STING: StringName = &"scorpion_sting"
const GOLEM_SMASH: StringName = &"golem_smash"
const GOLEM_QUAKE: StringName = &"golem_quake"
const WRAITH_TOUCH: StringName = &"wraith_touch"
const DRAGON_ROAR: StringName = &"dragon_roar"
const DRAGON_GROWL: StringName = &"dragon_growl"
const DRAGON_CLAW: StringName = &"dragon_claw"
const DRAGON_TAIL: StringName = &"dragon_tail"
const DRAGON_BREATH: StringName = &"dragon_breath"
const DRAGON_TAKEOFF: StringName = &"dragon_takeoff"
const DRAGON_WING: StringName = &"dragon_wing"
const DRAGON_LAND: StringName = &"dragon_land"
const DRAGON_DEATH: StringName = &"dragon_death"
const HEAT_WARNING: StringName = &"heat_warning"
## Weather, blood moon, elites, streaks.
const THUNDER_NEAR: StringName = &"thunder_near"
const THUNDER_FAR: StringName = &"thunder_far"
const STRIKE_WARNING: StringName = &"strike_warning"
const STAR_SHOWER: StringName = &"star_shower"
const BLOOD_MOON_COMING: StringName = &"blood_moon_coming"
const HORN: StringName = &"horn"
const BLOOD_MOON_SURVIVED: StringName = &"blood_moon_survived"
const SMOKE: StringName = &"smoke"
const FIRE_OUT: StringName = &"fire_out"
const FIRE_LIT: StringName = &"fire_lit"
const ELITE_NEAR: StringName = &"elite_near"
const GOLDEN_AWAY: StringName = &"golden_away"
const VAMPIRE_HEAL: StringName = &"vampire_heal"
const STREAK: StringName = &"streak"
const STREAK_END: StringName = &"streak_end"
## People, friends, messages.
const BUBBLE: StringName = &"bubble"
const KNOCK: StringName = &"knock"
const GIFT_LIKED: StringName = &"gift_liked"
const GIFT_OKAY: StringName = &"gift_okay"
const GIFT_DISLIKED: StringName = &"gift_disliked"
const HEART_GAINED: StringName = &"heart_gained"
const JOB_TAKEN: StringName = &"job_taken"
const JOB_READY: StringName = &"job_ready"
const JOB_DONE: StringName = &"job_done"
const PING: StringName = &"ping"
const HINT: StringName = &"hint"
const UPDATE_OFFERED: StringName = &"update_offered"
const FRIEND_JOINED: StringName = &"friend_joined"
const FRIEND_LEFT: StringName = &"friend_left"
## Animals with a voice of their own.
const VOICED: Array[StringName] = [
	&"chicken", &"pig", &"cow", &"sheep", &"rabbit", &"deer", &"penguin", &"horse", &"wolf", &"baby_dragon",
]
## Loops that follow a thing, on the effects bus.
const BOOMERANG: StringName = &"boomerang"
const BOMB_FUSE: StringName = &"bomb_fuse"
const WHIRLWIND: StringName = &"whirlwind"
## Loops of a spot on the map, on the ambience bus like the campfire.
const LAVA: StringName = &"lava"
const VENT: StringName = &"vent"
const LOOPING: Array[StringName] = [CAMPFIRE, BOOMERANG, BOMB_FUSE, WHIRLWIND, LAVA, VENT]
## Ambience beds without a place (AmbiencePlayer).
const RAIN: StringName = &"rain"
const STORM: StringName = &"storm"
const SNOW_WIND: StringName = &"snow_wind"
const BIRDS: StringName = &"birds"
const INSECTS: StringName = &"insects"
const EMBERS: StringName = &"embers"
const BEDS: Array[StringName] = [RAIN, STORM, SNOW_WIND, BIRDS, INSECTS, EMBERS]

const EFFECTS: Array[StringName] = [
	STEP_GRASS, STEP_SAND, STEP_STONE, STEP_SNOW, STEP_WOOD, CHOP, MINE, PLUCK, NODE_DEPLETED, PICKUP,
	INVENTORY_MOVE, UI_FOCUS, UI_CONFIRM, UI_BACK, UI_ERROR, CRAFT, EAT, PLACE, REMOVE, DOOR, CHEST, TILL, PLANT,
	WATER, HARVEST, SWING, BOW, HIT, CRIT, PLAYER_HURT, BLOCK, DODGE, SKILL, ENEMY_DEATH, FAINT, LEVEL_UP,
	QUEST_STARTED, QUEST_COMPLETE, COIN, DIALOGUE_BLIP, SLEEP, BOSS_ROAR, CAMPFIRE,
	ANIMAL_EAT, ANIMAL_HEARTS, EGG_HATCH, PET_CALL, MOUNT, DISMOUNT, HOOF, MILK, SHEAR, FISH_CAST, FISH_PLOP,
	FISH_BITE, FISH_REEL, FISH_CATCH, FISH_ESCAPE, DIG, TREASURE, TREE_FALL, STUMP_BREAK, SAPLING, PLACE_STONE,
	PLACE_METAL, PLACE_CLOTH, PLACE_ROOF, DAMAGE_WOOD, DAMAGE_STONE, DAMAGE_METAL, BREAK_WOOD, BREAK_STONE,
	BREAK_METAL, REPAIR, GATE, HEAVY_DOOR, CRAFT_FURNACE, CRAFT_FIRE, CRAFT_CAULDRON, SPRINKLER, BEES, TRAP,
	BALLISTA, CANNON, ALARM_BELL, TELEPORT, EXPLOSION, FIRE_BURST, STAFF_FIRE, STAFF_ICE, STAFF_LIGHTNING,
	THROW, BOMB_LAND, BOOMERANG_TURN, STAFF_RELOAD, GIANT_STEP,
	BOOMERANG_CATCH, SLAM, CROSSBOW, GRAPPLE_SHOT, GRAPPLE_PULL, NO_CHARGE, STAR_SHOT, METEOR_FALL, METEOR_HIT,
	SHADOW_STEP, DRINK, POTION_START, POTION_END, CATCH_FIRE, FREEZE, POISONED, STUNNED, FIRE_HOP, IMP_THROW,
	IMP_BLINK, SCORPION_STING, GOLEM_SMASH, GOLEM_QUAKE, WRAITH_TOUCH, DRAGON_ROAR, DRAGON_GROWL, DRAGON_CLAW,
	DRAGON_TAIL, DRAGON_BREATH, DRAGON_TAKEOFF, DRAGON_WING, DRAGON_LAND, DRAGON_DEATH, HEAT_WARNING,
	THUNDER_NEAR, THUNDER_FAR, STRIKE_WARNING, STAR_SHOWER, BLOOD_MOON_COMING, HORN, BLOOD_MOON_SURVIVED, SMOKE,
	FIRE_OUT, FIRE_LIT, ELITE_NEAR, GOLDEN_AWAY, VAMPIRE_HEAL, STREAK, STREAK_END, BUBBLE, KNOCK, GIFT_LIKED,
	GIFT_OKAY, GIFT_DISLIKED, HEART_GAINED, JOB_TAKEN, JOB_READY, JOB_DONE, PING, HINT, UPDATE_OFFERED,
	FRIEND_JOINED, FRIEND_LEFT, BOOMERANG, BOMB_FUSE, WHIRLWIND, LAVA, VENT,
	&"voice_chicken", &"voice_pig", &"voice_cow", &"voice_sheep", &"voice_rabbit", &"voice_deer",
	&"voice_penguin", &"voice_horse", &"voice_wolf", &"voice_baby_dragon",
	&"hurt_chicken", &"hurt_pig", &"hurt_cow", &"hurt_sheep", &"hurt_rabbit", &"hurt_deer", &"hurt_penguin",
	&"hurt_horse", &"hurt_wolf", &"hurt_baby_dragon",
]
## How gladly an effect gives way when many sound at once (EffectPlayer, VoiceLimiter): these
## always get a voice and push the others back while they start, ...
const IMPORTANT: Array[StringName] = [FISH_BITE, HORN, PLAYER_HURT, FAINT, STRIKE_WARNING, BLOOD_MOON_COMING, DRAGON_ROAR, ALARM_BELL]
## ... and these only ever take a voice from each other.
const BACKGROUND: Array[StringName] = [
	STEP_GRASS, STEP_SAND, STEP_STONE, STEP_SNOW, STEP_WOOD, HOOF, GIANT_STEP, ANIMAL_EAT, CATCH_FIRE, FREEZE, POISONED, STUNNED, SMOKE,
	VAMPIRE_HEAL, SPRINKLER, BEES, BUBBLE, FIRE_HOP, DAMAGE_WOOD, DAMAGE_STONE, DAMAGE_METAL,
]
## Effects that swarms make: at most x copies at once, y ms between two (else VoiceLimiter's).
const CROWDED: Dictionary[StringName, Vector2i] = {
	EXPLOSION: Vector2i(3, 90), CANNON: Vector2i(2, 90), BALLISTA: Vector2i(2, 90), FIRE_BURST: Vector2i(2, 120),
	METEOR_HIT: Vector2i(2, 120), DAMAGE_WOOD: Vector2i(2, 110), DAMAGE_STONE: Vector2i(2, 110), DAMAGE_METAL: Vector2i(2, 110),
	CATCH_FIRE: Vector2i(1, 150), FREEZE: Vector2i(1, 150), POISONED: Vector2i(1, 150), STUNNED: Vector2i(2, 120),
	SMOKE: Vector2i(2, 120), VAMPIRE_HEAL: Vector2i(1, 400), TRAP: Vector2i(2, 110), FIRE_HOP: Vector2i(2, 90),
	GOLEM_SMASH: Vector2i(2, 120), GOLEM_QUAKE: Vector2i(1, 200), WRAITH_TOUCH: Vector2i(2, 200), HORN: Vector2i(1, 1000),
	ALARM_BELL: Vector2i(1, 1000), THUNDER_NEAR: Vector2i(1, 500), THUNDER_FAR: Vector2i(1, 500), STRIKE_WARNING: Vector2i(2, 250),
	METEOR_FALL: Vector2i(2, 200), SPRINKLER: Vector2i(1, 300), BEES: Vector2i(1, 300), DRAGON_WING: Vector2i(2, 150),
	ELITE_NEAR: Vector2i(1, 1000), FIRE_OUT: Vector2i(2, 150), PING: Vector2i(2, 80),
	NO_CHARGE: Vector2i(1, 400), HOOF: Vector2i(2, 60), PICKUP: Vector2i(3, 40), FISH_BITE: Vector2i(1, 200),
}
## Effects with two files (<id>_1.wav, <id>_2.wav), played in turn.
const PAIRED: Array[StringName] = [STEP_GRASS, STEP_SAND, STEP_STONE, STEP_SNOW, STEP_WOOD, HOOF]
## Little tunes: always at their written pitch, a random one would clash with the music.
const TUNED: Array[StringName] = [
	LEVEL_UP, QUEST_STARTED, QUEST_COMPLETE, FAINT, SLEEP, ANIMAL_HEARTS, FISH_BITE, TREASURE, STAR_SHOWER, BLOOD_MOON_COMING,
	HORN, BLOOD_MOON_SURVIVED, STREAK, STREAK_END, POTION_START, POTION_END, GIFT_LIKED, GIFT_OKAY, GIFT_DISLIKED, HEART_GAINED,
	JOB_TAKEN, JOB_READY, JOB_DONE, PING, HINT, UPDATE_OFFERED, FRIEND_JOINED, FRIEND_LEFT, METEOR_FALL, DRAGON_ROAR, DRAGON_DEATH,
]

const MUSIC_PATH: String = "res://assets/audio/music/%s.wav"
const EFFECT_PATH: String = "res://assets/audio/sfx/%s.wav"
const BED_PATH: String = "res://assets/audio/ambience/%s.wav"

static var _effects: Dictionary[StringName, Array] = {}
static var _tracks: Dictionary[StringName, AudioStream] = {}
static var _beds: Dictionary[StringName, AudioStream] = {}
## Files being loaded in the background (preload_all()) that nobody has fetched yet.
static var _requested: Dictionary[String, bool] = {}


## The voice of animal `def_id`, calm or hurt; &"" when it has none.
static func animal_voice(def_id: StringName, hurt: bool) -> StringName:
	if not VOICED.has(def_id):
		return &""
	return StringName(("hurt_%s" if hurt else "voice_%s") % def_id)


## File paths of effect `id`.
static func effect_paths(id: StringName) -> PackedStringArray:
	if PAIRED.has(id):
		return PackedStringArray([EFFECT_PATH % (id + "_1"), EFFECT_PATH % (id + "_2")])
	return PackedStringArray([EFFECT_PATH % id])


static func track_path(track: StringName) -> String:
	return MUSIC_PATH % track


## The stream(s) of effect `id`, loaded once; empty (and an error) for an unknown id or a
## missing file.
static func effect(id: StringName) -> Array:
	if _effects.has(id):
		return _effects[id]
	var streams: Array[AudioStream] = []
	if not EFFECTS.has(id):
		push_error("SoundBank: unknown effect '%s'" % id)
	else:
		for path: String in effect_paths(id):
			var stream: AudioStream = _load(path)
			if stream != null:
				streams.append(stream)
	_effects[id] = streams
	return streams


## The stream of a music track, loaded once; null (and an error) when there is none.
static func track(id: StringName) -> AudioStream:
	if not _tracks.has(id):
		if not TRACKS.has(id):
			push_error("SoundBank: unknown track '%s'" % id)
			return null
		_tracks[id] = _load(track_path(id))
	return _tracks[id]


## The stream of an ambience bed, loaded once; null (and an error) when there is none.
static func bed(id: StringName) -> AudioStream:
	if not _beds.has(id):
		if not BEDS.has(id):
			push_error("SoundBank: unknown bed '%s'" % id)
			return null
		_beds[id] = _load(BED_PATH % id)
	return _beds[id]


## Starts loading the `tracks`, the ambience beds and every effect in the background (a scene's
## start), so nothing waits for some 200 files, and the first use never reads one mid-game. A
## sound that is wanted before it is there is waited for. The music comes first: it starts at once.
static func preload_all(tracks: Array[StringName], with_beds: bool = false) -> void:
	for id: StringName in tracks:
		if not _tracks.has(id):
			_request(track_path(id))
	for id: StringName in (BEDS if with_beds else [] as Array[StringName]):
		if not _beds.has(id):
			_request(BED_PATH % id)
	for id: StringName in EFFECTS:
		if not _effects.has(id):
			for path: String in effect_paths(id):
				_request(path)


## Fetches what is still loading in the background, before the game closes.
static func finish() -> void:
	for path: String in _requested:
		ResourceLoader.load_threaded_get(path)
	_requested.clear()


static func _request(path: String) -> void:
	if not _requested.has(path) and ResourceLoader.load_threaded_request(path) == OK:
		_requested[path] = true


static func _load(path: String) -> AudioStream:
	if _requested.erase(path):
		return ResourceLoader.load_threaded_get(path) as AudioStream
	return load(path) as AudioStream

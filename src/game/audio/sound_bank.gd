class_name SoundBank
extends RefCounted
## The generated sounds (tools/gen_audio.gd, assets/audio/) by name: effect ids with
## their files, music track ids, the audio bus names, and the loaded streams. Streams load
## on first use and stay loaded (all effects together are about 0.7 MB, a music track
## about 0.4 MB QOA). Levels between sounds are baked into the files, so there is no gain
## table here. Static only.

const BUS_MASTER: StringName = &"Master"
const BUS_MUSIC: StringName = &"Music"
const BUS_SFX: StringName = &"SFX"
## The looping sounds of a place (campfires; wind, waves, rain), with their own volume in
## the settings.
const BUS_AMBIENCE: StringName = &"Ambience"

const MUSIC_MENU: StringName = &"menu"
const MUSIC_DAY: StringName = &"day"
const MUSIC_NIGHT: StringName = &"night"
const MUSIC_SNOW: StringName = &"snow"
const MUSIC_BOSS: StringName = &"boss"
const TRACKS: Array[StringName] = [MUSIC_MENU, MUSIC_DAY, MUSIC_NIGHT, MUSIC_SNOW, MUSIC_BOSS]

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

const EFFECTS: Array[StringName] = [
	STEP_GRASS, STEP_SAND, STEP_STONE, STEP_SNOW, STEP_WOOD, CHOP, MINE, PLUCK, NODE_DEPLETED, PICKUP,
	INVENTORY_MOVE, UI_FOCUS, UI_CONFIRM, UI_BACK, UI_ERROR, CRAFT, EAT, PLACE, REMOVE, DOOR, CHEST, TILL, PLANT,
	WATER, HARVEST, SWING, BOW, HIT, CRIT, PLAYER_HURT, BLOCK, DODGE, SKILL, ENEMY_DEATH, FAINT, LEVEL_UP,
	QUEST_STARTED, QUEST_COMPLETE, COIN, DIALOGUE_BLIP, SLEEP, BOSS_ROAR, CAMPFIRE,
]
## Effects with two files (<id>_1.wav, <id>_2.wav), played in turn.
const PAIRED: Array[StringName] = [STEP_GRASS, STEP_SAND, STEP_STONE, STEP_SNOW, STEP_WOOD]
## Little tunes: always at their written pitch, a random one would clash with the music.
const TUNED: Array[StringName] = [LEVEL_UP, QUEST_STARTED, QUEST_COMPLETE, FAINT, SLEEP]

const MUSIC_PATH: String = "res://assets/audio/music/%s.wav"
const EFFECT_PATH: String = "res://assets/audio/sfx/%s.wav"

static var _effects: Dictionary[StringName, Array] = {}
static var _tracks: Dictionary[StringName, AudioStream] = {}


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
			var stream: AudioStream = load(path) as AudioStream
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
		_tracks[id] = load(track_path(id)) as AudioStream
	return _tracks[id]


## Loads every effect and the `tracks` now (a scene's start), so the first use never
## reads a file mid-game.
static func preload_all(tracks: Array[StringName]) -> void:
	for id: StringName in EFFECTS:
		effect(id)
	for id: StringName in tracks:
		track(id)

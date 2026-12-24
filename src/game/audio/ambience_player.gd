class_name AmbiencePlayer
extends Node
## Plays the ambience beds (SPEC 11.11): one looping voice per bed that is wanted, each
## moving to its level over a few seconds, so weather, land and time of day fade into each
## other. They go through the bus "Outdoors", which leads into Ambience (one volume in the
## settings) and has a low-pass: with a roof overhead they get quieter and dull.
## AudioDirector says what is wanted every frame with update(); it stops with the scene.

## Level per second.
const FADE_SPEED: float = 0.35
const SHELTER_SPEED: float = 1.6
## Turned down by this while something important sounds (EffectPlayer.is_ducking()).
const DUCK: float = 0.5
const DUCK_SPEED: float = 6.0
const OPEN_HZ: float = 9000.0
const SHELTER_HZ: float = 650.0

var _players: Array[AudioStreamPlayer] = []
var _levels: PackedFloat32Array = PackedFloat32Array()
## 0 = outside, 1 = inside.
var _shelter: float = 0.0
var _duck: float = 1.0
var _first: bool = true


func _init() -> void:
	name = "Ambience"
	_players.resize(SoundBank.BEDS.size())
	_levels.resize(SoundBank.BEDS.size())


func _exit_tree() -> void:
	silence()


## One frame: `wanted` = the levels of AmbienceRules.
func update(delta: float, wanted: PackedFloat32Array, sheltered: bool, ducking: bool) -> void:
	# Somebody who loads a game in a house is inside from the start.
	_shelter = move_toward(_shelter, 1.0 if sheltered else 0.0, 1.0 if _first else SHELTER_SPEED * delta)
	_first = false
	_duck = move_toward(_duck, DUCK if ducking else 1.0, DUCK_SPEED * delta)
	var bus: int = AudioServer.get_bus_index(SoundBank.BUS_OUTDOORS)
	if bus >= 0:
		(AudioServer.get_bus_effect(bus, 0) as AudioEffectLowPassFilter).cutoff_hz = OPEN_HZ * pow(SHELTER_HZ / OPEN_HZ, _shelter)
	for i: int in _levels.size():
		_levels[i] = move_toward(_levels[i], wanted[i], FADE_SPEED * delta)
		_apply(i)


func _apply(i: int) -> void:
	var player: AudioStreamPlayer = _players[i]
	if _levels[i] <= 0.0:
		if player != null and player.playing:
			player.stop()
		return
	if player == null:
		player = AudioStreamPlayer.new()
		player.name = String(SoundBank.BEDS[i]).to_pascal_case()
		player.bus = SoundBank.BUS_OUTDOORS
		player.stream = SoundBank.bed(SoundBank.BEDS[i])
		_players[i] = player
		add_child(player)
	player.volume_db = linear_to_db(gain(SoundBank.BEDS[i]))
	if not player.playing and player.is_inside_tree():
		player.play(player.stream.get_length() * 0.37)


## Volume factor 0..1 of `bed` now.
func gain(bed: StringName) -> float:
	return _levels[SoundBank.BEDS.find(bed)] * lerpf(1.0, AmbienceRules.SHELTER_GAIN, _shelter) * _duck


## Stops everything at once (another world, leaving).
func silence() -> void:
	_levels.fill(0.0)
	_first = true
	for player: AudioStreamPlayer in _players:
		if player != null:
			player.stop()

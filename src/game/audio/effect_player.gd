class_name EffectPlayer
extends Node2D
## Plays the sound effects of one scene (SPEC 10.1): a fixed pool of VOICES players on the
## SFX bus with VoiceLimiter's limits and a random pitch of +-PITCH_SPREAD (view-side
## randomness), plus LOOPS looping voices for ambience. play() is heard in the middle at
## full level (the local player's own events, the interface); play_at() is a world sound,
## its volume and pan from SpatialRules relative to `listener` at the moment it starts;
## play_from() comes from a side but from no place.
##
## A crowd (40 enemies, cannons): the more voices sound, the quieter a new one starts
## (crowd_gain()), and while an effect of SoundBank.IMPORTANT begins (DUCK_MSEC), everything
## else sounding or starting is turned down to DUCK (is_ducking(); the ambience beds follow it).
##
## The voices are AudioStreamPlayer2Ds next to an own AudioListener2D that stand for no
## place in the world: the volume is set here (attenuation off) and the pan is a voice's
## sideways distance from the listener, so the camera never matters. Godot's 2D panner
## gives the ears (1 - pan) / 2 and (1 + pan) / 2; _place() scales that so the louder ear
## gets the full volume factor.
## Nothing is allocated per sound. Outside the tree (tests) nothing plays, but `played` is
## emitted all the same.

## An effect started: volume factor 0..1 and pan -1..1.
signal played(effect: StringName, gain: float, pan: float)

const VOICES: int = 16
const LOOPS: int = 7
## From this loop slot on they belong to a thing, not to a place: effects bus, faster fades.
const FIRST_THING_LOOP: int = 4
const PITCH_SPREAD: float = 0.06
## Voices start this far into their file: from exactly 0, Godot (4.7.2) starts a 2D voice
## with the volume and pan of its previous sound and only then moves it to the new ones.
const START_SECONDS: float = 0.0001
## Quieter than this is not worth a voice.
const MIN_GAIN: float = 0.01
## A loop's volume follows its target this fast (per second), so walking past never pops.
const LOOP_SPEED: float = 3.0
const THING_LOOP_SPEED: float = 12.0
## Up to this many voices nothing is turned down.
const CROWD_VOICES: int = 5
const DUCK: float = 0.4
const DUCK_MSEC: int = 900

## Where the local player stands (world px): set by the scene every frame.
var listener: Vector2 = Vector2.ZERO

var _voices: Array[AudioStreamPlayer2D] = []
var _loops: Array[AudioStreamPlayer2D] = []
var _loop_gain: PackedFloat32Array = PackedFloat32Array()
var _loop_target: PackedFloat32Array = PackedFloat32Array()
var _loop_pan: PackedFloat32Array = PackedFloat32Array()
var _duck_until: int = 0
var _limiter: VoiceLimiter = VoiceLimiter.new(VOICES)
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Turns between the two files of a paired effect.
var _turn: int = 0


func _init() -> void:
	name = "EffectPlayer"
	_rng.randomize()
	var ear: AudioListener2D = AudioListener2D.new()
	ear.name = "Listener"
	ear.current = true
	add_child(ear)
	var strength: float = ProjectSettings.get_setting("audio/general/2d_panning_strength", 0.5)
	for i: int in VOICES + LOOPS:
		var voice: AudioStreamPlayer2D = AudioStreamPlayer2D.new()
		voice.name = "Voice%d" % i
		voice.bus = SoundBank.BUS_SFX if i < VOICES or i >= VOICES + FIRST_THING_LOOP else SoundBank.BUS_AMBIENCE
		voice.attenuation = 0.0
		voice.max_distance = 100000.0
		voice.panning_strength = 1.0 / strength
		voice.area_mask = 0
		add_child(voice)
		if i < VOICES:
			_voices.append(voice)
		else:
			_loops.append(voice)
	_loop_gain.resize(LOOPS)
	_loop_target.resize(LOOPS)
	_loop_pan.resize(LOOPS)


func _exit_tree() -> void:
	for voice: AudioStreamPlayer2D in _voices:
		voice.stop()
	for voice: AudioStreamPlayer2D in _loops:
		voice.stop()
	_limiter.reset()


## Plays `effect` for the local player, not placed anywhere.
func play(effect: StringName, gain: float = 1.0, pitch: float = 1.0) -> void:
	_start(effect, gain, 0.0, pitch)


## Plays `effect` at world position `at`; nothing when that is out of hearing (`range_px`).
func play_at(effect: StringName, at: Vector2, gain: float = 1.0, pitch: float = 1.0,
		range_px: float = SpatialRules.RANGE_PX) -> void:
	var offset: Vector2 = at - listener
	_start(effect, gain * SpatialRules.gain(offset, range_px), SpatialRules.pan(offset), pitch)


## Plays `effect` from a side (`pan` -1..1), however far away what makes it is.
func play_from(effect: StringName, pan: float, gain: float = 1.0, pitch: float = 1.0) -> void:
	_start(effect, gain, clampf(pan, -SpatialRules.MAX_PAN, SpatialRules.MAX_PAN), pitch)


static func rank_of(effect: StringName) -> int:
	if SoundBank.IMPORTANT.has(effect):
		return VoiceLimiter.IMPORTANT
	return VoiceLimiter.BACKGROUND if SoundBank.BACKGROUND.has(effect) else VoiceLimiter.NORMAL


## How loud a new sound starts when `busy` voices sound already: the crowd as a whole stays
## about as loud as CROWD_VOICES of them.
static func crowd_gain(busy: int) -> float:
	return sqrt(float(CROWD_VOICES) / float(maxi(busy, CROWD_VOICES)))


## True while an important effect begins.
func is_ducking() -> bool:
	return Time.get_ticks_msec() < _duck_until


func _start(effect: StringName, gain: float, pan: float, pitch: float) -> void:
	if gain < MIN_GAIN:
		return
	var streams: Array = SoundBank.effect(effect)
	if streams.is_empty():
		return
	_turn += 1
	var stream: AudioStream = streams[_turn % streams.size()]
	var rate: float = pitch
	if not SoundBank.TUNED.has(effect):
		rate *= _rng.randf_range(1.0 - PITCH_SPREAD, 1.0 + PITCH_SPREAD)
	var now: int = Time.get_ticks_msec()
	var rank: int = rank_of(effect)
	var crowd: Vector2i = SoundBank.CROWDED.get(effect, Vector2i(VoiceLimiter.MAX_COPIES, VoiceLimiter.MIN_GAP_MSEC))
	var busy: int = _limiter.busy(now)
	var index: int = _limiter.claim(effect, now, ceili(stream.get_length() * 1000.0 / rate), rank, crowd.x, crowd.y)
	if index == VoiceLimiter.REFUSED:
		return
	if rank < VoiceLimiter.IMPORTANT:
		gain *= crowd_gain(busy) * (DUCK if now < _duck_until else 1.0)
	else:
		_duck(now)
	played.emit(effect, gain, pan)
	if not is_inside_tree():
		return
	var voice: AudioStreamPlayer2D = _voices[index]
	voice.stream = stream
	voice.pitch_scale = rate
	_place(voice, gain, pan)
	voice.play(START_SECONDS)


## Turns down everything that sounds and is not important itself.
func _duck(now: int) -> void:
	if now >= _duck_until:
		for i: int in VOICES:
			if _limiter.gives_way(i, now):
				_voices[i].volume_db += linear_to_db(DUCK)
	_duck_until = now + DUCK_MSEC


## Volume and pan of `voice`. One viewport width to the side is all the way for the panner.
func _place(voice: AudioStreamPlayer2D, gain: float, pan: float) -> void:
	voice.volume_db = linear_to_db(gain * 2.0 / (1.0 + absf(pan)))
	voice.position = Vector2(pan * get_viewport_rect().size.x, 0.0)


## Wants loop voice `slot` to sound `effect` from world position `at` (Vector2.INF = fade
## it out). Call again whenever that changes. A slot keeps the effect it was first used with.
func set_loop(slot: int, effect: StringName, at: Vector2, gain: float = 1.0) -> void:
	if not at.is_finite():
		_loop_target[slot] = 0.0
		return
	var offset: Vector2 = at - listener
	_loop_target[slot] = gain * SpatialRules.gain(offset)
	_loop_pan[slot] = SpatialRules.pan(offset)
	var voice: AudioStreamPlayer2D = _loops[slot]
	if voice.stream == null:
		var streams: Array = SoundBank.effect(effect)
		if not streams.is_empty():
			voice.stream = streams[0]


## Silences every loop at once (the world is gone).
func stop_loops() -> void:
	for i: int in LOOPS:
		_loop_target[i] = 0.0
		_loop_gain[i] = 0.0
		_loops[i].stop()


## Volume factor of loop voice `slot` now.
func loop_gain(slot: int) -> float:
	return _loop_gain[slot]


func _process(delta: float) -> void:
	advance_loops(delta)


## Moves the loop volumes towards their targets; a silent loop is stopped.
func advance_loops(delta: float) -> void:
	for i: int in LOOPS:
		if _loop_gain[i] == 0.0 and _loop_target[i] == 0.0:
			continue
		_loop_gain[i] = move_toward(_loop_gain[i], _loop_target[i],
				(THING_LOOP_SPEED if i >= FIRST_THING_LOOP else LOOP_SPEED) * delta)
		var voice: AudioStreamPlayer2D = _loops[i]
		if _loop_gain[i] < MIN_GAIN:
			voice.stop()
			continue
		if not is_inside_tree() or voice.stream == null:
			continue
		_place(voice, _loop_gain[i], _loop_pan[i])
		if not voice.playing:
			# Each slot starts elsewhere in the loop, so two fires do not crackle in step.
			voice.play(START_SECONDS + voice.stream.get_length() * float(i) / float(LOOPS))

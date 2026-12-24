extends Node
## Dev check (task 25): does sound really reach the audio buses? Nobody can listen in a
## headless run, but the dummy driver mixes like a real one, so what the buses carry can
## be captured. Run from the project root:
##   tools/godot.sh --headless --path . res://src/game/dev/audio_check.tscn
## Checks, one line each, exit code 0 when all pass:
## 1 every effect played in the middle is heard on SFX, equally in both ears;
## 2 a sound from the right is louder in the right ear by SpatialRules' pan, one from
##   the left in the left ear, one beyond hearing is silent;
## 3 every loop (campfire, lava, bomb fuse...) fades in, sounds past its own length and fades
##   out, and so does every ambience bed; inside a room a bed is quieter;
## 4 each music track is heard on Music; during a crossfade both play, afterwards one;
## 5 in the real game scene (an unsaved seed-42 world): silence after loading, day music,
##   footsteps while walking, and the AudioDirector's cost per frame.
## The volumes are set to full for the check and put back; nothing is saved.

const SILENT: float = 0.0001
## How long a sound is listened to; the dummy driver mixes every 90 ms.
const WATCH_MSEC: int = 350
const WALK_MSEC: int = 1500

var _failures: int = 0
var _effects: EffectPlayer = null
## An AudioEffectCapture per watched bus, for the length of the check.
var _captures: Dictionary[StringName, AudioEffectCapture] = {}


func _enter_tree() -> void:
	GameServer.autostart = false


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	for bus: StringName in [SoundBank.BUS_MASTER, SoundBank.BUS_MUSIC, SoundBank.BUS_SFX, SoundBank.BUS_AMBIENCE,
			SoundBank.BUS_OUTDOORS]:
		_check("bus %s exists" % bus, AudioServer.get_bus_index(bus) >= 0)
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), 0.0)
		AudioServer.set_bus_mute(AudioServer.get_bus_index(bus), false)
	for bus: StringName in [SoundBank.BUS_MUSIC, SoundBank.BUS_SFX, SoundBank.BUS_AMBIENCE]:
		_captures[bus] = AudioEffectCapture.new()
		_captures[bus].buffer_length = 2.0
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), _captures[bus])
	_effects = EffectPlayer.new()
	add_child(_effects)
	await _check_effects()
	await _check_places()
	await _check_loops()
	await _check_beds()
	_effects.queue_free()
	await _check_music()
	await _check_game()
	GameSettings.apply()
	print("audio_check: %s (%d failed)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


## Loudest left and right sample on `bus` from now on for `msec`, silence before a sound
## included; exact, from everything the bus mixes.
func _listen(bus: StringName, msec: int = WATCH_MSEC) -> Vector2:
	var capture: AudioEffectCapture = _captures[bus]
	capture.clear_buffer()
	var peak: Vector2 = Vector2.ZERO
	var end: int = Time.get_ticks_msec() + msec
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		for frame: Vector2 in capture.get_buffer(capture.get_frames_available()):
			peak = peak.max(frame.abs())
	return peak


## Waits until the SFX bus is silent again.
func _hush() -> void:
	for i: int in 40:
		var peak: Vector2 = await _listen(SoundBank.BUS_SFX, 120)
		if peak.x < SILENT and peak.y < SILENT:
			return


func _check_effects() -> void:
	var bad: Array[StringName] = []
	for effect: StringName in SoundBank.EFFECTS:
		if SoundBank.LOOPING.has(effect):
			continue
		_effects.play(effect)
		var peak: Vector2 = await _listen(SoundBank.BUS_SFX)
		if peak.x < 0.02 or absf(peak.x - peak.y) > 0.01:
			bad.append(effect)
			print("     %s: left %.3f right %.3f" % [effect, peak.x, peak.y])
		await _hush()
	_check("%d effects heard in the middle" % (SoundBank.EFFECTS.size() - SoundBank.LOOPING.size()), bad.is_empty())


func _check_places() -> void:
	for side: int in [1, -1]:
		_effects.play_at(SoundBank.CHOP, Vector2(SpatialRules.PAN_PX * 0.5 * side, 0.0))
		var peak: Vector2 = await _listen(SoundBank.BUS_SFX)
		var near: float = peak.y if side > 0 else peak.x
		var far: float = peak.x if side > 0 else peak.y
		var pan: float = SpatialRules.MAX_PAN * 0.5
		_check("from the %s: near ear %.3f, far ear %.3f, ratio %.2f (rule %.2f)" % ["right" if side > 0 else "left",
				near, far, far / maxf(near, 0.0001), (1.0 - pan) / (1.0 + pan)],
				near > 0.02 and absf(far / near - (1.0 - pan) / (1.0 + pan)) < 0.05)
		await _hush()
	_effects.play_at(SoundBank.CHOP, Vector2(0.0, SpatialRules.RANGE_PX))
	var silent: Vector2 = await _listen(SoundBank.BUS_SFX)
	_check("beyond hearing: silent", silent.x < 0.0001 and silent.y < 0.0001)


func _check_loops() -> void:
	var slots: Dictionary[int, StringName] = {
		0: SoundBank.CAMPFIRE, EventSounds.LOOP_LAVA: SoundBank.LAVA, EventSounds.LOOP_VENT: SoundBank.VENT,
		EventSounds.LOOP_BOOMERANG: SoundBank.BOOMERANG, EventSounds.LOOP_FUSE: SoundBank.BOMB_FUSE,
		EventSounds.LOOP_WHIRL: SoundBank.WHIRLWIND,
	}
	for slot: int in slots:
		var effect: StringName = slots[slot]
		var bus: StringName = SoundBank.BUS_SFX if slot >= EffectPlayer.FIRST_THING_LOOP else SoundBank.BUS_AMBIENCE
		_effects.set_loop(slot, effect, Vector2(8.0, 0.0))
		var length: float = SoundBank.effect(effect)[0].get_length()
		await get_tree().create_timer(length + 0.5).timeout
		var peak: Vector2 = await _listen(bus)
		_check("%s still sounds after %.1f s (%.3f)" % [effect, length + 0.5, peak.x], peak.x > 0.01)
		_effects.set_loop(slot, effect, Vector2.INF)
		await get_tree().create_timer(1.0).timeout
		peak = await _listen(bus)
		_check("%s faded out" % effect, peak.x < 0.0001)


func _check_beds() -> void:
	var player: AmbiencePlayer = AmbiencePlayer.new()
	add_child(player)
	for bed: StringName in SoundBank.BEDS:
		var wanted: PackedFloat32Array = PackedFloat32Array()
		wanted.resize(SoundBank.BEDS.size())
		wanted[SoundBank.BEDS.find(bed)] = 1.0
		player.update(10.0, wanted, false, false)
		var outside: Vector2 = await _listen(SoundBank.BUS_AMBIENCE, 3000)
		player.update(10.0, wanted, true, false)
		await get_tree().create_timer(0.3).timeout
		var inside: Vector2 = await _listen(SoundBank.BUS_AMBIENCE, 3000)
		_check("%s: outside %.3f, inside %.3f" % [bed, outside.x, inside.x], outside.x > 0.01 and inside.x < outside.x * 0.6)
	player.queue_free()
	await get_tree().create_timer(0.3).timeout
	var left: Vector2 = await _listen(SoundBank.BUS_AMBIENCE)
	_check("ambience stops with its scene", left.x < 0.0001)


func _check_music() -> void:
	var previous: StringName = &""
	for track: StringName in SoundBank.TRACKS:
		MusicDeck.play(track)
		await get_tree().create_timer(1.0).timeout
		if not previous.is_empty():
			_check("%s -> %s: both at half time (%.2f, %.2f)" % [previous, track, MusicDeck.gain(previous),
					MusicDeck.gain(track)], MusicDeck.gain(previous) > 0.3 and MusicDeck.gain(track) > 0.3)
		await get_tree().create_timer(1.4).timeout
		var peak: Vector2 = await _listen(SoundBank.BUS_MUSIC, 1500)
		_check("music %s heard alone (%.3f)" % [track, peak.x], peak.x > 0.05
				and is_equal_approx(MusicDeck.gain(track), 1.0)
				and (previous.is_empty() or is_zero_approx(MusicDeck.gain(previous))))
		previous = track
	MusicDeck.silence()


func _check_game() -> void:
	GameServer.make_friend_codes = false
	GameServer.new_game("", 42)
	var game: Node = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(game)
	var audio: AudioDirector = game.get("audio") as AudioDirector
	var heard: Dictionary[StringName, int] = {}
	audio.effects.played.connect(func(effect: StringName, _gain: float, _pan: float) -> void:
		heard[effect] = heard.get(effect, 0) + 1)
	await get_tree().create_timer(1.0).timeout
	_check("a loaded world is silent %s" % heard, heard.is_empty())
	_check("day music wanted (%s)" % MusicDeck.current(), MusicDeck.current() == SoundBank.MUSIC_DAY)
	var most: int = 0
	var total: int = 0
	var frames: int = 0
	for action: StringName in [&"move_right", &"move_down", &"move_left", &"move_up"]:
		Input.action_press(action)
		var end: int = Time.get_ticks_msec() + WALK_MSEC / 4
		while Time.get_ticks_msec() < end:
			await get_tree().process_frame
			most = maxi(most, audio.process_usec)
			total += audio.process_usec
			frames += 1
		Input.action_release(action)
	var steps: int = 0
	for effect: StringName in heard:
		if String(effect).begins_with("step_"):
			steps += heard[effect]
	_check("footsteps while walking %.1f s: %s" % [WALK_MSEC / 1000.0, heard], steps >= 3 and steps <= 8)
	_check("AudioDirector per frame: mean %.0f us, worst %d us" % [float(total) / maxi(frames, 1), most],
			float(total) / maxi(frames, 1) < 200.0)
	game.queue_free()
	await game.tree_exited
	GameServer.close_game()

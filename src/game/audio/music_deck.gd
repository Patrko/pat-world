extends Node
## Autoload `MusicDeck`: plays the background music on the Music bus, one track at a
## time with a 2 s crossfade (MusicFader). An autoload so the music carries over a scene
## change: the menu tune fades into the world's instead of being cut. The scenes say what
## they want with play() (AudioDirector every frame, MenuAudio once); a track that had
## faded out completely starts from its beginning again. Silent until the first play().
##
## Quitting: a stopped sound is only let go by the audio thread, a mix or two later. The
## autoload leaves the tree after the scenes (their EffectPlayers have stopped theirs by
## then), so it waits for QUIT_MIXES mixes there (some 20 ms with a sound card, up to 0.2 s
## with the slow dummy driver of headless runs); without it Godot reports leaked
## playbacks at exit.

const QUIT_MIXES: int = 2
const QUIT_MAX_MSEC: int = 400

var _fader: MusicFader = MusicFader.new(SoundBank.TRACKS.size())
## One player per track, created when the track is first wanted.
var _players: Array[AudioStreamPlayer] = []


func _init() -> void:
	name = "MusicDeck"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_players.resize(SoundBank.TRACKS.size())
	set_process(false)


func _exit_tree() -> void:
	SoundBank.finish()
	silence()
	_let_go()


## Fades over to `track` (SoundBank.MUSIC_*); &"" fades to silence. Cheap when it is
## already the wanted one.
func play(track: StringName) -> void:
	var index: int = SoundBank.TRACKS.find(track)
	if index == _fader.wanted:
		return
	_fader.wanted = index
	if index != MusicFader.NONE and _players[index] == null:
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = String(track).to_pascal_case()
		player.bus = SoundBank.BUS_MUSIC
		player.stream = SoundBank.track(track)
		_players[index] = player
		add_child(player)
	set_process(true)


## The wanted track (&"" = none).
func current() -> StringName:
	return SoundBank.TRACKS[_fader.wanted] if _fader.wanted != MusicFader.NONE else &""


## Volume factor 0..1 of `track` now.
func gain(track: StringName) -> float:
	return _fader.gain(SoundBank.TRACKS.find(track))


## Stops all music at once.
func silence() -> void:
	_fader.wanted = MusicFader.NONE
	_fader.advance(MusicFader.FADE_SECONDS)
	for player: AudioStreamPlayer in _players:
		# Not only the ones that say they play: leaving the tree pauses a player, and a
		# paused one that is never stopped stays with the AudioServer.
		if player != null:
			player.stop()
	set_process(false)


static func _let_go() -> void:
	var mixes: int = 0
	var last: float = AudioServer.get_time_since_last_mix()
	var deadline: int = Time.get_ticks_msec() + QUIT_MAX_MSEC
	while mixes < QUIT_MIXES and Time.get_ticks_msec() < deadline:
		OS.delay_msec(2)
		var since: float = AudioServer.get_time_since_last_mix()
		if since < last:
			mixes += 1
		last = since


func _process(delta: float) -> void:
	# A frame that took long (a world being built) must not swallow the fade.
	var moving: bool = _fader.advance(minf(delta, 0.1))
	_apply()
	if not moving:
		set_process(false)


func _apply() -> void:
	for i: int in _players.size():
		var player: AudioStreamPlayer = _players[i]
		if player == null:
			continue
		var level: float = _fader.gain(i)
		if level <= 0.0:
			if player.playing:
				player.stop()
			continue
		player.volume_db = linear_to_db(level)
		if not player.playing and player.is_inside_tree():
			player.play()

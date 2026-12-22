extends TestCase
## The sound of a co-op client (AudioDirector with the real GameServer autoload as a client
## that is not player 1): its own sounds are the ones of its own id, and a resync neither
## restarts the music, nor sounds anything, nor sends an event twice, but reads the
## campfires anew.

var _coop: CoopFixture = null
var _controller: PlayerController = null
var _view: PlayerView = null
var _audio: AudioDirector = null
var _played: Array[Array] = []
var _recovered: Array[StringName] = []
var _kept: Array = []


func before_each() -> void:
	_kept = [GameServer.autostart, GameServer.store, GameServer.token_path, GameServer.host_address]
	_coop = CoopFixture.new()
	GameServer.autostart = false
	GameServer.store = SaveStore.new(_coop.folder.path_join("worlds"))
	GameServer.token_path = _coop.folder.path_join("token_autoload.bin")
	GameServer.host_address = "127.0.0.1"
	GameServer.desync_recovered.connect(_on_recovered)


func after_each() -> void:
	GameServer.desync_recovered.disconnect(_on_recovered)
	if _audio != null:
		_audio._exit_tree()
		_audio.free()
		_view.free()
		_controller.free()
	MusicDeck.silence()
	GameServer.close_game()
	_coop.friends.erase(GameServer)
	_coop.close()
	GameServer.autostart = _kept[0]
	GameServer.store = _kept[1]
	GameServer.token_path = _kept[2]
	GameServer.host_address = _kept[3]


func _on_recovered(_tick: int, part: StringName) -> void:
	_recovered.append(part)


## A tick for everybody, then a frame of the client's sound.
func _frame() -> void:
	_coop.pump()
	_view.position = CoopFixture.me(GameServer).position
	_audio.update(GameServer.state, CoopFixture.STEP)
	MusicDeck._process(CoopFixture.STEP)


func test_a_client_that_is_not_player_1_through_a_resync() -> void:
	var ann: Node = _coop.join("Ann")
	_coop.friends.append(GameServer)
	GameServer.join("127.0.0.1", _coop.host.call("host_port"), "Ben")
	_coop.pump_until(func() -> bool: return GameServer.state != null)
	_controller = PlayerController.new()
	_view = PlayerView.new()
	_view.controller = _controller
	_audio = AudioDirector.new()
	_audio.setup(_view, null, null, null)
	_audio._ready()
	assert_eq([GameServer.local_player_id, _controller.player_id, _audio.player_id], [3, 3, 3])
	_audio.effects.played.connect(func(effect: StringName, gain: float, pan: float) -> void:
		_played.append([effect, gain, pan]))
	_frame()
	_audio._quiet_until = 0
	# The own swing is in the middle and loud, the one of player 2 comes from where she is.
	var on_host: GameState = CoopFixture.state_of(_coop.host)
	GameServer.submit(AttackCommand.new(Vector2.RIGHT))
	for i: int in 20:
		_frame()
	assert_eq(_played, [[SoundBank.SWING, 1.0, 0.0]] as Array[Array], "own")
	_played.clear()
	_audio.effects.listener = on_host.players[1].position + Vector2(80, 0)
	_audio._on_dodged(1, Vector2.RIGHT)
	_audio._on_traded(1, 1, &"wood", 1, true, 1)
	if assert_eq(_played.size(), 1, "player 1 is somebody else here: a dodge from over there, no trading"):
		assert_eq(_played[0][0], SoundBank.DODGE)
		assert_true(float(_played[0][1]) < 1.0 and float(_played[0][2]) < 0.0, "quieter, from the left: %s" % str(_played))
	_played.clear()
	for i: int in 60:
		_frame()
	var track: StringName = MusicDeck.current()
	assert_false(track.is_empty(), "the music plays")
	assert_eq(MusicDeck.gain(track), 1.0, "faded in")
	assert_eq(_coop.differences(), "")
	# Every event from here on, on both sides, while the host's world is changed by hand.
	var sent: Array[String] = []
	var got: Array[String] = []
	var note: Callable = func(e: GameEvent, list: Array[String]) -> void: list.append("%s %d %s" % [e.type, e.player_id, str(e.data)])
	_coop.host.connect("event", note.bind(sent))
	GameServer.event.connect(note.bind(got))
	var tile: Vector2i = on_host.world.map.spawn_tile + Vector2i(4, 4)
	on_host.world.structures[tile] = WorldState.make_structure_entry(&"campfire")
	assert_eq(_audio.campfire_count(), 0)
	var steady: bool = true
	var frames: int = 0
	var after: int = 0
	var end: int = Time.get_ticks_msec() + 20000
	# Until some time after the resync, however long this computer needs for the copy.
	while after < 80 and Time.get_ticks_msec() < end:
		frames += 1
		after += 0 if _recovered.is_empty() else 1
		ann.call("submit", SelectHotbarCommand.new(frames % 8))
		_frame()
		steady = steady and MusicDeck.current() == track and MusicDeck.gain(track) == 1.0
	assert_eq(_recovered, [&"structures"] as Array[StringName], "one resync")
	assert_true(steady, "the music goes on as if nothing had happened")
	assert_eq(_audio.campfire_count(), 1, "the campfire of the new copy crackles")
	assert_eq(_played, [] as Array[Array], "no sound")
	assert_eq(_coop.differences(), "")
	assert_true(sent.size() > 80)
	assert_eq(got, sent, "every event once and in order, also around the resync")

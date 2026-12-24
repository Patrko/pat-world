class_name CoopFixture
extends RefCounted
## A co-op world inside one process for tests: a host GameServer and friends, connected
## over 127.0.0.1. pump() lets game time pass for all of them. Every file is in a temporary
## folder; call close() at the end.

const GameServerScript: GDScript = preload("res://src/game/autoload/game_server.gd")
## A friend code; it leads to the host of the fixture (or to `code_port`), never to the internet.
const CODE: String = "some-words-for-tests"
const STEP: float = 1.0 / float(ClockState.TICKS_PER_SECOND)

var folder: String = "user://test_coop_%d" % OS.get_process_id()
var host: Node
var friends: Array[Node] = []
## Where CODE leads to when it is not the host itself (a TcpRelay).
var code_port: int = 0
## Called again and again while time passes (lets a TcpRelay work).
var meanwhile: Callable = func() -> void: pass


## A host with an unsaved new world, or with the running game of `p_host`; opened as "Host".
func _init(world_seed: int = 7, max_players: int = 4) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	host = make_server()
	host.call("new_game", "", world_seed)
	(host.get("state") as GameState).world.enemy_spawning = false
	var reason: StringName = host.call("host_open", 0, "Host", max_players)
	assert(reason.is_empty())


## A GameServer of its own (not in the tree) that writes only into the temporary folder and
## only uses this computer's own network.
func make_server(token_name: String = "") -> Node:
	var server: Node = GameServerScript.new()
	server.set("autostart", false)
	server.set("host_address", "127.0.0.1")
	server.set("store", SaveStore.new(folder.path_join("worlds")))
	server.set("token_path", folder.path_join("token_%s.bin" % token_name))
	server.set("make_friend_codes", false)
	server.set("code_link", func(_code: String) -> NetLink: return link())
	return server


## A client's link to the host's SocketLink, without a tunnel.
func link() -> SocketLink:
	var port: int = code_port if code_port > 0 else (host.call("net_host") as NetHost).socket_port()
	return SocketLink.to(func(_number: int) -> SocketClientWire:
		return SocketClientWire.new("localhost", "127.0.0.1", port, false))


## A friend that starts joining as `player_name`; `token_name` = which computer it is; with the
## friend code, or with the address.
func start_join(player_name: String, token_name: String = "", by_code: bool = false) -> Node:
	var friend: Node = make_server(player_name if token_name.is_empty() else token_name)
	friends.append(friend)
	friend.call("join", CODE if by_code else "127.0.0.1", host.call("host_port"), player_name)
	return friend


## A friend that is in the world.
func join(player_name: String, token_name: String = "", by_code: bool = false) -> Node:
	var friend: Node = start_join(player_name, token_name, by_code)
	pump_until(func() -> bool: return state_of(friend) != null)
	return friend


static func state_of(server: Node) -> GameState:
	return server.get("state")


static func me(server: Node) -> PlayerState:
	return state_of(server).players[server.get("local_player_id")]


## `ticks` ticks of game time for everybody.
func pump(ticks: int = 1) -> void:
	for i: int in ticks:
		host.call("_process", STEP)
		for friend: Node in friends:
			friend.call("_process", STEP)
		meanwhile.call()
		OS.delay_msec(1)


## Pumps until `done` is true, at most `seconds` of real time. Returns whether it was.
func pump_until(done: Callable, seconds: float = 15.0) -> bool:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if done.call():
			return true
		pump()
	return done.call()


## Lets the friends run every frame the host has sent, then compares the whole states.
## "" when all are the same, else which one differs and in what.
func differences() -> String:
	var target: GameState = state_of(host)
	for friend: Node in friends:
		if state_of(friend) == null:
			continue
		var end: int = Time.get_ticks_msec() + 5000
		while state_of(friend).tick < target.tick and Time.get_ticks_msec() < end:
			host.call("net_host").call("poll", 0.0, target)
			friend.call("_process", STEP / 4.0)
			meanwhile.call()
			OS.delay_msec(1)
		if state_of(friend).tick != target.tick:
			return "a friend is at tick %d, the host at %d" % [state_of(friend).tick, target.tick]
		for slot: int in StateHash.slots():
			if StateHash.of_slot(target, slot) != StateHash.of_slot(state_of(friend), slot):
				return "player %d differs in %s" % [friend.get("local_player_id"), StateHash.part_of(slot)]
	return ""


func close() -> void:
	for friend: Node in friends:
		friend.free()
	friends.clear()
	host.free()
	remove_folder(folder)


static func remove_folder(path: String) -> void:
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	for dir: String in DirAccess.get_directories_at(path):
		remove_folder(path.path_join(dir))
	DirAccess.remove_absolute(path)

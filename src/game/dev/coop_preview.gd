extends Node
## Dev scenes for the task 27b screenshots: co-op screens and the world with friends in it.
## Capture windowed with the capture tool, e.g.
##   tools/godot.sh --path . -s tools/capture_scene.gd -- --scene=res://src/game/dev/coop_party.tscn --out=docs/screenshots/task27b_party.png --delay=0.8
## The coop_*.tscn scenes only differ in `shot`. No network: the friends are put into the
## state of an unsaved world, and the co-op menus read a stand-in server (FakeServer) with
## made-up addresses. Worlds, settings and player token are temporary, never the real ones:
## the main menu lists one made-up world.
## - join_idle / join_loading / join_failed / join_no_code: the Join Game screen; join_lost: the main menu
##   after the host closed the world;
## - friends_closed / friends_open: the pause menu's co-op screen before opening the world and
##   with three players and one on the way (a made-up friend code); friends_making /
##   friends_failed / friends_missing: without a code yet, or at all; host_pause / client_pause: the pause menu of the
##   host while friends are inside, and of a friend;
## - party: four players at noon doing different things; crowd: three standing close, long
##   names; bed: 23:00, two of three in bed, one of them the own player; map: the map with
##   three friends;
## - names: what names with letters outside the pixel font look like.

const MENU_SCENE: String = "res://src/game/menu/main_menu.tscn"
const MAIN_SCENE: String = "res://main.tscn"
const WORLD_SEED: int = 42
const NO_SYSTEMS: Array[StringName] = [&"EnemyAISystem", &"SpawnSystem"]
const ADDRESSES: Array[String] = ["100.101.102.103", "192.168.1.20"]
const CODE: String = "northwest-classic-tested-forums"
const FOLDER: String = "user://_coop_preview"
const SAMPLE_WORLD: String = "Ashwood"
const SAMPLE_DAY: int = 12


## Looks like a GameServer to the co-op menus: a fixed role and player list.
class FakeServer:
	extends Node
	@warning_ignore("unused_signal")
	signal role_changed(role: StringName)
	@warning_ignore("unused_signal")
	signal players_changed
	var role: StringName = &"offline"
	var state: GameState = null
	var paused: bool = false
	var current_world_slug: String = "ashwood"
	var current_world_name: String = "Ashwood"
	var players: Array[Dictionary] = []
	var code_status: Dictionary = {"state": &"off", "code": "", "problem": &"", "seconds": 0.0}

	func friend_code_status() -> Dictionary:
		return code_status

	func retry_friend_code() -> void:
		pass

	func player_list() -> Array[Dictionary]:
		return players

	func host_port() -> int:
		return NetProtocol.DEFAULT_PORT


@export_enum("join_idle", "join_loading", "join_failed", "join_no_code", "join_lost", "friends_closed", "friends_open", "friends_making",
		"friends_failed", "friends_missing", "host_pause",
		"client_pause", "party", "crowd", "bed", "map", "names") var shot: String = "party"

var _main: Node = null
var _fake: FakeServer = null
var _staged: bool = false
var _frames: int = 0
var _kept: Array = []


func _enter_tree() -> void:
	GameServer.autostart = false


func _ready() -> void:
	_kept = [GameSettings.path, GameSettings.settings, GameServer.token_path, GameServer.store]
	DirAccess.make_dir_recursive_absolute(FOLDER)
	GameSettings.path = FOLDER.path_join("settings.cfg")
	GameSettings.settings = SettingsModel.new()
	GameServer.token_path = FOLDER.path_join("token.bin")
	GameServer.store = SaveStore.new(FOLDER.path_join("worlds"))
	if shot.begins_with("join"):
		_join_shot()
		return
	GameServer.new_game("", WORLD_SEED)
	var state: GameState = GameServer.state
	_remove_systems()
	_stage(state)
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	if shot.begins_with("friends") or shot.ends_with("_pause"):
		_menu_shot(state)


func _exit_tree() -> void:
	for entry: Dictionary in GameServer.store.list_worlds():
		GameServer.store.delete_world(str(entry["slug"]))
	DirAccess.remove_absolute(GameServer.store.root)
	DirAccess.remove_absolute(GameSettings.path)
	DirAccess.remove_absolute(GameServer.token_path)
	DirAccess.remove_absolute(FOLDER)
	GameSettings.path = _kept[0]
	GameSettings.settings = _kept[1]
	GameServer.token_path = _kept[2]
	GameServer.store = _kept[3]
	if _fake != null:
		_fake.free()


func _write_sample() -> void:
	var state: GameState = Simulation.new_game(WORLD_SEED).state
	state.clock.day = SAMPLE_DAY
	var info: SaveInfo = SaveInfo.new()
	info.world_name = SAMPLE_WORLD
	var store: SaveStore = GameServer.store
	var reason: String = store.write(store.unique_slug(SAMPLE_WORLD), SaveFormat.encode(state, info))
	if not reason.is_empty():
		push_error("coop_preview: %s" % reason)


func _join_shot() -> void:
	_write_sample()
	if shot == "join_lost":
		MainMenu.show_notice_next(CoopTexts.reason_text(NetProtocol.REASON_CLOSED))
	var menu: MainMenu = (load(MENU_SCENE) as PackedScene).instantiate() as MainMenu
	add_child(menu)
	if shot == "join_lost":
		return
	menu.show_screen(MainMenu.SCREEN_JOIN)
	var panel: JoinPanel = menu.join_panel
	panel.open("Ann", "192.168.1.20" if shot == "join_failed" else CODE)
	panel.focus_target().grab_focus()
	match shot:
		"join_loading":
			panel.set_joining(true)
			panel.set_progress(&"downloading", 0.57)
		"join_failed":
			panel.set_error(CoopTexts.join_failed_text(NetProtocol.REASON_UNREACHABLE, panel.address_field.text))
		"join_no_code":
			panel.set_error(CoopTexts.join_failed_text(NetProtocol.REASON_NO_CODE, panel.address_field.text))


func _menu_shot(state: GameState) -> void:
	_fake = FakeServer.new()
	_fake.state = state
	var pause: PauseMenu = _main.get("pause_menu") as PauseMenu
	pause.server = _fake
	pause.friends_panel.address_source = func() -> PackedStringArray: return PackedStringArray(ADDRESSES)
	pause.friends_panel.clipboard = func(_text: String) -> void: pass
	if shot == "friends_closed":
		GameSettings.settings.coop_name = "Pat"
	elif shot.begins_with("friends"):
		_fake.role = &"host"
		_fake.code_status = {
			"friends_open": {"state": &"ready", "code": CODE, "problem": &"", "seconds": 0.0},
			"friends_making": {"state": &"making", "code": "", "problem": &"", "seconds": 83.0},
			"friends_failed": {"state": &"failed", "code": "", "problem": TunnelProgram.BLOCKED, "seconds": 0.0},
			"friends_missing": {"state": &"failed", "code": "", "problem": TunnelProgram.MISSING, "seconds": 0.0},
		}[shot]
		_fake.players = [
			{"id": 1, "name": "Pat", "local": true, "stage": &"playing", "ping_ms": 0},
			{"id": 2, "name": "Ann", "local": false, "stage": &"playing", "ping_ms": 24},
			{"id": 3, "name": "WWWWWWWWWWWWWWWW", "local": false, "stage": &"playing", "ping_ms": 138},
			{"id": 4, "name": "Cat", "local": false, "stage": &"joining", "ping_ms": 0},
		]
	elif shot == "host_pause":
		_fake.role = &"host"
	else:
		_fake.role = &"client"
		_fake.current_world_slug = ""
	pause.pause()
	if shot.begins_with("friends"):
		pause.show_screen(PauseMenu.SCREEN_FRIENDS)


## The world of `shot`, before the game scene reads it.
func _stage(state: GameState) -> void:
	var spawn: Vector2i = state.world.map.spawn_tile
	_clear(state, Rect2i(spawn - Vector2i(9, 6), Vector2i(19, 13)))
	state.clock.tick_in_day = ClockState.ticks_at(12, 0)
	var me: PlayerState = state.players[1]
	me.name = "Pat"
	_place(me, spawn, Vector2i.DOWN)
	match shot:
		"party", "friends_closed", "friends_open", "friends_making", "friends_failed", "friends_missing", "host_pause", "client_pause":
			_friend(state, 2, "Ann", spawn + Vector2i(-4, 1), Vector2i.RIGHT, &"iron_sword")
			_friend(state, 3, "Ben", spawn + Vector2i(4, -1), Vector2i.LEFT, &"stone_axe")
			if shot == "party":
				_friend(state, 4, "Cat", spawn + Vector2i(3, 3), Vector2i.DOWN, &"bow")
		"crowd":
			_friend(state, 2, "WWWWWWWWWWWWWWWW", spawn + Vector2i(-1, 0), Vector2i.RIGHT, &"")
			_friend(state, 3, "Benjamin Miller", spawn + Vector2i(1, 0), Vector2i.LEFT, &"")
			_friend(state, 4, "Cat", spawn + Vector2i(1, -1), Vector2i.DOWN, &"")
		"names":
			_friend(state, 2, "Zo\u00eb \u0141ukasz", spawn + Vector2i(-3, 1), Vector2i.RIGHT, &"")
			_friend(state, 3, "\u592a\u90ce", spawn + Vector2i(3, 1), Vector2i.LEFT, &"")
			_friend(state, 4, "\u0421\u0430\u0448\u0430", spawn + Vector2i(0, 3), Vector2i.DOWN, &"")
		"bed":
			state.clock.tick_in_day = ClockState.ticks_at(23, 0)
			state.world.structures[spawn + Vector2i(-3, -1)] = WorldState.make_structure_entry(&"campfire")
			_friend(state, 2, "Ann", spawn + Vector2i(3, 0), Vector2i.DOWN, &"")
			_friend(state, 3, "Ben", spawn + Vector2i(-2, 1), Vector2i.UP, &"")
			for id: int in [1, 2]:
				var bed: Vector2i = MapModel.feet_tile(state.players[id].position) + Vector2i(1, 0)
				state.world.structures[bed] = WorldState.make_structure_entry(&"bed")
				state.players[id].bed_tile = bed
				state.players[id].facing = Vector2i.RIGHT
		"map":
			for npc_id: StringName in ContentDB.npc_ids():
				me.found_npcs[npc_id] = true
			_friend(state, 2, "Ann", spawn + Vector2i(-50, 36), Vector2i.DOWN, &"")
			_friend(state, 3, "WWWWWWWWWWWWWWWW", spawn + Vector2i(26, 14), Vector2i.DOWN, &"")
			_friend(state, 4, "Ben", spawn + Vector2i(4, -40), Vector2i.DOWN, &"")


func _process(_delta: float) -> void:
	if _main == null:
		return
	_frames += 1
	match shot:
		"party":
			# Everybody is in the middle of something when the capture comes.
			if _frames % 12 == 1:
				GameServer.attack_swung.emit(2, Vector2.RIGHT, &"iron_sword", false)
				GameServer.node_hit.emit(3, GameServer.state.world.map.spawn_tile + Vector2i(3, -1), &"oak_tree", 1, 5)
				GameServer.attack_swung.emit(4, Vector2.DOWN, &"bow", true)
		"bed":
			for id: int in [1, 2]:
				GameServer.state.players[id].sleeping = true
		"map":
			var panels: PanelManager = _main.get("panels") as PanelManager
			if not _staged and _frames > 2:
				_staged = true
				panels.open(PanelRules.MAP)


func _friend(state: GameState, id: int, player_name: String, tile: Vector2i, facing: Vector2i, tool: StringName) -> void:
	var player: PlayerState = PlayerState.from_dict(state.players[1].to_dict())
	player.id = id
	player.name = player_name
	if not tool.is_empty():
		player.inventory.set_slot(0, ItemStack.new(tool, 1))
	state.players[id] = player
	_place(player, tile, facing)


func _place(player: PlayerState, tile: Vector2i, facing: Vector2i) -> void:
	player.position = DevPaths.stand_position(tile)
	player.facing = facing


func _clear(state: GameState, area: Rect2i) -> void:
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			if state.world.map.nodes.has(Vector2i(x, y)):
				state.world.removed_nodes[Vector2i(x, y)] = true


## Removes the NO_SYSTEMS from the running simulation (as combat_sandbox.gd does).
func _remove_systems() -> void:
	var sim: Simulation = GameServer.get("_sim") as Simulation
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if NO_SYSTEMS.has(StringName(str(entry.get("class")))):
			sim.remove_system(load(str(entry.get("path"))) as Script)

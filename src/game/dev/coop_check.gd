extends Node
## Dev check (task 27b): co-op as two players see it. Starts a second windowed game and
## plays both through their real menus and scenes with input events: this window is the host
## "Pat" (mouse in the menus), the other one the friend "Ann" (keyboard in the menus). Run
## from the project root (windows, so not --headless; about 50 s):
##   tools/godot.sh --path . res://src/game/dev/coop_check.tscn
##   tools/godot.sh --path . res://src/game/dev/coop_check.tscn -- --shots
## --shots also writes docs/screenshots/task27b_*_host.png and *_friend.png (+ _3x) of the
## same tick on both screens. Everything is on 127.0.0.1 and in a temporary folder (worlds,
## settings, player tokens; deleted at the end); the clipboard is not touched and the sound
## is off. Port NetProtocol.DEFAULT_PORT has to be free.
##
## Order: Ann tries to join too early, cancels, types a bad address; Pat makes a world, a
## camp is put into it, he opens it to friends (address rows, Copy); Ann joins; both walk and
## watch each other; Ann opens the chest, takes an axe, a sword and torches; chops a tree;
## both fight a slime; Ann places a torch; Ann goes to bed, gets up again, then both sleep
## through the night; the map; Ann leaves, joins again as the same character; Pat closes the
## world (question first), Ann reads why in her menu; he opens it again, she joins again, and
## he saves and quits to the menu (question again).
##
## The two tell each other how far they are with empty files in the folder (_tell /
## _hear); everything else goes through the game. One line per check; exit code 0 when all pass.

const MENU_SCENE: String = "res://src/game/menu/main_menu.tscn"
const SELF_SCENE: String = "res://src/game/dev/coop_check.tscn"
const SHOT_DIR: String = "res://docs/screenshots"
const WINDOW: Vector2i = Vector2i(960, 540)
const WAIT_SECONDS: float = 20.0
const HOST: String = "host"
const FRIEND: String = "friend"
const HOST_ID: int = 1
const FRIEND_ID: int = 2
## The camp, relative to the spawn tile.
const CHEST: Vector2i = Vector2i(-3, -3)
const BED_HOST: Vector2i = Vector2i(5, -2)
const BED_FRIEND: Vector2i = Vector2i(5, 2)
const SLIME: Vector2i = Vector2i(2, -6)
## More than a slime has, so that both get to hit it.
const SLIME_HP: int = 110
const CHEST_ITEMS: Array[Array] = [[&"iron_axe", 1], [&"iron_sword", 1], [&"torch", 5]]
const NO_SYSTEMS: Array[StringName] = [&"SpawnSystem"]

var role: String = HOST
var folder: String = ""
var _failures: int = 0
var _lines: Array[String] = []
var _started: int = 0
var _pid: int = 0
var _shots: bool = false
var _game: Node = null
var _copied: Array[String] = []
var _held: Array[StringName] = []
## Watching the other player walk: its drawn positions and when.
var _watch_id: int = 0
var _watched: PackedVector2Array = PackedVector2Array()
var _watched_usec: PackedInt64Array = PackedInt64Array()
var _walk_seen: bool = false
var _events: Array[String] = []
var _reasons: Array[StringName] = []


func _enter_tree() -> void:
	GameServer.autostart = false


func _ready() -> void:
	_started = Time.get_ticks_msec()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--folder="):
			role = FRIEND
			folder = arg.trim_prefix("--folder=")
		elif arg == "--shots":
			_shots = true
	if role == HOST:
		folder = OS.get_temp_dir().path_join("pat_coop_check_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	GameServer.store = SaveStore.new(folder.path_join(role + "_worlds"))
	GameServer.token_path = folder.path_join(role + "_token.bin")
	GameServer.host_address = "127.0.0.1"
	GameServer.make_friend_codes = false
	GameSettings.path = folder.path_join(role + "_settings.cfg")
	var settings: SettingsModel = SettingsModel.new()
	settings.master_volume = 0.0
	GameSettings.update(settings)
	get_window().size = WINDOW
	get_window().title = "Co-op check: %s" % role
	GameServer.event.connect(_on_event)
	GameServer.connection_lost.connect(_on_connection_lost)
	if role == HOST:
		var arguments: Array[String] = ["--path", ProjectSettings.globalize_path("res://"), "--log-file",
				folder.path_join("friend.log"), "--resolution", "%dx%d" % [WINDOW.x, WINDOW.y], SELF_SCENE,
				"--", "--folder=" + folder]
		if _shots:
			arguments.append("--shots")
		_pid = OS.create_process(OS.get_executable_path(), arguments)
	_run.call_deferred()


func _run() -> void:
	var menu: MainMenu = (load(MENU_SCENE) as PackedScene).instantiate() as MainMenu
	get_tree().root.add_child(menu)
	get_tree().current_scene = menu
	await _frames(3)
	if role == HOST:
		await _host(menu)
		await _finish_host()
	else:
		await _friend(menu)
		_finish_friend()


# --- The host ----------------------------------------------------------------------------

func _host(menu: MainMenu) -> void:
	_click(menu.main_panel.buttons[MainMenuPanel.ACTION_NEW_WORLD])
	await _frames(2)
	_type("42", menu.new_world_panel.seed_field)
	await _frames(1)
	_click(menu.new_world_panel.create_button)
	if not await _until(func() -> bool: return _scene_game() != null, "the new world starts"):
		return
	_enter()
	_stage_camp()
	await _frames(3)
	var pause: PauseMenu = _game.get("pause_menu")
	var others: RemotePlayersView = _game.get("others")
	var hud: Hud = _game.get("hud")
	_check(others.count() == 0 and not hud.coop_message.visible, "alone: no other players, no co-op line")

	# Opening the world, by mouse.
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(pause.title_label.text == "Paused" and pause.buttons[PauseMenu.ACTION_FRIENDS].text == "Open to friends",
			"pause menu alone: \"Paused\", \"Open to friends\"")
	_click(pause.buttons[PauseMenu.ACTION_FRIENDS])
	await _frames(2)
	var panel: FriendsPanel = pause.friends_panel
	panel.address_source = func() -> PackedStringArray: return PackedStringArray(["100.101.102.103", "192.168.1.20"])
	panel.clipboard = func(text: String) -> void: _copied.append(text)
	panel.name_field.clear()
	_type("Pat", panel.name_field)
	await _frames(1)
	await _hear("typed_bad_address")
	_click(panel.open_button)
	await _frames(2)
	if not _check(GameServer.role == GameServer.ROLE_HOST, "Open world: the world is open (%s)"
			% ("yes" if panel.error_label.text.is_empty() else panel.error_label.text)):
		return
	_check(panel.addresses.size() == 2 and panel.copy_button(1) != null, "two addresses to choose from")
	_click(panel.copy_button(1))
	await _frames(1)
	_check(_copied == (["192.168.1.20"] as Array[String]) and panel.copy_button(1).text == "Copied",
			"Copy copies the address of its row")
	_tell("open")
	if not await _until(func() -> bool: return GameServer.state.players.has(FRIEND_ID), "Ann joins"):
		return
	await _frames(3)
	_check(panel.player_line(FRIEND_ID) != null and panel.player_line(FRIEND_ID).name_label.text == "Ann",
			"Ann is in the player list by herself")
	_key(KEY_ESCAPE)
	await _frames(1)
	_check(pause.title_label.text == "Menu" and pause.running_label.visible, "the pause menu says the world runs on")
	var tick: int = GameServer.state.tick
	await _seconds(0.3)
	_check(GameServer.state.tick > tick, "and it does")
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(hud.coop_message.lines().has("Ann joined"), "\"Ann joined\"")

	# Seeing each other walk.
	var ann: RemotePlayerView = others.view_of(FRIEND_ID)
	_check(ann != null and ann.visual.sheet_id == &"player_red" and ann.label.visible and ann.label.text == "Ann",
			"Ann stands there in red with her name")
	_watch(FRIEND_ID)
	_tell("walk_friend")
	await _hear("walked")
	_check_walk("Ann")
	await _hear("watching")
	await _walk_to(_spawn() + Vector2i(4, 0))
	await _walk_to(_spawn() + Vector2i(1, 0))
	_tell("walked_host")

	# Her chest, tree and torch, seen from here.
	await _hear("chest_open")
	_check((_game.get("panels") as PanelManager).open_panel() == PanelRules.NONE, "Ann's chest opens no panel here")
	await _hear("chopping")
	await _until(func() -> bool: return ann.visual.get_action() != &"", "Ann's swings show here")
	await _hear("chopped")
	_check(_events.has("node_hit 2"), "her hits on the tree arrived")

	# The slime, together.
	(_game.get("controller") as PlayerController).aim_override_enabled = true
	_key(KEY_1)
	await _fight()
	_check(not _slime_alive(), "the slime is dead here")
	await _walk_to(_spawn() + Vector2i(3, -1))
	_tell("out_of_the_way")
	await _hear("placed")
	var torch: Vector2i = _spawn() + Vector2i(1, 4)
	_check((_game.get("world_view") as WorldView).structure_sprite(torch) != null, "Ann's torch stands here")

	# Bed: she waits, gets up, then both.
	await _hear("in_bed")
	await _until(func() -> bool: return hud.coop_message.lines().has("1/2 in bed"), "\"1/2 in bed\"")
	_check(ann.sleep_bubble.visible, "Ann shows z z")
	_check(not hud.coop_message.lines().has(CoopTexts.GET_UP_HINT), "no hint for who is awake")
	await _shot("bed")
	_tell("saw_bed")
	await _until(func() -> bool: return not ann.sleep_bubble.visible and hud.coop_message.lines().is_empty(),
			"she got up: no z z, no line")
	await _walk_to(_spawn() + BED_HOST + Vector2i(-1, 0))
	await _face(&"move_right")
	_tell("at_bed")
	await _hear("in_bed_again")
	_key_action(&"interact")
	await _until(func() -> bool: return GameServer.state.clock.day == 2, "both in bed: the next morning")
	await _hear("morning")

	# She leaves and comes back.
	await _until(func() -> bool: return not GameServer.state.players.has(FRIEND_ID), "Ann leaves")
	await _frames(3)
	_check(others.count() == 0 and hud.coop_message.lines().has("Ann left"), "gone, and \"Ann left\"")
	await _until(func() -> bool: return GameServer.state.players.has(FRIEND_ID), "Ann comes back as the same player")
	await _hear("back")
	_check(others.view_of(FRIEND_ID) != null, "and is seen again")

	# Closing, by keyboard.
	_key(KEY_ESCAPE)
	await _frames(2)
	await _choose(pause.buttons[PauseMenu.ACTION_FRIENDS])
	await _choose(panel.close_button)
	_check(pause.confirm.is_asking(), "closing with Ann inside asks first")
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(not pause.confirm.is_asking() and GameServer.role == GameServer.ROLE_HOST and pause.is_open(),
			"Esc: not closed, still in the menu")
	await _choose(panel.close_button)
	await _choose(pause.confirm.confirm_button)
	_check(GameServer.role == GameServer.ROLE_OFFLINE and panel.title.text == "Open to friends", "closed")
	await _hear("read_why")
	_key(KEY_ESCAPE)
	await _frames(2)
	tick = GameServer.state.tick
	await _seconds(0.2)
	_check(pause.title_label.text == "Paused" and GameServer.state.tick == tick, "alone again the menu pauses the world")

	# Quitting with a friend inside.
	await _choose(pause.buttons[PauseMenu.ACTION_FRIENDS])
	_check(panel.name_field.text == "Pat", "his name is remembered")
	await _choose(panel.open_button)
	_tell("open_again")
	await _until(func() -> bool: return GameServer.state.players.has(FRIEND_ID), "open again, Ann joins")
	await _hear("back_again")
	_key(KEY_ESCAPE)
	await _frames(2)
	await _choose(pause.buttons[PauseMenu.ACTION_QUIT_TO_MENU])
	_check(pause.confirm.is_asking() and pause.confirm.text_label.text.replace("\n", " ")
			== "Your friends will be disconnected.", "quitting asks: \"Your friends will be disconnected.\"")
	await _choose(pause.confirm.confirm_button)
	await _until(func() -> bool: return _scene_menu() != null, "saved and back in the main menu")
	_check(GameServer.store.list_worlds().size() == 1, "the world is saved")


## A camp at the spawn point: chest, beds, one tree, one slime, dusk. Written straight into
## the state before the world is opened (dev only: views never do this).
func _stage_camp() -> void:
	var state: GameState = GameServer.state
	var sim: Simulation = GameServer.get("_sim") as Simulation
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if NO_SYSTEMS.has(StringName(str(entry.get("class")))):
			sim.remove_system(load(str(entry.get("path"))) as Script)
	var spawn: Vector2i = _spawn()
	var tree: Vector2i = _tree()
	for y: int in range(-7, 10):
		for x: int in range(-10, 11):
			var tile: Vector2i = spawn + Vector2i(x, y)
			if state.world.map.nodes.has(tile) and tile != tree:
				state.world.removed_nodes[tile] = true
	state.world.structures[spawn + CHEST] = WorldState.make_structure_entry(&"chest")
	for i: int in CHEST_ITEMS.size():
		state.world.container_at(spawn + CHEST).set_slot(i, ItemStack.new(CHEST_ITEMS[i][0], CHEST_ITEMS[i][1]))
	for bed: Vector2i in [BED_HOST, BED_FRIEND]:
		state.world.structures[spawn + bed] = WorldState.make_structure_entry(&"bed")
	state.players[HOST_ID].inventory.set_slot(0, ItemStack.new(&"stone_sword", 1))
	state.players[HOST_ID].position = DevPaths.stand_position(spawn + Vector2i(1, 0))
	(_game.get("controller") as PlayerController).sync_from_state()
	(_game.get("hud") as Hud).rebind()
	state.clock.tick_in_day = ClockState.ticks_at(19, 30)
	var at: Vector2 = DevPaths.stand_position(spawn + SLIME)
	var slime: EntityState = Enemies.spawn(state, &"slime", at)
	EnemyAI.init_ai(slime, at, 0, RandomNumberGenerator.new(), 0)
	slime.hp = SLIME_HP
	var world_view: WorldView = _game.get("world_view")
	world_view.build_world(state.world)


func _finish_host() -> void:
	var deadline: int = Time.get_ticks_msec() + 8000
	while OS.is_process_running(_pid) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if OS.is_process_running(_pid):
		OS.kill(_pid)
		_check(false, "Ann's window closes by itself")
	var theirs: String = FileAccess.get_file_as_string(folder.path_join("friend.txt"))
	if not theirs.contains("done"):
		_check(false, "Ann got to the end")
		print(FileAccess.get_file_as_string(folder.path_join("friend.log")).right(3000))
	print("--- Ann's window")
	for line: String in theirs.split("\n", false):
		if line != "done":
			print(line)
		if line.begins_with("FAIL"):
			_failures += 1
	_remove(folder)
	print("coop_check: %s (%d failed, %.0f s)" % ["PASS" if _failures == 0 else "FAIL", _failures,
			float(Time.get_ticks_msec() - _started) / 1000.0])
	get_tree().quit(0 if _failures == 0 else 1)


# --- The friend --------------------------------------------------------------------------

func _friend(menu: MainMenu) -> void:
	# Too early: nobody answers; cancelled. Keyboard only.
	await _choose(menu.main_panel.buttons[MainMenuPanel.ACTION_JOIN])
	var join: JoinPanel = menu.join_panel
	_check(menu.screen == MainMenu.SCREEN_JOIN and join.name_field.has_focus(), "Join Game opens on the empty name")
	_type("Ann")
	_key(KEY_TAB)
	await _frames(1)
	_check(join.address_field.has_focus(), "Tab goes to the address")
	_type("127.0.0.1")
	_key(KEY_ENTER)
	await _frames(3)
	_check(join.is_joining() and join.status_label.text == "Connecting..." and join.back_button.text == "Cancel"
			and not join.name_field.editable, "Enter joins: \"Connecting...\", Cancel, fields off")
	_check(_scene_menu() != null, "still the menu, no game scene")
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(not join.is_joining() and join.address_field.text == "127.0.0.1" and join.status_label.text.is_empty()
			and GameServer.role == GameServer.ROLE_OFFLINE, "Esc cancels, the fields stay")
	await _choose(join.address_field)
	join.address_field.clear()
	_type("127.0.0.1 x")
	_key(KEY_ENTER)
	await _frames(2)
	_check(join.status_label.text.replace("\n", " ") == "That address does not look right."
			and join.address_field.text == "127.0.0.1 x", "a bad address is said at once")
	join.address_field.clear()
	_type("127.0.0.1")
	_tell("typed_bad_address")
	await _hear("open")
	_key(KEY_ENTER)
	var seen: Array[String] = []
	while _scene_game() == null and _age() < 60.0 and not join.status_label.theme_type_variation == &"LabelWarning":
		if is_instance_valid(join) and not seen.has(join.status_label.text):
			seen.append(join.status_label.text)
		await get_tree().process_frame
		if not is_instance_valid(join):
			break
	if not await _until(func() -> bool: return _scene_game() != null, "joined: the game scene (%s)" % ", ".join(seen)):
		return
	_enter()
	await _frames(3)
	_check(GameServer.local_player_id == FRIEND_ID and GameServer.role == GameServer.ROLE_CLIENT, "she is player 2")
	var others: RemotePlayersView = _game.get("others")
	var hud: Hud = _game.get("hud")
	var panels: PanelManager = _game.get("panels")
	var controller: PlayerController = _game.get("controller")
	var pat: RemotePlayerView = others.view_of(HOST_ID)
	_check(pat != null and pat.visual.sheet_id == &"player" and pat.label.text == "Pat"
			and (_game.get("player_view") as PlayerView).visual.sheet_id == &"player_red",
			"she sees Pat in blue and is red herself")
	await _hear("walk_friend")
	controller.aim_override_enabled = true
	await _walk_to(_spawn() + Vector2i(-4, 1))
	await _walk_to(_spawn() + CHEST + Vector2i(0, 1))
	_tell("walked")
	_watch(HOST_ID)
	_tell("watching")
	await _hear("walked_host")
	_check_walk("Pat")

	# The chest.
	await _face(&"move_up")
	_key_action(&"interact")
	await _until(func() -> bool: return panels.open_panel() == PanelRules.CHEST, "the chest opens")
	_tell("chest_open")
	for i: int in CHEST_ITEMS.size():
		panels.begin_drag(panels.chest_panel.chest_grid.slots[i].ref)
		panels.finish_drag(_own_slot(panels.chest_panel, i).get_global_rect().get_center())
	await _until(func() -> bool: return _has_all_items(), "axe, sword and torches dragged into the hotbar")
	await _seconds(0.4)
	_key(KEY_ESCAPE)
	await _frames(2)

	# The tree.
	_key(KEY_1)
	await _seconds(0.3)
	var tree: Vector2i = _tree()
	await _walk_next_to(tree)
	controller.aim_override = Vector2(tree * 16) + Vector2(8, 8)
	_tell("chopping")
	_hold(&"attack")
	await _until(func() -> bool: return GameServer.state.world.is_node_depleted(tree), "the tree falls")
	_release()
	_tell("chopped")

	# The slime.
	_key(KEY_2)
	await _seconds(0.3)
	await _fight()
	_check(not _slime_alive(), "the slime is dead")

	# A torch.
	var torch: Vector2i = _spawn() + Vector2i(1, 4)
	await _hear("out_of_the_way")
	await _walk_to(torch + Vector2i(-1, 0))
	_key(KEY_3)
	await _seconds(0.3)
	controller.aim_override = Vector2(torch * 16) + Vector2(8, 8)
	await _face(&"move_right")
	_key_action(&"attack")
	await _until(func() -> bool: return (_game.get("world_view") as WorldView).structure_sprite(torch) != null,
			"her torch stands")
	await _seconds(0.2)
	_tell("placed")

	# Bed.
	await _walk_to(_spawn() + BED_FRIEND + Vector2i(-1, 0))
	await _face(&"move_right")
	_key_action(&"interact")
	await _until(func() -> bool: return hud.coop_message.lines() == (["1/2 in bed", "Move to get up"] as Array[String]),
			"in bed: \"1/2 in bed\", \"Move to get up\"")
	_check((_game.get("player_view") as PlayerView).sleep_bubble.visible and not hud.prompt.visible,
			"z z over the own head, no \"Sleep\" prompt")
	_tell("in_bed")
	await _shot("bed")
	await _hear("saw_bed")
	await _walk_to(_spawn() + BED_FRIEND + Vector2i(-2, 0))
	await _until(func() -> bool: return hud.coop_message.lines().is_empty(), "moving got her up")
	await _walk_to(_spawn() + BED_FRIEND + Vector2i(-1, 0))
	await _face(&"move_right")
	await _hear("at_bed")
	_key_action(&"interact")
	await _until(func() -> bool: return _me().sleeping, "in bed again")
	_tell("in_bed_again")
	await _until(func() -> bool: return GameServer.state.clock.day == 2 and not _me().sleeping, "the next morning")
	_tell("morning")

	# The map.
	_key(KEY_M)
	await _frames(3)
	var rows: Array[String] = []
	for row: Dictionary in panels.map_panel.legend():
		rows.append(str(row["label"]))
	_check(rows.slice(0, 2) == (["You", "Pat"] as Array[String]), "the map shows Pat")
	_key(KEY_M)
	await _frames(2)

	# Leaving by keyboard and coming back.
	_key(KEY_ESCAPE)
	await _frames(2)
	var pause: PauseMenu = _game.get("pause_menu")
	_check(not pause.buttons[PauseMenu.ACTION_SAVE].visible and pause.title_label.text == "Menu", "her menu has no Save")
	await _choose(pause.buttons[PauseMenu.ACTION_QUIT_TO_MENU])
	if not await _until(func() -> bool: return _scene_menu() != null, "Leave game: the main menu"):
		return
	menu = _scene_menu()
	await _frames(2)
	_check(GameServer.state == null and GameServer.store.list_worlds().is_empty(), "nothing was saved here")
	_check(_notice(menu).is_empty(), "no message after leaving by oneself")
	await _seconds(0.5)
	_click(menu.main_panel.buttons[MainMenuPanel.ACTION_JOIN])
	await _frames(2)
	_check(menu.join_panel.name_field.text == "Ann" and menu.join_panel.address_field.text == "127.0.0.1",
			"name and address are remembered")
	_click(menu.join_panel.join_button)
	if not await _until(func() -> bool: return _scene_game() != null, "joined again"):
		return
	_enter()
	await _frames(3)
	_check(GameServer.local_player_id == FRIEND_ID and _me().inventory.count_of(&"iron_axe") == 1,
			"the same character with her axe")
	_tell("back")

	# The host closes the world.
	if not await _until(func() -> bool: return _scene_menu() != null, "Pat closes the world: the main menu"):
		return
	menu = _scene_menu()
	await _frames(3)
	_check(_reasons == ([&"closed"] as Array[StringName]) and _notice(menu).replace("\n", " ") == "The host closed the world.",
			"her menu says why: \"%s\"" % _notice(menu))
	await _seconds(0.4)
	_tell("read_why")

	# And once more, until he quits.
	await _hear("open_again")
	_click(menu.main_panel.buttons[MainMenuPanel.ACTION_JOIN])
	await _frames(2)
	_click(menu.join_panel.join_button)
	if not await _until(func() -> bool: return _scene_game() != null, "joined a third time"):
		return
	_enter()
	await _frames(3)
	_tell("back_again")
	await _until(func() -> bool: return _scene_menu() != null, "Pat quits: the main menu")
	await _frames(3)
	_check(_reasons.size() == 2 and _reasons[1] == &"closed", "with the reason again")


func _finish_friend() -> void:
	_lines.append("done")
	var file: FileAccess = FileAccess.open(folder.path_join("friend.txt"), FileAccess.WRITE)
	file.store_string("\n".join(_lines))
	file.close()
	get_tree().quit(0)


# --- Playing -----------------------------------------------------------------------------

## The slot of the chest panel that shows the own slot `index`.
func _own_slot(panel: ChestPanel, index: int) -> PanelSlot:
	for slot: PanelSlot in panel.player_grid.slots:
		if slot.ref.index == index:
			return slot
	return null


func _has_all_items() -> bool:
	for i: int in CHEST_ITEMS.size():
		var stack: ItemStack = _me().inventory.get_slot(i)
		if stack == null or stack.item_id != CHEST_ITEMS[i][0]:
			return false
	return true


func _spawn() -> Vector2i:
	return GameServer.state.world.map.spawn_tile


func _me() -> PlayerState:
	return GameServer.state.players[GameServer.local_player_id]


## The tree of the camp: the one nearest to the tile left of the camp. The same on both sides.
func _tree() -> Vector2i:
	var map: WorldMap = GameServer.state.world.map
	var near: Vector2i = _spawn() + Vector2i(-7, 1)
	var best: Vector2i = near
	var best_distance: int = 1 << 30
	for tile: Vector2i in map.nodes:
		var def: NodeDef = ContentDB.node(map.nodes[tile])
		var distance: int = (tile - near).length_squared()
		if def != null and def.tool_kind == &"axe" and distance < best_distance:
			best = tile
			best_distance = distance
	return best


func _slime_alive() -> bool:
	for id: int in GameServer.state.entities:
		if GameServer.state.entities[id].kind == EntityState.KIND_ENEMY:
			return true
	return false


func _slime_position() -> Vector2:
	for id: int in GameServer.state.entities:
		if GameServer.state.entities[id].kind == EntityState.KIND_ENEMY:
			return GameServer.state.entities[id].position
	return Vector2.INF


## Walks up to the slime, waits for the other one and swings until it is dead. The swings
## are photographed.
func _fight() -> void:
	var controller: PlayerController = _game.get("controller")
	_tell("fighting")
	await _hear("fighting")
	var in_reach: bool = false
	var shot_taken: Array[bool] = [not _shots]
	var other_there: String = folder.path_join("%s.in_reach" % _other())
	var end: float = _age() + WAIT_SECONDS
	while _slime_alive() and _age() < end:
		var at: Vector2 = _slime_position()
		controller.aim_override = at - Vector2(0, 5)
		# Pat stands on its right, Ann on its left.
		var way: Vector2 = at + Vector2(18 if role == HOST else -18, 0) - controller.predicted
		_release()
		if way.length() > 5.0:
			var along_x: bool = absf(way.x) > absf(way.y)
			if along_x:
				_hold(&"move_right" if way.x > 0.0 else &"move_left")
			else:
				_hold(&"move_down" if way.y > 0.0 else &"move_up")
		else:
			if not in_reach:
				in_reach = true
				_tell("in_reach")
				_shoot_fight(shot_taken)
			if FileAccess.file_exists(other_there):
				_hold(&"attack")
		await get_tree().process_frame
	_release()
	while not shot_taken[0] and _age() < end:
		await get_tree().process_frame
	await _seconds(0.3)


func _shoot_fight(taken: Array[bool]) -> void:
	await _shot("fight")
	taken[0] = true


func _walk_next_to(tile: Vector2i) -> void:
	await _walk(func(t: Vector2i) -> bool: return absi(t.x - tile.x) + absi(t.y - tile.y) == 1)
	var d: Vector2i = tile - MapModel.feet_tile((_game.get("controller") as PlayerController).predicted)
	await _face(&"move_right" if d.x > 0 else &"move_left" if d.x < 0 else &"move_down" if d.y > 0 else &"move_up")


func _walk_to(tile: Vector2i) -> void:
	await _walk(func(t: Vector2i) -> bool: return t == tile)


func _walk(is_goal: Callable) -> void:
	var controller: PlayerController = _game.get("controller")
	var path: Array[Vector2i] = DevPaths.plan(GameServer.state, MapModel.feet_tile(controller.predicted), is_goal)
	if path.is_empty():
		_check(false, "a way to walk")
		return
	var index: int = 0
	var end: float = _age() + WAIT_SECONDS
	while _age() < end:
		var step: Array = DevPaths.steer(path, index, controller.predicted)
		index = step[1]
		_release()
		if StringName(step[0]).is_empty():
			return
		_hold(step[0])
		await get_tree().process_frame
	_check(false, "arrives where it walks to")


## Turns by a short push against what is there.
func _face(action: StringName) -> void:
	_hold(action)
	await _seconds(0.1)
	_release()
	await _seconds(0.15)


func _hold(action: StringName) -> void:
	_held = [action]
	Input.action_press(action)


func _release() -> void:
	for action: StringName in _held:
		Input.action_release(action)
	_held.clear()


## Records how player `id` is drawn from now on.
func _watch(id: int) -> void:
	_watch_id = id
	_watched.clear()
	_watched_usec.clear()
	_walk_seen = false


## The other one walked smoothly: small steps, no long stop between two of them.
func _check_walk(who: String) -> void:
	_watch_id = 0
	var way: float = 0.0
	var biggest: float = 0.0
	var longest_stop: int = 0
	var moved_at: int = 0
	var stops: Array[int] = []
	for i: int in range(1, _watched.size()):
		var step: float = _watched[i].distance_to(_watched[i - 1])
		way += step
		biggest = maxf(biggest, step)
		if step > 0.0:
			if moved_at > 0:
				stops.append(int(_watched_usec[i] - moved_at) / 1000)
			moved_at = _watched_usec[i]
	stops.sort()
	# The walk has turns and one stop between its two parts: the third longest pause counts.
	longest_stop = stops[-3] if stops.size() > 3 else 9999
	_check(way > 60.0 and _walk_seen, "%s walks over the screen (%d px, walk animation)" % [who, int(way)])
	_check(biggest <= 8.0 and longest_stop <= 120, "smoothly: steps up to %.1f px, pauses up to %d ms"
			% [biggest, longest_stop])


func _process(_delta: float) -> void:
	# A window that loses the focus lets go of every key.
	for action: StringName in _held:
		if not Input.is_action_pressed(action):
			Input.action_press(action)
	if _watch_id == 0 or _game == null or not is_instance_valid(_game):
		return
	var view: RemotePlayerView = (_game.get("others") as RemotePlayersView).view_of(_watch_id)
	if view != null:
		_watched.append(view.position)
		_watched_usec.append(Time.get_ticks_usec())
		_walk_seen = _walk_seen or str(view.visual.current_animation()).begins_with("walk")


func _on_connection_lost(reason: StringName) -> void:
	_reasons.append(reason)


func _on_event(e: GameEvent) -> void:
	_events.append("%s %d" % [e.type, e.player_id])


# --- Both together -----------------------------------------------------------------------

func _other() -> String:
	return FRIEND if role == HOST else HOST


func _tell(what: String) -> void:
	var file: FileAccess = FileAccess.open(folder.path_join("%s.%s" % [role, what]), FileAccess.WRITE)
	file.store_string(str(GameServer.state.tick if GameServer.state != null else 0))
	file.close()


## Waits until the other one told `what`.
func _hear(what: String) -> bool:
	var path: String = folder.path_join("%s.%s" % [_other(), what])
	var end: float = _age() + 2.0 * WAIT_SECONDS
	while _age() < end:
		if FileAccess.file_exists(path) and FileAccess.get_file_as_string(path) != "":
			return true
		await get_tree().process_frame
	_check(false, "%s says \"%s\"" % [_other(), what])
	return false


## The picture of the same tick on both screens: the later of the two ticks at which each was
## ready, plus a few.
func _shot(shot_name: String) -> void:
	if not _shots:
		return
	_tell("shot_" + shot_name)
	if not await _hear("shot_" + shot_name):
		return
	var tick: int = 0
	for who: String in [HOST, FRIEND]:
		tick = maxi(tick, FileAccess.get_file_as_string(folder.path_join("%s.shot_%s" % [who, shot_name])).to_int() + 12)
	while GameServer.state != null and GameServer.state.tick < tick:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var stem: String = ProjectSettings.globalize_path("%s/task27b_%s_%s" % [SHOT_DIR, shot_name, role])
	image.save_png(stem + ".png")
	image.resize(image.get_width() * 3, image.get_height() * 3, Image.INTERPOLATE_NEAREST)
	image.save_png(stem + "_3x.png")


# --- Input and waiting -------------------------------------------------------------------

func _scene_game() -> Node:
	var scene: Node = get_tree().current_scene
	return scene if scene != null and scene.get("pause_menu") != null and scene.is_node_ready() else null


func _scene_menu() -> MainMenu:
	var scene: MainMenu = get_tree().current_scene as MainMenu
	return scene if scene != null and scene.main_panel != null else null


func _enter() -> void:
	_game = _scene_game()


## The menu's status line; "" while it is hidden.
func _notice(menu: MainMenu) -> String:
	return menu.status.label.text if menu.status.visible else ""


## Moves the keyboard focus to `control` with Down (and Tab), then presses Enter on a button.
func _choose(control: Control) -> void:
	for key: Key in [KEY_DOWN, KEY_TAB]:
		for i: int in 14:
			if control.has_focus():
				break
			_key(key)
			await _frames(1)
	if not _check(control.has_focus(), "the keyboard reaches %s" % control.name, true):
		return
	if control is Button:
		_key(KEY_ENTER)
	await _frames(3)


func _click(control: Control) -> void:
	if control == null or not control.is_visible_in_tree():
		_check(false, "click target %s visible" % ("null" if control == null else str(control.name)))
		return
	var at: Vector2 = control.get_global_rect().get_center().floor()
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion, true)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		get_viewport().push_input(event, true)


func _key(keycode: Key, unicode: int = 0) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.unicode = unicode if pressed else 0
		event.pressed = pressed
		get_viewport().push_input(event, true)


## Presses and releases an action the way the controller sees a short key press.
func _key_action(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventAction = InputEventAction.new()
		event.action = action
		event.pressed = pressed
		get_viewport().push_input(event, true)


## Types `text` into the focused field, or into `field` after a click on it.
func _type(text: String, field: LineEdit = null) -> void:
	if field != null:
		_click(field)
	for c: String in text:
		_key(OS.find_keycode_from_string(c.to_upper()) if c != "." and c != " " else KEY_PERIOD if c == "." else KEY_SPACE,
				c.unicode_at(0))


func _until(done: Callable, what: String) -> bool:
	var end: float = _age() + WAIT_SECONDS
	while _age() < end:
		if done.call():
			return _check(true, what)
		await get_tree().process_frame
	return _check(false, what)


func _age() -> float:
	return float(Time.get_ticks_msec() - _started) / 1000.0


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


## Prints and counts a check; `quiet`: only when it fails.
func _check(ok: bool, what: String, quiet: bool = false) -> bool:
	if ok and quiet:
		return true
	var line: String = "%s %s" % ["ok  " if ok else "FAIL", what]
	_lines.append(line)
	print(line if role == HOST else "[Ann] " + line)
	if not ok:
		_failures += 1
	return ok


static func _remove(path: String) -> void:
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	for dir: String in DirAccess.get_directories_at(path):
		_remove(path.path_join(dir))
	DirAccess.remove_absolute(path)

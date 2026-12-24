extends TestCase
## Not run by run_tests.gd itself: see test_coop_scene.gd and run_scene_cases.gd.
## The real game scene (main.tscn) as the screen of a co-op client that is player 3 (task
## 27b): every view belongs to the own player, what happens to the others opens and shakes
## nothing here, and after a resync no view points at the old state. The GameServer autoload
## is the client, joined over 127.0.0.1 to a host in the same process (CoopFixture); frames
## are driven by hand.

const MAIN: PackedScene = preload("res://main.tscn")

var _coop: CoopFixture = null
var _main: Node = null
var _ann: Node = null
var _kept: Array = []


func before_each() -> void:
	_kept = [GameServer.autostart, GameServer.store, GameServer.token_path, GameServer.host_address]
	_coop = CoopFixture.new()
	GameServer.autostart = false
	GameServer.store = SaveStore.new(_coop.folder.path_join("worlds"))
	GameServer.token_path = _coop.folder.path_join("token_autoload.bin")
	GameServer.host_address = "127.0.0.1"
	_ann = _coop.join("Ann")
	_coop.friends.append(GameServer)
	GameServer.join("127.0.0.1", _coop.host.call("host_port"), "Ben")
	_coop.pump_until(func() -> bool: return GameServer.state != null)
	_main = MAIN.instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(_main)
	_frame()


func after_each() -> void:
	if _main != null:
		_main.free()
	MusicDeck.silence()
	GameServer.close_game()
	_coop.friends.erase(GameServer)
	_coop.close()
	GameServer.autostart = _kept[0]
	GameServer.store = _kept[1]
	GameServer.token_path = _kept[2]
	GameServer.host_address = _kept[3]


## A tick for everybody, then a frame of the game scene.
func _frame(ticks: int = 1) -> void:
	for i: int in ticks:
		_coop.pump()
		_main._process(CoopFixture.STEP)
		for child: Node in _main.get_children():
			if child is Hud or child is PanelManager or child is WorldFeedback or child is StructureFeedback:
				child._process(CoopFixture.STEP)


func _view(property: String) -> Object:
	return _main.get(property)


func test_every_view_shows_the_own_player() -> void:
	assert_eq(GameServer.local_player_id, 3)
	var hud: Hud = _view("hud")
	var panels: PanelManager = _view("panels")
	for property: String in ["controller", "ground_items", "panels", "feedback", "npcs_view", "audio", "hud", "others"]:
		assert_eq(_view(property).get("player_id"), 3, property)
	for panel: GamePanel in panels._panels():
		assert_eq(panel.player_id, 3, str(panel.name))
	assert_eq((_view("player_view") as PlayerView).shown_player_id(), 3)
	assert_eq((_view("combat_views") as CombatViews)._local_player_id(), 3)
	var others: RemotePlayersView = _view("others")
	assert_eq(others.count(), 2, "the host and Ann")
	assert_null(others.view_of(3), "not oneself")
	assert_eq(others.view_of(2).label.text, "Ann")
	assert_true(others.view_of(2).label.visible)
	assert_true(hud.predicting == _view("controller"), "the prompt follows the predicted player")


func test_colours_on_this_screen() -> void:
	var others: RemotePlayersView = _view("others")
	var own: PlayerView = _view("player_view")
	assert_eq(own.visual.sheet_id, &"player_green", "player 3")
	assert_eq(others.view_of(1).visual.sheet_id, &"player")
	assert_eq(others.view_of(2).visual.sheet_id, &"player_red")


## What happens to player 2, then (to be sure the check can see it) the same to player 3.
func test_the_others_events_open_and_shake_nothing_here() -> void:
	var panels: PanelManager = _view("panels")
	var hud: Hud = _view("hud")
	var combat: CombatViews = _view("combat_views")
	var tile: Vector2i = GameServer.state.world.map.spawn_tile
	for id: int in [2, 3]:
		var mine: bool = id == 3
		GameServer.command_rejected.emit(id, &"craft", "Missing ingredients")
		assert_eq(panels.toast.visible, mine, "rejection of player %d" % id)
		GameServer.level_up.emit(id, 4, 1)
		assert_eq(hud.level_toast.visible, mine, "level up of player %d" % id)
		GameServer.player_hit.emit(id, 5, 50, Vector2.ZERO, false)
		assert_eq(combat.shake.is_active(), mine, "hit on player %d" % id)
		GameServer.quest_completed.emit(id, ContentDB.quest_ids()[0], 10, {}, [])
		assert_eq(hud.quest_toast.visible, mine, "quest of player %d" % id)
		GameServer.quest_ready.emit(id, ContentDB.quest_ids()[0])
		var ping: bool = hud.quest_ping.visible
		if not mine:
			assert_false(ping, "quest ping of player %d" % id)
		var numbers: int = combat.numbers.entries().size()
		GameServer.xp_gained.emit(id, 12, "kill")
		assert_eq(combat.numbers.entries().size() - numbers, 1 if mine else 0, "xp of player %d" % id)
	for id: int in [1, 2]:
		GameServer.chest_opened.emit(id, tile)
		GameServer.dialogue_opened.emit(id, 1, &"hermit", &"start")
		GameServer.dialogue_node.emit(id, 1, &"hermit", &"start")
		GameServer.shop_opened.emit(id, 1, &"trader")
		assert_eq(panels.open_panel(), PanelRules.NONE, "chest, dialogue and shop of player %d" % id)
	panels.open(PanelRules.INVENTORY)
	GameServer.dialogue_closed.emit(2, 1)
	assert_eq(panels.open_panel(), PanelRules.INVENTORY, "and closes nothing")
	GameServer.hotbar_changed.emit(2, 5)
	assert_ne(hud.hotbar.selected(), 5, "player 2 picked slot 6, not this one")
	assert_false(hud.fainted_message.visible)


## What another player does shows on their view and not on the own one.
func test_the_others_actions_show_on_them() -> void:
	var others: RemotePlayersView = _view("others")
	var ann: RemotePlayerView = others.view_of(2)
	var own: PlayerView = _view("player_view")
	var tile: Vector2i = GameServer.state.world.map.spawn_tile
	var actions: Array[Callable] = [
		func() -> void: GameServer.attack_swung.emit(2, Vector2.RIGHT, &"iron_sword", false),
		func() -> void: GameServer.attack_swung.emit(2, Vector2.LEFT, &"bow", true),
		func() -> void: GameServer.node_hit.emit(2, tile, &"oak_tree", 1, 5),
		func() -> void: GameServer.gather_failed.emit(2, tile, "needs an axe"),
		func() -> void: GameServer.skill_used.emit(2, ContentDB.skill_ids()[0], 0, Vector2.RIGHT),
		func() -> void: GameServer.player_hit.emit(2, 5, 50, Vector2.ZERO, false),
	]
	for i: int in actions.size():
		ann.visual.stop_action()
		actions[i].call()
		assert_ne(ann.visual.get_action(), &"", "action %d shows on Ann" % i)
		assert_eq(own.visual.get_action(), &"", "action %d not on the own player" % i)
	assert_true(ann.visual.is_flashing(), "hurt flash")
	ann.visual.stop_action()
	GameServer.state.players[2].fainted = true
	GameServer.player_fainted.emit(2)
	others.update_views(GameServer.state)
	assert_false(ann.label.visible, "no name while fainted")
	GameServer.state.players[2].fainted = false
	GameServer.player_respawned.emit(2, GameServer.state.players[2].position)
	others.update_views(GameServer.state)
	assert_true(ann.label.visible, "the name is back after respawning")
	GameServer.state.players[2].sleeping = true
	others.update_views(GameServer.state)
	assert_true(ann.sleep_bubble.visible, "z z")
	assert_true(ann.label.position.y < ann.sleep_bubble.position.y, "the name above it")
	assert_false(own.sleep_bubble.visible)


## Smooth between ticks: halfway through a tick a friend is halfway between its last two
## positions, a far jump is not walked.
func test_others_move_between_ticks() -> void:
	var view: RemotePlayerView = RemotePlayerView.new(7)
	var player: PlayerState = PlayerState.new()
	player.position = Vector2(100, 100)
	view.push_state(player, 1)
	player.position = Vector2(108, 100)
	view.push_state(player, 1)
	assert_eq(view._step_position(0.0), Vector2(100, 100))
	assert_eq(view._step_position(0.5), Vector2(104, 100))
	assert_eq(view._step_position(1.0), Vector2(108, 100))
	player.position = Vector2(120, 100)
	view.push_state(player, 3)
	assert_eq(view._step_position(0.0), Vector2(116, 100), "three ticks in one frame: only the last one is walked")
	player.position = Vector2(500, 100)
	view.push_state(player, 1)
	assert_eq(view._step_position(0.0), Vector2(500, 100), "a respawn is a jump")
	view.free()


func test_footsteps_of_others_come_from_where_they_walk() -> void:
	var audio: AudioDirector = _view("audio")
	var others: RemotePlayersView = _view("others")
	var own: Vector2 = GameServer.state.players[3].position
	var played: Array[Array] = []
	audio.effects.listener = own
	audio.effects.played.connect(func(_effect: StringName, gain: float, pan: float) -> void: played.append([gain, pan]))
	audio._quiet_until = 0
	others.stepped.emit(2, own + Vector2(90, 0))
	if assert_eq(played.size(), 1, "heard"):
		assert_true(float(played[0][0]) < 1.0 and float(played[0][1]) > 0.0, "quieter, from the right: %s" % str(played))
	others.stepped.emit(2, own + Vector2(3000, 0))
	assert_eq(played.size(), 1, "too far away")


func test_news_and_bed_line() -> void:
	var hud: Hud = _view("hud")
	assert_false(hud.coop_message.visible)
	GameServer.player_joined.emit(3, "Ben")
	_frame()
	assert_false(hud.coop_message.visible, "the own coming is no news")
	GameServer.player_joined.emit(4, "Cat")
	GameServer.state.players[1].sleeping = true
	hud._process(0.01)
	assert_eq(hud.coop_message.lines(), ["Cat joined", "1/3 in bed"] as Array[String])
	GameServer.state.players[3].sleeping = true
	hud._process(0.01)
	assert_eq(hud.coop_message.lines(), ["Cat joined", "2/3 in bed", "Move to get up"] as Array[String])


## A torch in the hand shows no ghost over the bed one waits in.
func test_no_build_ghost_in_bed() -> void:
	var preview: BuildPreview = _view("build_preview")
	var me: PlayerState = GameServer.state.players[3]
	me.inventory.set_slot(me.hotbar_index, ItemStack.new(&"torch", 1))
	_main._process(0.0)
	assert_eq(preview.mode, BuildPreview.MODE_PLACE)
	me.sleeping = true
	_main._process(0.0)
	assert_eq(preview.mode, BuildPreview.MODE_NONE)
	assert_false(preview.ghost.visible)


func test_the_pause_menu_does_not_walk() -> void:
	var controller: GameController = _view("controller")
	var pause: PauseMenu = _view("pause_menu")
	Input.action_press(&"move_right")
	assert_eq(controller._read_input().move_dir, Vector2i.RIGHT)
	pause.pause()
	assert_true(controller.movement_blocked and controller.actions_blocked)
	assert_eq(controller._read_input().move_dir, Vector2i.ZERO, "the arrow keys move through the menu only")
	pause.resume()
	assert_eq(controller._read_input().move_dir, Vector2i.RIGHT)
	Input.action_release(&"move_right")


## The host's world is changed behind the client's back (a campfire, a missing tree, an
## item), so the client gets it anew: the views show that and hold nothing of the old state.
func test_a_resync_gives_every_view_the_new_state() -> void:
	var recovered: Array[int] = []
	var note: Callable = func(tick: int, _part: StringName) -> void: recovered.append(tick)
	GameServer.desync_recovered.connect(note)
	var panels: PanelManager = _view("panels")
	var pause: PauseMenu = _view("pause_menu")
	var world_view: WorldView = _view("world_view")
	var feedback: WorldFeedback = _view("feedback")
	var others: RemotePlayersView = _view("others")
	for panel: StringName in [PanelRules.CHARACTER, PanelRules.CRAFTING, PanelRules.MAP, PanelRules.INVENTORY]:
		panels.open(panel)
		_frame()
	panels.close()
	pause.pause()
	pause.handle_action(PauseMenu.ACTION_SETTINGS)
	var ann_view: RemotePlayerView = others.view_of(2)
	var tree: Vector2i = Vector2i.ZERO
	var kept_tree: Vector2i = Vector2i.ZERO
	for tile: Vector2i in GameServer.state.world.map.nodes:
		if world_view.node_sprite(tile) != null:
			if tree == Vector2i.ZERO:
				tree = tile
			else:
				kept_tree = tile
				break
	var kept_sprite: Sprite2D = world_view.node_sprite(kept_tree)
	var old_state: WeakRef = weakref(GameServer.state)
	var old_world: WeakRef = weakref(GameServer.state.world)
	var old_player: WeakRef = weakref(GameServer.state.players[3])
	var on_host: GameState = CoopFixture.state_of(_coop.host)
	var fire: Vector2i = on_host.world.map.spawn_tile + Vector2i(4, 4)
	on_host.world.structures[fire] = WorldState.make_structure_entry(&"campfire")
	on_host.world.floors[fire + Vector2i(1, 0)] = &"floor"
	on_host.world.removed_nodes[tree] = true
	for i: int in 400:
		_frame()
		if not recovered.is_empty():
			break
	GameServer.desync_recovered.disconnect(note)
	if not assert_eq(recovered.size(), 1, "one resync"):
		return
	_frame(3)
	assert_null(old_state.get_ref(), "nothing holds the old state")
	assert_null(old_world.get_ref(), "nor its world")
	assert_null(old_player.get_ref(), "nor the own player in it")
	assert_true(world_view.world == GameServer.state.world)
	assert_not_null(world_view.structure_sprite(fire), "the campfire is drawn")
	assert_null(world_view.node_sprite(tree), "the removed tree is gone")
	assert_true(world_view.node_sprite(kept_tree) == kept_sprite, "what stayed the same was not drawn anew")
	assert_eq(feedback.campfire_count(), 1)
	assert_true(others.view_of(2) == ann_view, "Ann is still the same view")
	assert_true(pause.is_open() and pause.settings_panel.visible, "the settings stay open")
	pause.resume()
	assert_eq(_coop.differences(), "")
	print("   resync in the views: %.1f ms" % float(_main.get("resync_msec")))


## Build mode of a client: a drawn line goes to the host, what is on its way shows as faint
## ghosts and is not sent twice, and all three have the same walls in the end.
func test_building_a_line_as_a_friend() -> void:
	_coop.pump_until(func() -> bool: return CoopFixture.state_of(_ann).players.has(3))
	assert_eq(_coop.differences(), "")
	for server: Node in [_coop.host, _ann, GameServer]:
		CoopFixture.state_of(server).players[3].inventory.add(&"stone_wall", 8)
	var mode: BuildMode = _view("build_mode")
	var controller: PlayerController = _view("controller")
	var feet: Vector2i = WorldMap.world_to_tile(controller.predicted)
	var row: Array[Vector2i] = _free_row(feet, 4)
	if not assert_eq(row.size(), 4, "room for a line"):
		return
	mode.start(&"stone_wall")
	assert_true(controller.actions_blocked)
	_point_at(mode, row[0])
	mode.hold(true)
	var waiting: int = 0
	var placed: Array[Vector2i] = []
	var note: Callable = func(_id: int, tile: Vector2i, _what: StringName) -> void: placed.append(tile)
	GameServer.structure_placed.connect(note)
	for i: int in 60:
		_frame()
		_point_at(mode, row[mini(i, 3)])
		waiting = maxi(waiting, mode.pending.size())
	mode.hold(false)
	GameServer.structure_placed.disconnect(note)
	assert_true(waiting > 0, "pieces on their way were waited for")
	placed.sort()
	assert_eq(placed, row, "each once")
	assert_eq(GameServer.state.players[3].inventory.count_of(&"stone_wall"), 4)
	assert_eq(mode.pending.size(), 0)
	var world_view: WorldView = _view("world_view")
	for tile: Vector2i in row:
		assert_not_null(world_view.structure_sprite(tile), "drawn")
	var by_ann: Vector2i = Structures.NOWHERE
	for tile: Vector2i in _free_row(WorldMap.world_to_tile(CoopFixture.me(_ann).position), 1):
		by_ann = tile
	for server: Node in [_coop.host, _ann, GameServer]:
		CoopFixture.state_of(server).players[2].inventory.add(&"stone_wall", 1)
	_ann.call("submit", BuildCommand.new(&"stone_wall", by_ann))
	for i: int in 60:
		_frame()
	assert_not_null(world_view.structure_sprite(by_ann), "what a friend builds is drawn too")
	assert_eq(mode.pending.size(), 0)
	assert_eq(_coop.differences(), "")
	mode.leave()


func _point_at(mode: BuildMode, tile: Vector2i) -> void:
	mode.stage_pointer(_main.get_viewport().get_canvas_transform() * WorldState.tile_center(tile))


## `count` tiles in a row near `feet` where the player can put a wall, west to east.
func _free_row(feet: Vector2i, count: int) -> Array[Vector2i]:
	var state: GameState = GameServer.state
	var def: StructureDef = ContentDB.structure(&"stone_wall")
	for y: int in [2, -2, 1, -1, 3, -3]:
		for x: int in range(-3, 4 - count + 1):
			var row: Array[Vector2i] = []
			for i: int in count:
				var tile: Vector2i = feet + Vector2i(x + i, y)
				if Building.tile_check(state, def, tile).is_empty():
					row.append(tile)
			if row.size() == count:
				return row
	return []


func test_connections_end_with_the_scene() -> void:
	_main.free()
	_main = null
	for info: Dictionary in GameServer.get_signal_list():
		for connection: Dictionary in GameServer.get_signal_connection_list(StringName(info["name"])):
			var callable: Callable = connection["callable"]
			assert_true(callable.is_valid() and not callable.get_object() is CanvasItem, "%s: %s" % [info["name"], callable])


## Version 2.0: a friend's giant potion and bomb show on this screen at her place, the bomb's
## circle where it lands, and after the blast nothing of it is left.
func test_a_friends_bomb_and_potion_show_here() -> void:
	_coop.pump_until(func() -> bool: return CoopFixture.state_of(_ann).players.has(3))
	for server: Node in [_coop.host, _ann, GameServer]:
		var bag: Inventory = CoopFixture.state_of(server).players[2].inventory
		bag.set_slot(0, ItemStack.new(&"bomb", 2))
		bag.set_slot(1, ItemStack.new(&"giant_potion", 1))
	var fx: WeaponFx = _view("weapon_fx")
	var others: RemotePlayersView = _view("others")
	var own: PlayerView = _view("player_view")
	_ann.call("submit", UseItemCommand.new(1))
	_ann.call("submit", SelectHotbarCommand.new(0))
	for i: int in 20:
		_frame()
	assert_eq(others.view_of(2).visual.scale, Vector2(2, 2), "Ann is a giant here too")
	assert_eq(own.visual.scale, Vector2.ONE)
	var blasts: Array[Vector2] = []
	var note: Callable = func(e: GameEvent) -> void:
		if e.type == &"explosion":
			blasts.append(e.data["position"])
	GameServer.event.connect(note)
	_ann.call("submit", AttackCommand.new(Vector2.RIGHT, 60))
	var marked: Vector2 = Vector2.INF
	for i: int in 80:
		_frame()
		if fx.marks.count() > 0:
			marked = fx.marks.mark(0).at
	GameServer.event.disconnect(note)
	if assert_eq(blasts.size(), 1, "one blast"):
		assert_true(marked.distance_to(blasts[0]) <= 2.0, "it went off in its circle: %s, %s" % [marked, blasts[0]])
	assert_eq(fx.marks.count(), 0)
	for i: int in 120:
		_frame()
	assert_eq(fx.active_count(), 0, "nothing left of it")
	assert_eq(_coop.differences(), "")

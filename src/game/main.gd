extends Node2D
## Root of the main (game) scene. Builds the views for the running game in code:
## WorldView of GameServer.state.world.map with the player view and ground items in its
## y-sorted entities_root, the player controller (input -> commands), a camera that
## follows the rendered player in whole pixels inside the map bounds (no smoothing),
## the temporary target outline and the temporary debug overlay (F3).
##
## Each frame (after GameServer stepped, since autoloads process first): player view,
## then camera, combat views (enemies, projectiles, telegraphs, boss bar, shake), ground
## items, build preview (ghost / hammer outline, which replaces the target brackets), brackets
## and overlay. Resource node looks follow
## node_depleted / node_regrown; depleted nodes in the loaded state are shown once in
## _ready(). Task 14: WorldFeedback (gathering chips and wobble, felling, item hop /
## magnet / fly-in, structure puffs, door and chest nudges, farming effects, campfire
## embers) after the panels; ground items animate (hop, magnet) every frame after their
## per-tick sync. Task 21: the PauseMenu is added last, so it sees input first (Esc
## with no panel open pauses; while paused it takes every key); while paused the
## controller's actions are blocked like with a panel open. Task 25: the AudioDirector
## (music and sound effects) listens to all of the above. The scene is entered from
## the main menu after GameServer.new_game() / load_world(), or run directly with the
## dev auto-start; leaving it (back to the menu) frees every view, and each view
## disconnects its GameServer signals in _exit_tree. View only: never changes state.
##
## Co-op (task 27b, SPEC 10.3): the views show the player GameServer.local_player_id;
## RemotePlayersView draws the others. A client enters this scene on GameServer.joined.
## When its connection ends (connection_lost) it goes back to the main menu with the
## reason. After a resync (desync_recovered) GameServer.state is another object: every view
## that keeps a part of it is given the new one in place (_on_resynced()), so nothing
## flashes and the music, held keys and the pause menu stay as they are. On a client the
## target outline and the prompt follow the predicted player, and the bodies between ticks
## follow the playback of the host's ticks (InterpolatedBody.shared_clock).
##
## Animals, fishing, dragon eggs, stumps and treasures (SPEC 11.3, 11.4): AnimalsView,
## FishingView, EggsView and OutdoorFeedback, built by _add_outdoor_views().
##
## Settings (SPEC 11.9): _apply_settings() gives the views the camera zoom, screen shake,
## damage numbers, text speed and sprint mode, on start and on GameSettings.changed.

const WORLD_VIEW_SCENE: PackedScene = preload("res://src/game/world/world_view.tscn")

var world_view: WorldView = null
var controller: GameController = null
var player_view: PlayerView = null
## The other players of a co-op world.
var others: RemotePlayersView = null
var ground_items: GroundItemsView = null
var target_outline: TargetOutline = null
var camera: Camera2D = null
var debug_overlay: DebugOverlay = null
var panels: PanelManager = null
var combat_views: CombatViews = null
var build_preview: BuildPreview = null
var feedback: WorldFeedback = null
var npcs_view: NpcsView = null
var people: PeopleOverlay = null
var animals_view: AnimalsView = null
var fishing_view: FishingView = null
var eggs_view: EggsView = null
var outdoor_feedback: OutdoorFeedback = null
var pause_menu: PauseMenu = null
var audio: AudioDirector = null
var hud: Hud = null
var light_layer: LightLayer = null
## Building with the pieces of the build menu (SPEC 11.5).
var build_mode: BuildMode = null
## Damage, repair and work of the built pieces.
var structure_feedback: StructureFeedback = null
## Weather, blood moon, elites, kill streak (SPEC 11.7).
var event_views: EventViews = null
## Weapons, potions and skills of version 2.0 (SPEC 11.7).
var weapon_fx: WeaponFx = null
## The Ember Wastes, the dragon and the status effects (SPEC 11.6, 11.7).
var wastes_fx: WastesFx = null
## Milliseconds the last resync took here.
var resync_msec: float = 0.0


func _ready() -> void:
	var state: GameState = GameServer.state
	if state == null or state.world.map == null:
		push_error("Main: no game running")
		_leave_to_menu.call_deferred(CoopTexts.REASON_DEFAULT)
		return
	world_view = WORLD_VIEW_SCENE.instantiate() as WorldView
	add_child(world_view)
	world_view.build_world(state.world)
	_apply_node_states(state)

	ground_items = GroundItemsView.new()
	world_view.entities_root.add_child(ground_items)

	controller = GameController.new()
	controller.name = "PlayerController"
	add_child(controller)
	player_view = PlayerView.new()
	player_view.controller = controller
	world_view.entities_root.add_child(player_view)
	others = RemotePlayersView.new()
	others.own_view = player_view
	world_view.entities_root.add_child(others)

	target_outline = TargetOutline.new()
	add_child(target_outline)
	# Task 16b: placement ghost / hammer removal outline on the click's tile.
	build_preview = BuildPreview.new()
	add_child(build_preview)
	build_preview.setup(world_view)

	camera = Camera2D.new()
	camera.name = "Camera"
	camera.position_smoothing_enabled = false
	var map: WorldMap = state.world.map
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = map.width * WorldMap.TILE_SIZE
	camera.limit_bottom = map.height * WorldMap.TILE_SIZE
	add_child(camera)
	camera.make_current()

	debug_overlay = DebugOverlay.new()
	add_child(debug_overlay)

	# Task 16a: enemies, projectiles, damage numbers, swing/skill effects, screen shake.
	combat_views = CombatViews.new()
	combat_views.setup(world_view.entities_root, self, player_view, camera)
	combat_views.others = others
	add_child(combat_views)
	# Task 19b: NPCs (walk/idle, talk, quest bubble, name label, trader puffs) in entities_root.
	npcs_view = NpcsView.new()
	npcs_view.fx_parent = world_view.entities_root
	world_view.entities_root.add_child(npcs_view)

	# Task 7: clock-driven tint of the world canvas, and the HUD on its own (untinted)
	# canvas layer; both update themselves every frame (the HUD after this node).
	var night_tint: NightTint = NightTint.new()
	add_child(night_tint)
	# Task 7b: light-source glow through the tint (follows structure_placed/removed).
	# Task 23c: its orange ground pools go just under the y-sorted entities.
	light_layer = LightLayer.new()
	light_layer.place_glows_under(world_view, world_view.entities_root)
	add_child(light_layer)
	# Task 23d: the prompt sits off the target's bracket bounds (needs the views).
	hud = Hud.create()
	hud.world_view = world_view
	hud.npcs_view = npcs_view
	hud.boss_bar = combat_views.boss_bar
	hud.numbers = combat_views.numbers
	if GameServer.role == GameServer.ROLE_CLIENT:
		hud.predicting = controller
	add_child(hud)
	# Task 10: inventory / crafting / chest panels above the HUD, one at a time; while
	# one is open the controller ignores attack, interact, block and skill input.
	panels = PanelManager.new()
	add_child(panels)
	panels.panel_changed.connect(_on_panel_changed)
	npcs_view.reveal_probe = _dialogue_revealing
	# SPEC 11.8: the people's bubbles and sleeping houses.
	people = PeopleOverlay.new()
	people.setup(world_view, npcs_view, hud, panels)
	add_child(people)
	# Task 14: world feedback animation (pooled effects; reacts to events only).
	feedback = WorldFeedback.new()
	feedback.setup(world_view, player_view, ground_items, combat_views.numbers, panels, camera)
	feedback.others = others
	add_child(feedback)
	structure_feedback = StructureFeedback.new()
	structure_feedback.setup(feedback, combat_views.shake)
	add_child(structure_feedback)
	_add_outdoor_views()
	weapon_fx = WeaponFx.new()
	weapon_fx.setup(feedback, combat_views, animals_view, others)
	add_child(weapon_fx)
	weapon_fx.staff_empty.connect(hud.staff_empty)
	event_views = EventViews.new()
	event_views.setup(world_view, player_view, combat_views, hud, night_tint, weapon_fx)
	add_child(event_views)
	wastes_fx = WastesFx.new()
	wastes_fx.setup(feedback, combat_views, animals_view, others)
	add_child(wastes_fx)
	# Task 21: pause menu (Esc), last so its _input / _unhandled_input run first.
	pause_menu = PauseMenu.new()
	pause_menu.panel_manager = panels
	add_child(pause_menu)
	pause_menu.pause_changed.connect(_on_pause_changed)
	people.hints.pause_menu = pause_menu
	# After the pause menu: while building it takes the keys first.
	build_mode = BuildMode.new()
	build_mode.setup(world_view, controller)
	build_mode.is_covered = _is_covered
	add_child(build_mode)
	build_mode.changed.connect(_on_build_mode_changed)
	build_mode.menu_wanted.connect(_on_build_menu_wanted)
	panels.build_panel.piece_chosen.connect(_on_piece_chosen)
	# Task 25: music and sound effects.
	audio = AudioDirector.new()
	audio.setup(player_view, panels, pause_menu, combat_views.boss_bar)
	audio.watch_others(others)
	audio.hints = people.hints.guide
	add_child(audio)
	# The pictures of everybody who can turn up later.
	add_child(ArtWarmup.new())

	_apply_settings(GameSettings.settings)
	GameSettings.changed.connect(_apply_settings)
	GameServer.node_depleted.connect(_on_node_depleted)
	GameServer.node_regrown.connect(_on_node_regrown)
	# Structures, floors, tilled soil and crops redraw the tiles each event changed.
	GameServer.event.connect(world_view.apply_event)
	GameServer.connection_lost.connect(_on_connection_lost)
	GameServer.desync_recovered.connect(_on_resynced)
	_update_views()


## Task 36: animals, fishing lines, dragon eggs, stumps and treasures.
func _add_outdoor_views() -> void:
	animals_view = AnimalsView.new()
	animals_view.numbers = combat_views.numbers
	animals_view.fx_parent = world_view.entities_root
	animals_view.feedback = feedback
	animals_view.enemies = combat_views.enemies
	animals_view.player_view = player_view
	animals_view.others = others
	animals_view.camera = camera
	world_view.entities_root.add_child(animals_view)
	# Who gets off a horse stands in front of it.
	world_view.entities_root.move_child(animals_view, 0)
	world_view.animals_view = animals_view
	fishing_view = FishingView.new()
	fishing_view.player_view = player_view
	fishing_view.others = others
	fishing_view.numbers = combat_views.numbers
	fishing_view.feedback = feedback
	world_view.add_child(fishing_view)
	eggs_view = EggsView.new()
	eggs_view.world_view = world_view
	add_child(eggs_view)
	outdoor_feedback = OutdoorFeedback.new()
	outdoor_feedback.feedback = feedback
	add_child(outdoor_feedback)


func _exit_tree() -> void:
	InterpolatedBody.shared_clock = -1.0
	if GameSettings.changed.is_connected(_apply_settings):
		GameSettings.changed.disconnect(_apply_settings)
	if GameServer.connection_lost.is_connected(_on_connection_lost):
		GameServer.connection_lost.disconnect(_on_connection_lost)
		GameServer.desync_recovered.disconnect(_on_resynced)
	if GameServer.node_depleted.is_connected(_on_node_depleted):
		GameServer.node_depleted.disconnect(_on_node_depleted)
		GameServer.node_regrown.disconnect(_on_node_regrown)
	if world_view != null and GameServer.event.is_connected(world_view.apply_event):
		GameServer.event.disconnect(world_view.apply_event)


func _process(delta: float) -> void:
	_update_views(delta)


func _update_views(delta: float = 0.0) -> void:
	var state: GameState = GameServer.state
	if state == null or world_view == null:
		return
	var is_client: bool = GameServer.role == GameServer.ROLE_CLIENT
	InterpolatedBody.shared_clock = float(state.tick - 1) + GameServer.tick_fraction() if is_client else -1.0
	player_view.update_view()
	# The roof over the player opens (SPEC 11.5).
	world_view.roofs.update(WorldMap.world_to_tile(Interaction.feet_center(player_view.position)), delta)
	others.update_views(state)
	camera.position = player_view.position
	combat_views.update_views(state, delta)
	ground_items.sync(state)
	animals_view.sync(state)
	fishing_view.update(state, delta)
	eggs_view.update(state, delta)
	npcs_view.update_views(state, delta, player_view.position)
	ground_items.animate(delta, Interaction.feet_center(player_view.position))
	# Who waits in bed neither builds nor uses anything: no ghost, no brackets.
	var me: PlayerState = state.players.get(controller.player_id, null)
	var in_bed: bool = me != null and me.sleeping
	build_preview.enabled = not controller.actions_blocked and not in_bed
	var preview: StringName = build_preview.update_for(state, controller.player_id, controller.target_tile())
	build_mode.update_view(state, delta)
	var target: Dictionary = TargetFinder.find(state, controller.player_id, controller if is_client else null)
	# No brackets around the own horse all the time while riding it.
	var riding: bool = target.get("action", &"") == Interaction.ACTION_DISMOUNT
	if not HudModel.shows_outline(target) or preview in BuildPreview.OUTLINES or in_bed or riding \
			or build_mode.is_active():
		target_outline.hide()
	else:
		# Task 23c: corner brackets around the target's sprite (a whole tree, an NPC).
		target_outline.show_rect(TargetOutline.target_bounds(target, world_view, npcs_view))
	weapon_fx.aims = not controller.actions_blocked and not in_bed
	weapon_fx.update(state, delta)
	wastes_fx.update(state, delta)
	debug_overlay.refresh(state, controller.player_id)


## Hands the player's settings to the views that need them (class comment).
func _apply_settings(settings: SettingsModel) -> void:
	camera.zoom = Vector2.ONE * settings.camera_zoom
	combat_views.shake.strength = settings.screen_shake
	combat_views.numbers.show_damage = settings.damage_numbers
	panels.dialogue_box.chars_per_second = settings.text_chars_per_second()
	controller.set_sprint_toggle(settings.sprint_toggle)


## Shows depleted resource nodes of a loaded state (stumps, picked bushes, gone).
func _apply_node_states(state: GameState) -> void:
	for tile: Vector2i in state.world.node_state:
		if not state.world.is_node_depleted(tile) or world_view.node_sprite(tile) == null:
			continue
		var def: NodeDef = ContentDB.node(state.world.node_id_at(tile))
		if def != null:
			world_view.set_node_visual(tile, _depleted_visual(def.depleted_to))
			TroddenLook.apply(world_view, state.world, tile)


func _on_node_depleted(tile: Vector2i, _node_id: StringName, depleted_to: StringName) -> void:
	if world_view.node_sprite(tile) != null:
		world_view.set_node_visual(tile, _depleted_visual(depleted_to))
		TroddenLook.apply(world_view, world_view.world, tile)


func _on_node_regrown(tile: Vector2i, _node_id: StringName) -> void:
	# Also a node that was never there before: the rock of a meteor.
	world_view.refresh_node(tile)


## True while the dialogue box is open and its text is still revealing (NPC talk loop).
func _dialogue_revealing() -> bool:
	var box: DialogueBox = panels.dialogue_box
	return box != null and box.visible and not box.is_revealed()


func _on_panel_changed(_panel: StringName) -> void:
	_update_blocking()


func _on_pause_changed(_paused: bool) -> void:
	_update_blocking()


## The controller ignores attack, interact, block and skills while a panel is open or
## the game is paused, and in the pause menu (behind which a co-op world runs on) walking.
func _update_blocking() -> void:
	var in_menu: bool = pause_menu != null and pause_menu.is_open()
	controller.actions_blocked = panels.open_panel() != PanelRules.NONE or in_menu \
			or (build_mode != null and build_mode.blocks_actions())
	hud.panel_open = panels.open_panel() != PanelRules.NONE
	# The arrow keys pick a piece in the build menu.
	controller.movement_blocked = in_menu or panels.open_panel() == PanelRules.BUILD


## A panel or the pause menu is over the game: build mode waits.
func _is_covered() -> bool:
	return panels.open_panel() != PanelRules.NONE or pause_menu.is_open()


func _on_piece_chosen(id: StringName) -> void:
	panels.close()
	build_mode.start(id)


func _on_build_menu_wanted() -> void:
	panels.open(PanelRules.BUILD)


func _on_build_mode_changed() -> void:
	hud.building = build_mode.is_active()
	if build_mode.is_active():
		panels.build_panel.model.select(build_mode.piece)
	_update_blocking()


## Co-op client: the world is gone (the state is null already).
func _on_connection_lost(reason: StringName) -> void:
	_leave_to_menu(CoopTexts.reason_text(reason))


func _leave_to_menu(notice: String) -> void:
	if is_inside_tree() and get_tree().current_scene == self:
		MainMenu.show_notice_next(notice)
		get_tree().change_scene_to_file(PauseMenu.MENU_SCENE)


## Co-op client: the host sent the world anew and GameServer.state is another object (class
## comment).
func _on_resynced(_tick: int, _part: StringName) -> void:
	var state: GameState = GameServer.state
	if state == null or world_view == null:
		return
	var start: int = Time.get_ticks_usec()
	world_view.rebind(state.world)
	_apply_node_states(state)
	light_layer.build(state.world)
	feedback.rebuild_campfires()
	combat_views.enemies.resync(state)
	combat_views.projectiles.resync()
	animals_view.resync(state)
	npcs_view.resync(state)
	people.resync()
	event_views.resync()
	ground_items.resync(state)
	others.resync()
	build_mode.resync()
	structure_feedback.resync(state.world)
	weapon_fx.resync()
	wastes_fx.resync()
	panels.rebind()
	hud.rebind()
	resync_msec = float(Time.get_ticks_usec() - start) / 1000.0


## WorldView node visual for NodeDef.depleted_to.
static func _depleted_visual(depleted_to: StringName) -> StringName:
	if depleted_to == NodeDef.DEPLETED_STUMP:
		return WorldView.NODE_STUMP
	if depleted_to == NodeDef.DEPLETED_PICKED:
		return WorldView.NODE_PICKED
	return WorldView.NODE_GONE

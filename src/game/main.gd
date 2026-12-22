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

const WORLD_VIEW_SCENE: PackedScene = preload("res://src/game/world/world_view.tscn")

var world_view: WorldView = null
var controller: PlayerController = null
var player_view: PlayerView = null
var ground_items: GroundItemsView = null
var target_outline: TargetOutline = null
var camera: Camera2D = null
var debug_overlay: DebugOverlay = null
var panels: PanelManager = null
var combat_views: CombatViews = null
var build_preview: BuildPreview = null
var feedback: WorldFeedback = null
var npcs_view: NpcsView = null
var pause_menu: PauseMenu = null
var audio: AudioDirector = null


func _ready() -> void:
	var state: GameState = GameServer.state
	if state == null or state.world.map == null:
		push_error("Main: no game running")
		return
	world_view = WORLD_VIEW_SCENE.instantiate() as WorldView
	add_child(world_view)
	world_view.build_world(state.world)
	_apply_node_states(state)

	ground_items = GroundItemsView.new()
	world_view.entities_root.add_child(ground_items)

	controller = PlayerController.new()
	controller.name = "PlayerController"
	add_child(controller)
	player_view = PlayerView.new()
	player_view.controller = controller
	world_view.entities_root.add_child(player_view)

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
	add_child(combat_views)
	# Task 19b: NPCs (walk/idle, talk, quest bubble, name label, trader puffs) in entities_root.
	npcs_view = NpcsView.new()
	npcs_view.fx_parent = world_view.entities_root
	world_view.entities_root.add_child(npcs_view)

	# Task 7: clock-driven tint of the world canvas, and the HUD on its own (untinted)
	# canvas layer; both update themselves every frame (the HUD after this node).
	add_child(NightTint.new())
	# Task 7b: light-source glow through the tint (follows structure_placed/removed).
	# Task 23c: its orange ground pools go just under the y-sorted entities.
	var light_layer: LightLayer = LightLayer.new()
	light_layer.place_glows_under(world_view, world_view.entities_root)
	add_child(light_layer)
	# Task 23d: the prompt sits off the target's bracket bounds (needs the views).
	var hud: Hud = Hud.create()
	hud.world_view = world_view
	hud.npcs_view = npcs_view
	add_child(hud)
	# Task 10: inventory / crafting / chest panels above the HUD, one at a time; while
	# one is open the controller ignores attack, interact, block and skill input.
	panels = PanelManager.new()
	add_child(panels)
	panels.panel_changed.connect(_on_panel_changed)
	npcs_view.reveal_probe = _dialogue_revealing
	# Task 14: world feedback animation (pooled effects; reacts to events only).
	feedback = WorldFeedback.new()
	feedback.setup(world_view, player_view, ground_items, combat_views.numbers, panels, camera)
	add_child(feedback)
	# Task 21: pause menu (Esc), last so its _input / _unhandled_input run first.
	pause_menu = PauseMenu.new()
	pause_menu.panel_manager = panels
	add_child(pause_menu)
	pause_menu.pause_changed.connect(_on_pause_changed)
	# Task 25: music and sound effects.
	audio = AudioDirector.new()
	audio.setup(player_view, panels, pause_menu, combat_views.boss_bar)
	add_child(audio)

	GameServer.node_depleted.connect(_on_node_depleted)
	GameServer.node_regrown.connect(_on_node_regrown)
	# Structures, floors, tilled soil and crops redraw the tiles each event changed.
	GameServer.event.connect(world_view.apply_event)
	_update_views()


func _exit_tree() -> void:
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
	player_view.update_view()
	camera.position = player_view.position
	combat_views.update_views(state, delta)
	ground_items.sync(state)
	npcs_view.update_views(state, delta, player_view.position)
	ground_items.animate(delta, Interaction.feet_center(player_view.position))
	build_preview.enabled = not controller.actions_blocked
	var preview: StringName = build_preview.update_for(state, controller.player_id, controller.target_tile())
	var target: Dictionary = Interaction.target(state, controller.player_id)
	if not HudModel.shows_outline(target) or preview == BuildPreview.MODE_REMOVE:
		target_outline.hide()
	else:
		# Task 23c: corner brackets around the target's sprite (a whole tree, an NPC).
		target_outline.show_rect(TargetOutline.target_bounds(target, world_view, npcs_view))
	debug_overlay.refresh(state, controller.player_id)


## Shows depleted resource nodes of a loaded state (stumps, picked bushes, gone).
func _apply_node_states(state: GameState) -> void:
	for tile: Vector2i in state.world.node_state:
		if not state.world.is_node_depleted(tile) or world_view.node_sprite(tile) == null:
			continue
		var def: NodeDef = ContentDB.node(state.world.node_id_at(tile))
		if def != null:
			world_view.set_node_visual(tile, _depleted_visual(def.depleted_to))


func _on_node_depleted(tile: Vector2i, _node_id: StringName, depleted_to: StringName) -> void:
	if world_view.node_sprite(tile) != null:
		world_view.set_node_visual(tile, _depleted_visual(depleted_to))


func _on_node_regrown(tile: Vector2i, _node_id: StringName) -> void:
	if world_view.node_sprite(tile) != null:
		world_view.set_node_visual(tile, WorldView.NODE_NORMAL)


## True while the dialogue box is open and its text is still revealing (NPC talk loop).
func _dialogue_revealing() -> bool:
	var box: DialogueBox = panels.dialogue_box
	return box != null and box.visible and not box.is_revealed()


func _on_panel_changed(_panel: StringName) -> void:
	_update_blocking()


func _on_pause_changed(_paused: bool) -> void:
	_update_blocking()


## The controller ignores attack, interact, block and skills while a panel is open or
## the game is paused.
func _update_blocking() -> void:
	controller.actions_blocked = panels.open_panel() != PanelRules.NONE or (pause_menu != null and pause_menu.is_open())


## WorldView node visual for NodeDef.depleted_to.
static func _depleted_visual(depleted_to: StringName) -> StringName:
	if depleted_to == NodeDef.DEPLETED_STUMP:
		return WorldView.NODE_STUMP
	if depleted_to == NodeDef.DEPLETED_PICKED:
		return WorldView.NODE_PICKED
	return WorldView.NODE_GONE

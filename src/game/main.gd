extends Node2D
## Root of the main (game) scene. Builds the views for the running game in code:
## WorldView of GameServer.state.world.map with the player view and ground items in its
## y-sorted entities_root, the player controller (input -> commands), a camera that
## follows the rendered player in whole pixels inside the map bounds (no smoothing),
## the temporary target outline and the temporary debug overlay (F3).
##
## Each frame (after GameServer stepped, since autoloads process first): player view,
## then camera, ground items, outline and overlay. Resource node looks follow
## node_depleted / node_regrown; depleted nodes in the loaded state are shown once in
## _ready(). View only: never changes state.

const WORLD_VIEW_SCENE: PackedScene = preload("res://src/game/world/world_view.tscn")

var world_view: WorldView = null
var controller: PlayerController = null
var player_view: PlayerView = null
var ground_items: GroundItemsView = null
var target_outline: TargetOutline = null
var camera: Camera2D = null
var debug_overlay: DebugOverlay = null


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

	# Task 7: clock-driven tint of the world canvas, and the HUD on its own (untinted)
	# canvas layer; both update themselves every frame (the HUD after this node).
	add_child(NightTint.new())
	# Task 7b: light-source glow through the tint (follows structure_placed/removed).
	add_child(LightLayer.new())
	add_child(Hud.create())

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


func _process(_delta: float) -> void:
	_update_views()


func _update_views() -> void:
	var state: GameState = GameServer.state
	if state == null or world_view == null:
		return
	player_view.update_view()
	camera.position = player_view.position
	ground_items.sync(state)
	var target: Dictionary = Interaction.target(state, controller.player_id)
	if target["kind"] == Interaction.KIND_NONE:
		target_outline.hide()
	else:
		var tile: Vector2i = target["tile"]
		target_outline.show_tile(tile)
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


## WorldView node visual for NodeDef.depleted_to.
static func _depleted_visual(depleted_to: StringName) -> StringName:
	if depleted_to == NodeDef.DEPLETED_STUMP:
		return WorldView.NODE_STUMP
	if depleted_to == NodeDef.DEPLETED_PICKED:
		return WorldView.NODE_PICKED
	return WorldView.NODE_GONE

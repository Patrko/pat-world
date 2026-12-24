class_name PeopleOverlay
extends Node
## Everything task "people on screen" adds to the running game, so that Main has one hook for
## it: the NPCs' bubbles, the sleeping houses, the tutorial hints and the places players point
## at (the `ping` action sends a PingCommand; the event `pinged` marks the place for everybody). View only.
## Main builds it with setup() after its views, the HUD and the panels, and calls resync()
## after a co-op resync.

const LAYER: int = 4

var player_id: int = GameServer.local_player_id
var bubbles: PeopleBubbles = null
var houses: SleepingHouses = null
var ping_board: PingBoard = PingBoard.new()
var ping_view: PingOverlay = null
var hints: HintView = null

var _hud: Hud = null
var _panels: PanelManager = null


func _init() -> void:
	name = "People"
	# After the camera and the HUD, whose places the bubbles and arrows keep clear of.
	process_priority = PeopleBubbles.PROCESS_PRIORITY


func setup(world_view: WorldView, npcs_view: NpcsView, hud: Hud, panels: PanelManager) -> void:
	_hud = hud
	_panels = panels
	bubbles = PeopleBubbles.new()
	bubbles.npcs_view = npcs_view
	bubbles.hud = hud
	add_child(bubbles)
	houses = SleepingHouses.new()
	world_view.add_child(houses)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "PingLayer"
	layer.layer = LAYER
	add_child(layer)
	ping_view = PingOverlay.new()
	layer.add_child(ping_view)
	panels.map_panel.pings = ping_board
	hints = HintView.new()
	hints.hud = hud
	hints.panels = panels
	add_child(hints)
	bubbles.hints = hints


func _ready() -> void:
	GameServer.pinged.connect(ping_board.add)


func _exit_tree() -> void:
	if GameServer.pinged.is_connected(ping_board.add):
		GameServer.pinged.disconnect(ping_board.add)


func _process(delta: float) -> void:
	var state: GameState = GameServer.state
	if state == null or state.world.map == null:
		return
	houses.update_houses(state, delta)
	_hud.show_jobs = _panels.open_panel() in [PanelRules.NONE, PanelRules.DIALOGUE]
	ping_board.advance(delta)
	ping_view.show_pings(state, player_id, ping_board, get_viewport().get_canvas_transform(),
			Vector2i(get_viewport().get_visible_rect().size), _hud.covered_rects(), delta)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ping") or _panels.open_panel() != PanelRules.NONE:
		return
	var mouse: InputEventMouse = event as InputEventMouse
	var cmd: PingCommand = ping_at(mouse.position if mouse != null else get_viewport().get_mouse_position())
	if cmd != null:
		GameServer.submit(cmd)
		get_viewport().set_input_as_handled()


## The command that marks the tile at `at` on the screen; null outside the map.
func ping_at(at: Vector2) -> PingCommand:
	var state: GameState = GameServer.state
	if state == null or state.world.map == null:
		return null
	var tile: Vector2i = WorldMap.world_to_tile(get_viewport().get_canvas_transform().affine_inverse() * at)
	if not state.world.map.in_bounds(tile):
		return null
	var cmd: PingCommand = PingCommand.new(tile)
	cmd.player_id = player_id
	return cmd


func resync() -> void:
	bubbles.clear()

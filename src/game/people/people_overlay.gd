class_name PeopleOverlay
extends Node
## Everything task "people on screen" adds to the running game, so that Main has one hook for
## it: the NPCs' bubbles and the sleeping houses. View only. Main builds it with setup()
## after its views and the HUD, and calls resync() after a co-op resync.

var bubbles: PeopleBubbles = null
var houses: SleepingHouses = null


func _init() -> void:
	name = "People"


func setup(world_view: WorldView, npcs_view: NpcsView, hud: Hud) -> void:
	bubbles = PeopleBubbles.new()
	bubbles.npcs_view = npcs_view
	bubbles.hud = hud
	add_child(bubbles)
	houses = SleepingHouses.new()
	world_view.add_child(houses)


func _process(delta: float) -> void:
	var state: GameState = GameServer.state
	if state == null or state.world.map == null:
		return
	houses.update_houses(state, delta)


func resync() -> void:
	bubbles.clear()

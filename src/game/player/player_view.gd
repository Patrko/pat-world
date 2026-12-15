class_name PlayerView
extends Node2D
## Draws the local player at the controller's interpolated feet position (whole pixels).
## Add it to WorldView.entities_root so it y-sorts with trees and buildings (the node
## origin is the feet, i.e. the sort point). The look is one isolated child, `Visual`
## (PlayerPlaceholderSprite for now; task 8b swaps in the animation component).
## Call update_view() once per frame after GameServer has stepped.

var controller: PlayerController = null
var visual: PlayerPlaceholderSprite = null


func _init() -> void:
	name = "PlayerView"
	visual = PlayerPlaceholderSprite.new()
	visual.name = "Visual"
	add_child(visual)


func update_view() -> void:
	if controller == null:
		return
	position = controller.render_position()
	visual.set_facing(controller.facing)
	var state: GameState = GameServer.state
	var fainted: bool = state != null and state.players.has(controller.player_id) \
			and state.players[controller.player_id].fainted
	visual.set_fainted(fainted)

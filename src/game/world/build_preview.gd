class_name BuildPreview
extends Node
## Building previews of the local player (SPEC 4.7, task 16b), driven once per frame by
## the game scene with the tile the click acts on (PlayerController.target_tile(): the
## tile in front, where HeldItemActions.command_for places or removes):
## - MODE_PLACE (the held item is placeable): the PlacementGhost on that tile, green when
##   Building.place_check() passes, red when not. The controller sends the
##   PlaceStructureCommand only while it is valid (CombatInput.can_place), so a red
##   ghost never produces a rejection.
## - MODE_REMOVE (a hammer held and the click would remove a structure or floor there):
##   a red dashed 1 px outline around that tile (TargetOutline's style, health red).
## - MODE_NONE: both hidden (also while `enabled` is false, e.g. a panel is open).
## setup() adds the ghost and the outline to the WorldView (after its layers, so they
## draw above the ground and entities). View only.

const MODE_NONE: StringName = &"none"
const MODE_PLACE: StringName = &"place"
const MODE_REMOVE: StringName = &"remove"
## A hammer on a damaged piece whose repair material is there: a green outline.
const MODE_REPAIR: StringName = &"repair"
## The modes whose own outline stands in for the target's brackets.
const OUTLINES: Array[StringName] = [MODE_REMOVE, MODE_REPAIR]
const REPAIR_COLOR: Color = Color("5de05a")
## Health red (RED, SPEC 9.1).
const REMOVE_COLOR: Color = Color("ff4d4d")

var ghost: PlacementGhost = null
var remove_outline: DashedTileOutline = null
var mode: StringName = MODE_NONE
## False hides everything (panel open).
var enabled: bool = true


func _init() -> void:
	name = "BuildPreview"
	ghost = PlacementGhost.new()
	remove_outline = DashedTileOutline.new()
	remove_outline.name = "RemoveOutline"
	remove_outline.color = REMOVE_COLOR


## Adds the ghost and the outline to `world_view` (call once).
func setup(world_view: Node) -> void:
	world_view.add_child(ghost)
	world_view.add_child(remove_outline)


## Which preview player `player_id` gets on `tile` (see the class comment).
static func mode_for(state: GameState, player_id: int, tile: Vector2i) -> StringName:
	var player: PlayerState = state.players.get(player_id, null) if state != null else null
	if player == null or not CombatInput.can_act(player):
		return MODE_NONE
	if Building.held_structure(player) != null:
		return MODE_PLACE
	if Building.holds_hammer(player):
		var command: Command = HeldItemActions.command_for(state, player_id, tile)
		if command is RemoveStructureCommand:
			return MODE_REMOVE
		if command is RepairStructureCommand:
			return MODE_REPAIR
	return MODE_NONE


## One frame: shows the preview for `player_id` on `tile`. Returns the mode shown.
func update_for(state: GameState, player_id: int, tile: Vector2i) -> StringName:
	mode = mode_for(state, player_id, tile) if enabled else MODE_NONE
	if mode == MODE_PLACE:
		ghost.update_for(state, player_id, tile)
	else:
		ghost.visible = false
		ghost.valid = false
	if mode == MODE_REMOVE or mode == MODE_REPAIR:
		var color: Color = REMOVE_COLOR if mode == MODE_REMOVE else REPAIR_COLOR
		if remove_outline.color != color:
			remove_outline.color = color
			remove_outline.queue_redraw()
		remove_outline.show_tile(tile)
	else:
		remove_outline.visible = false
	return mode


## True when the ghost shows a valid placement.
func ghost_valid() -> bool:
	return mode == MODE_PLACE and ghost.visible and ghost.valid

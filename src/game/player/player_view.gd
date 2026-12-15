class_name PlayerView
extends Node2D
## Draws the local player at the controller's interpolated feet position (whole pixels).
## Add it to WorldView.entities_root so it y-sorts with trees and buildings (the node
## origin is the feet, i.e. the sort point). The look is one isolated child, `Visual`:
## an AnimatedCharacter with sheet `player`. Call update_view() once per frame after
## GameServer has stepped (main.gd does, before moving the camera to `position`).
## View only: reads the controller and GameServer.state, never changes state.
##
## Motion (see CharacterMotion): the visual draws the controller's current step,
## `previous` -> `predicted`, so it walks while that step has length (walking into a
## wall idles), with the walk cycle at the step's speed (sprinting 1.6x), and faces the
## facing sent with that step, i.e. it turns when the drawn position starts moving the
## new way.
##
## Actions, from GameServer events for this player:
## - node_hit / gather_failed (a gathering swing): attack toward the tile, facing it
##   for the swing.
## - item_used: USE_ACTION if the sheet has one (the player sheet has none: nothing).
## - player_fainted: the hurt pose, held while fainted, fading to FAINTED_ALPHA after
##   HURT_SECONDS; player_respawned (or the state no longer fainted): back to idle and
##   opaque at once (the controller snaps the position).
## - play_hurt(): hurt pose + hit flash, for damage (combat, later).

const CHARACTER_SCENE: PackedScene = preload("res://src/game/anim/animated_character.tscn")
const SHEET: StringName = &"player"
const ATTACK_ACTION: StringName = &"attack"
const HURT_ACTION: StringName = &"hurt"
## Item-use action, played only if the sheet has it.
const USE_ACTION: StringName = &"use"
## Gathering swing length; shorter than Gathering.COOLDOWN_TICKS (0.4 s), so holding E
## plays one whole swing per hit.
const ATTACK_SECONDS: float = 0.3
## Hurt pose length for play_hurt(), and how long fainting shows it before fading.
const HURT_SECONDS: float = 0.3
const USE_SECONDS: float = 0.25
## Opacity while fainted.
const FAINTED_ALPHA: float = 0.5
const FADE_SECONDS: float = 0.5
## Extra time the faint hurt pose is held past the state's faint_ticks_left, so it is
## still showing when player_respawned ends it.
const FAINT_HOLD_MARGIN_SECONDS: float = 1.0

var controller: PlayerController = null
var visual: AnimatedCharacter = null

## Facing held while a swing plays (zero = none).
var _held_facing: Vector2i = Vector2i.ZERO
var _fainted_shown: bool = false
var _faint_elapsed: float = 0.0


func _init() -> void:
	name = "PlayerView"
	visual = CHARACTER_SCENE.instantiate() as AnimatedCharacter
	visual.name = "Visual"
	visual.setup(SHEET)
	visual.action_finished.connect(_on_action_finished)
	add_child(visual)


func _ready() -> void:
	GameServer.node_hit.connect(_on_node_hit)
	GameServer.gather_failed.connect(_on_gather_failed)
	GameServer.item_used.connect(_on_item_used)
	GameServer.player_fainted.connect(_on_player_fainted)
	GameServer.player_respawned.connect(_on_player_respawned)


func _exit_tree() -> void:
	if GameServer.node_hit.is_connected(_on_node_hit):
		GameServer.node_hit.disconnect(_on_node_hit)
		GameServer.gather_failed.disconnect(_on_gather_failed)
		GameServer.item_used.disconnect(_on_item_used)
		GameServer.player_fainted.disconnect(_on_player_fainted)
		GameServer.player_respawned.disconnect(_on_player_respawned)


func update_view() -> void:
	if controller == null:
		return
	_update(get_process_delta_time(), GameServer.tick_fraction(), _player_state())


## Hurt pose + hit flash (damage). Ignored while fainted.
func play_hurt() -> void:
	if _fainted_shown:
		return
	_held_facing = Vector2i.ZERO
	visual.play_action(HURT_ACTION, HURT_SECONDS)
	visual.flash()


## True while the fainted look (hurt pose, fade) is shown.
func is_fainted_shown() -> bool:
	return _fainted_shown


## One frame: `delta` seconds since the last, `fraction` = GameServer.tick_fraction(),
## `player` = this player's state (null if missing).
func _update(delta: float, fraction: float, player: PlayerState) -> void:
	position = controller.render_position_at(fraction)
	var fainted: bool = player != null and player.fainted
	if fainted and not _fainted_shown:
		# Loaded (or first seen) already fainted: no hurt replay, faded at once.
		_start_faint(player, false)
	elif not fainted and _fainted_shown:
		_end_faint()
	if _fainted_shown:
		_faint_elapsed += delta
		visual.set_faded(CharacterMotion.faint_alpha(_faint_elapsed, HURT_SECONDS, FADE_SECONDS, FAINTED_ALPHA))
		visual.set_moving(false)
		return
	if visual.get_action() != ATTACK_ACTION:
		_held_facing = Vector2i.ZERO
	var from: Vector2 = controller.previous
	var to: Vector2 = controller.predicted
	visual.set_facing(CharacterMotion.visual_facing(controller.facing, _held_facing))
	visual.set_moving(CharacterMotion.is_moving(from, to), CharacterMotion.walk_speed_scale(from, to))


func _player_state() -> PlayerState:
	var state: GameState = GameServer.state
	if state == null or not state.players.has(controller.player_id):
		return null
	return state.players[controller.player_id]


func _is_me(player_id: int) -> bool:
	return controller != null and player_id == controller.player_id


func _swing(tile: Vector2i) -> void:
	if _fainted_shown:
		return
	_held_facing = CharacterMotion.facing_toward_tile(controller.predicted, tile, controller.facing)
	visual.set_facing(_held_facing)
	visual.play_action(ATTACK_ACTION, ATTACK_SECONDS)


## Fainted look: the hurt pose held (`animate`: opaque for HURT_SECONDS, then fading),
## or straight to faded.
func _start_faint(player: PlayerState, animate: bool) -> void:
	_fainted_shown = true
	_held_facing = Vector2i.ZERO
	var ticks_left: int = player.faint_ticks_left if player != null else 0
	var hold: float = float(ticks_left) / float(ClockState.TICKS_PER_SECOND) + FAINT_HOLD_MARGIN_SECONDS
	visual.play_action(HURT_ACTION, hold)
	_faint_elapsed = 0.0 if animate else HURT_SECONDS + FADE_SECONDS
	visual.set_faded(CharacterMotion.faint_alpha(_faint_elapsed, HURT_SECONDS, FADE_SECONDS, FAINTED_ALPHA))


func _end_faint() -> void:
	_fainted_shown = false
	_faint_elapsed = 0.0
	_held_facing = Vector2i.ZERO
	visual.stop_action()
	visual.set_faded(1.0)


## A swing that ends between update_view() calls turns back to the step's facing in the
## same frame. (A replaced action reports after the new one started: keep its facing.)
func _on_action_finished(_action: StringName) -> void:
	if visual.get_action() != ATTACK_ACTION and _held_facing != Vector2i.ZERO:
		_held_facing = Vector2i.ZERO
		if controller != null and not _fainted_shown:
			visual.set_facing(controller.facing)


func _on_node_hit(player_id: int, tile: Vector2i, _node_id: StringName, _hits_taken: int,
		_hits_needed: int) -> void:
	if _is_me(player_id):
		_swing(tile)


func _on_gather_failed(player_id: int, tile: Vector2i, _reason: String) -> void:
	if _is_me(player_id):
		_swing(tile)


func _on_item_used(player_id: int, _item_id: StringName) -> void:
	if _is_me(player_id) and not _fainted_shown and visual.has_action(USE_ACTION):
		_held_facing = Vector2i.ZERO
		visual.play_action(USE_ACTION, USE_SECONDS)


func _on_player_fainted(player_id: int) -> void:
	if _is_me(player_id) and not _fainted_shown:
		_start_faint(_player_state(), true)


func _on_player_respawned(player_id: int, _position: Vector2) -> void:
	if _is_me(player_id) and _fainted_shown:
		_end_faint()

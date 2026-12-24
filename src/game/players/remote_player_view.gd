class_name RemotePlayerView
extends PlayerView
## Another player of a co-op world (task 27b): everything PlayerView shows, in another
## tunic colour, with the name above the head. RemotePlayersView creates it and gives it
## the state of every tick (push_state()); it draws the step between the last two ticks at
## GameServer.tick_fraction(), like the world around it. View only.
##
## - Several ticks in one frame (catching up): the last of them is drawn, from where the
##   way there would have been one tick before. A jump of more than SNAP_PX_PER_TICK a tick
##   (respawn) is not walked but shown at once.
## - The moves of a friend reach the host unevenly, so now and then a tick has none: the
##   walk cycle goes on through STILL_TICKS standing ticks instead of stuttering.
## - The name (NpcNameLabel, the NPCs' label) always shows, above the sleep bubble when
##   there is one, but not while fainted. `label_lift` raises it out of another label's
##   way (RemotePlayersView).

## More than any motion of one tick (a lunge is about 20 px).
const SNAP_PX_PER_TICK: float = 48.0
const STILL_TICKS: int = 1

var player_id: int = 0
var label: NpcNameLabel = null
var label_lift: int = 0

var _from: Vector2 = Vector2.ZERO
var _to: Vector2 = Vector2.ZERO
var _facing: Vector2i = Vector2i.DOWN
## The last step that moved, and the standing ticks since.
var _walk_from: Vector2 = Vector2.ZERO
var _walk_to: Vector2 = Vector2.ZERO
var _still: int = STILL_TICKS + 1
var _known: bool = false


func _init(p_player_id: int = 0) -> void:
	super()
	player_id = p_player_id
	name = "Player%d" % player_id
	label = NpcNameLabel.new()
	add_child(label)


func shown_player_id() -> int:
	return player_id


## The state of `player` after `ticks` more ticks (1 in a normal frame).
func push_state(player: PlayerState, ticks: int) -> void:
	label.set_text(PlayerNames.shown(player.name))
	_facing = player.facing
	var count: int = maxi(ticks, 1)
	var last: Vector2 = _to
	_to = player.position
	if not _known or last.distance_to(_to) > SNAP_PX_PER_TICK * float(count):
		_known = true
		_from = _to
		_still = STILL_TICKS + 1
		return
	_from = last.lerp(_to, float(count - 1) / float(count))
	if CharacterMotion.is_moving(_from, _to):
		_walk_from = _from
		_walk_to = _to
		_still = 0
	else:
		_still += 1


## Shows the player where the state has it now, without a way there (respawn).
func snap() -> void:
	_from = _to
	_still = STILL_TICKS + 1


func update_view() -> void:
	_update(get_process_delta_time(), GameServer.tick_fraction(), _player_state())


## Feet as drawn now.
func drawn_feet() -> Vector2:
	return position


func _update(delta: float, fraction: float, player: PlayerState) -> void:
	super(delta, fraction, player)
	var head_top: int = -head_height()
	if sleep_bubble.visible:
		head_top -= SleepBubble.HEIGHT_PX
	label.set_baseline(Vector2(0, NpcView.label_baseline(head_top, false) - label_lift))
	label.set_alpha(0.0 if _fainted_shown else 1.0)


func _step_position(fraction: float) -> Vector2:
	return InterpolatedBody.pixel_round(InterpolatedBody.interpolate(_from, _to, fraction))


func _step_segment() -> PackedVector2Array:
	if _still > 0 and _still <= STILL_TICKS:
		return PackedVector2Array([_walk_from, _walk_to])
	return PackedVector2Array([_from, _to])


func _step_facing() -> Vector2i:
	return _facing


func _on_player_respawned(respawned_id: int, at: Vector2) -> void:
	super(respawned_id, at)
	if _is_me(respawned_id):
		_to = at
		snap()


func jump_to(feet: Vector2) -> void:
	_to = feet
	snap()

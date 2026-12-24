class_name PlayerView
extends Node2D
## Draws the local player at the controller's interpolated feet position (whole pixels).
## Add it to WorldView.entities_root so it y-sorts with trees and buildings (the node
## origin is the feet, i.e. the sort point). The look is one isolated child, `Visual`:
## an AnimatedCharacter with sheet `player`, over a DropShadow (`Shadow`, task 23c) that
## fades with it. Call update_view() once per frame after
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
## - play_hurt(): hurt pose + hit flash (white, 2 frames).
## Combat (task 16a):
## - attack_swung: the attack animation on the row nearest the aim (Combat.cardinal, the
##   facing the server sets), facing held for the swing; bow shots the same.
## - skill_used: arc / circle skills swing like an attack; the lunge (dash) holds the
##   attack's first frame for the dash (Motion.DASH_TICKS) and strikes when it ends,
##   with an afterimage trail; second wind (heal) flashes green.
## - dodged: an afterimage trail (up to TRAIL_GHOSTS fading copies of the current frame,
##   one every TRAIL_SPACING_PX of drawn motion, during the dash) and a dust puff where it
##   started; the body keeps its walk cycle (at the fastest rate) facing the dash.
## - player_hit: not blocked: play_hurt(); blocked: a pale steel flash only (no hurt).
##   The screen shake is CombatViews'.
## - blocking (Combat.is_blocking of the state, read every frame): a steel tint
##   (BLOCK_TINT) and, while standing, the attack's first frame held (the shield-up
##   pose; the sheet has no block row); walking while blocking plays the walk cycle.
## Footsteps (task 25): `stepped` on the walk frames that put a foot down.
## Co-op (task 27b): waiting in bed (PlayerState.sleeping) shows the SleepBubble; the sheet
## (tunic colour) is set by RemotePlayersView (set_sheet()). RemotePlayerView draws the
## other players with the same code: it replaces where the shown step comes from
## (shown_player_id() and the _step_* functions).
## Version 2.0: on a horse (PlayerState.mount) the MountRig draws the mount and moves the
## visual onto the saddle; the mount walks with the shown step and turns with the rider
## (AnimalsView tells where the horse stood, note_mount_from()). While fishing the player
## faces the water. Digging out a stump or sapling, throwing and pulling in a line and
## digging up a treasure swing like gathering.
## Potions, skills and the weapon in the hand: PowerLook (`power`, updated by WeaponFx).

## A foot came down at `feet` (the drawn position), for the footstep sound.
signal stepped(feet: Vector2)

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
## Raised-shield look.
const BLOCK_TINT: Color = Color(0.78, 0.86, 1.0)
## Hold time given to the block pose (released by stop_action()).
const BLOCK_HOLD_SECONDS: float = 3600.0
const BLOCK_FLASH_COLOR: Color = Color(0.75, 0.85, 1.0, 0.7)
const HEAL_FLASH_COLOR: Color = Color(0.45, 0.9, 0.4, 0.6)
const HEAL_FLASH_FRAMES: int = 6
## Lunge: strike frames after the dash.
const LUNGE_STRIKE_SECONDS: float = 0.15
## Afterimages: count per dash, spacing of the drawn motion, start alpha, fade time.
const TRAIL_GHOSTS: int = 3
const TRAIL_SPACING_PX: float = 12.0
const TRAIL_ALPHA: float = 0.5
const TRAIL_FADE_SECONDS: float = 0.2
const DODGE_FX: StringName = &"dust_puff"
## Events (generic, for this player) that swing at their tile.
const SWING_EVENTS: Array[StringName] = [&"stump_hit", &"sapling_removed", &"sapling_planted", &"fishing_started",
		&"fish_caught", &"treasure_found"]

var controller: PlayerController = null
## Ground shadow (task 23c), drawn under `visual`; fades with it.
var shadow: DropShadow = null
var visual: AnimatedCharacter = null
var sleep_bubble: SleepBubble = null
var ride: MountRig = null
## What strong effects change on the body (giant, invisible, ...).
var power: PowerLook = null

## Facing held while a swing plays (zero = none).
var _held_facing: Vector2i = Vector2i.ZERO
var _fainted_shown: bool = false
var _faint_elapsed: float = 0.0
## True while the block pose (attack frame 0 held) is the running action.
var _block_pose: bool = false
## Afterimages left to spawn in the current dash, and where the last one went.
var _trail_left: int = 0
var _trail_last: Vector2 = Vector2.ZERO
var _trail_seconds_left: float = 0.0
## Got on a horse in this frame: with a jump, from where the horse was drawn (world px).
var _mounting: bool = false
var _mount_from: Vector2 = Vector2.INF
## Walk loop frame at the last update (-1 = not walking).
var _walk_frame: int = -1


func _init() -> void:
	name = "PlayerView"
	shadow = DropShadow.create(DropShadow.CHARACTER_SIZE)
	add_child(shadow)
	visual = CHARACTER_SCENE.instantiate() as AnimatedCharacter
	visual.name = "Visual"
	visual.setup(SHEET)
	visual.action_finished.connect(_on_action_finished)
	add_child(visual)
	ride = MountRig.new(self, visual, shadow)
	sleep_bubble = SleepBubble.new()
	add_child(sleep_bubble)
	power = PowerLook.new(self)
	power.attach()


func _ready() -> void:
	GameServer.node_hit.connect(_on_node_hit)
	GameServer.gather_failed.connect(_on_gather_failed)
	GameServer.item_used.connect(_on_item_used)
	GameServer.player_fainted.connect(_on_player_fainted)
	GameServer.player_respawned.connect(_on_player_respawned)
	GameServer.attack_swung.connect(_on_attack_swung)
	GameServer.skill_used.connect(_on_skill_used)
	GameServer.dodged.connect(_on_dodged)
	GameServer.player_hit.connect(_on_player_hit)
	GameServer.event.connect(_on_event)


func _exit_tree() -> void:
	if GameServer.node_hit.is_connected(_on_node_hit):
		GameServer.node_hit.disconnect(_on_node_hit)
		GameServer.gather_failed.disconnect(_on_gather_failed)
		GameServer.item_used.disconnect(_on_item_used)
		GameServer.player_fainted.disconnect(_on_player_fainted)
		GameServer.player_respawned.disconnect(_on_player_respawned)
		GameServer.attack_swung.disconnect(_on_attack_swung)
		GameServer.skill_used.disconnect(_on_skill_used)
		GameServer.dodged.disconnect(_on_dodged)
		GameServer.player_hit.disconnect(_on_player_hit)
		GameServer.event.disconnect(_on_event)


func update_view() -> void:
	if controller == null:
		return
	_update(get_process_delta_time(), GameServer.input_fraction(), _player_state())


## The player this view draws.
func shown_player_id() -> int:
	return controller.player_id if controller != null else 0


## Uses character sheet `id` (another tunic colour); a running action ends.
func set_sheet(id: StringName) -> void:
	if visual.sheet_id == id:
		return
	visual.setup(id)
	_block_pose = false
	# A fainted player is shown fainted again by the next _update().
	_fainted_shown = false


## Pixels from the feet up to the top of the head as drawn (on a horse too): where names,
## bubbles and texts go.
func head_height() -> int:
	return int(float(visual.art_height()) * visual.scale.y) - int(visual.position.y)


## The horse this player gets on was drawn at `feet` (world px).
func note_mount_from(feet: Vector2) -> void:
	_mount_from = feet


## Hurt pose + hit flash (damage). Ignored while fainted.
func play_hurt() -> void:
	if _fainted_shown:
		return
	_held_facing = Vector2i.ZERO
	_block_pose = false
	visual.play_action(HURT_ACTION, HURT_SECONDS)
	visual.flash()


## True while the block pose is held.
func is_block_pose() -> bool:
	return _block_pose


## Attack animation toward `aim` (the row nearest it), facing held for the swing.
func play_swing(aim: Vector2) -> void:
	if _fainted_shown:
		return
	_block_pose = false
	_held_facing = CombatInput.aim_facing(aim, _step_facing())
	visual.set_facing(_held_facing)
	visual.play_action(ATTACK_ACTION, ATTACK_SECONDS)


## Starts an afterimage trail for a dash of `seconds`.
func start_trail(seconds: float) -> void:
	_trail_left = TRAIL_GHOSTS
	_trail_seconds_left = seconds
	_trail_last = position
	_spawn_ghost()


## The player is somewhere else at once (shadow step). The own one: his controller does it.
func jump_to(_feet: Vector2) -> void:
	pass


## True while the fainted look (hurt pose, fade) is shown.
func is_fainted_shown() -> bool:
	return _fainted_shown


## One frame: `delta` seconds since the last, `fraction` = GameServer.input_fraction(),
## `player` = this player's state (null if missing).
func _update(delta: float, fraction: float, player: PlayerState) -> void:
	position = _step_position(fraction)
	var fainted: bool = player != null and player.fainted
	if fainted and not _fainted_shown:
		# Loaded (or first seen) already fainted: no hurt replay, faded at once.
		_start_faint(player, false)
	elif not fainted and _fainted_shown:
		_end_faint()
	_update_mount(player)
	sleep_bubble.update(player != null and player.sleeping and not fainted, -head_height(), delta)
	if _fainted_shown:
		ride.update(delta, visual.get_facing(), 0.0)
		_faint_elapsed += delta
		visual.set_faded(CharacterMotion.faint_alpha(_faint_elapsed, HURT_SECONDS, FADE_SECONDS, FAINTED_ALPHA))
		shadow.follow_alpha(visual.modulate.a)
		visual.set_moving(false)
		visual.set_tint(Color.WHITE)
		return
	shadow.follow_alpha(visual.modulate.a)
	if visual.get_action() != ATTACK_ACTION:
		_held_facing = Vector2i.ZERO
	var step: PackedVector2Array = _step_segment()
	var moving: bool = CharacterMotion.is_moving(step[0], step[1])
	var step_facing: Vector2i = _step_facing()
	if player != null and player.fishing:
		step_facing = CharacterMotion.facing_toward_tile(position, player.fishing_tile, step_facing)
	visual.set_facing(CharacterMotion.visual_facing(step_facing, _held_facing))
	visual.set_moving(moving and not ride.is_riding(), CharacterMotion.walk_speed_scale(step[0], step[1]))
	ride.update(delta, visual.get_facing(), step[0].distance_to(step[1]))
	_update_steps()
	_update_block(player != null and Combat.is_blocking(player), moving)
	_update_trail(delta)


## Gets on or off as the state says; with a jump when it happened now, not after loading.
func _update_mount(player: PlayerState) -> void:
	var riding: bool = player != null and player.mount != 0
	if riding and not ride.is_riding():
		var from: Vector2 = _mount_from - position if _mounting and _mount_from.is_finite() else Vector2.ZERO
		ride.start(_mount_sheet(player), _mounting, from)
	elif not riding and ride.is_riding():
		ride.stop(false)
	_mounting = false
	_mount_from = Vector2.INF


func _mount_sheet(player: PlayerState) -> StringName:
	var animal: EntityState = Riding.mount_of(GameServer.state, player) if GameServer.state != null else null
	return AnimalLooks.sheet_for(animal) if animal != null else MountRig.DEFAULT_SHEET


## Feet to draw `fraction` of the way through the shown step, in whole pixels.
func _step_position(fraction: float) -> Vector2:
	return controller.render_position_at(fraction)


## The shown step: [from, to], for walking and its speed.
func _step_segment() -> PackedVector2Array:
	return PackedVector2Array([controller.previous, controller.predicted])


## The facing of the shown step.
func _step_facing() -> Vector2i:
	return controller.facing if controller != null else visual.get_facing()


## Footsteps: reports the walk frames on which a foot lands.
func _update_steps() -> void:
	var frame: int = ride.mount.walk_frame() if ride.is_riding() else visual.walk_frame()
	if FootstepRules.lands(_walk_frame, frame):
		stepped.emit(position)
		power.steps += 1
	_walk_frame = frame


## Block look: tint while blocking; attack frame 0 held while standing and no other
## action plays.
func _update_block(blocking: bool, moving: bool) -> void:
	visual.set_tint(BLOCK_TINT if blocking else Color.WHITE)
	var want_pose: bool = blocking and not moving
	if _block_pose and (not want_pose or visual.get_action() != ATTACK_ACTION):
		var was_pose: bool = visual.get_action() == ATTACK_ACTION and visual.is_winding_up()
		_block_pose = false
		if was_pose:
			visual.stop_action()
	elif want_pose and not _block_pose and visual.get_action() == &"":
		visual.hold_windup(BLOCK_HOLD_SECONDS, ATTACK_ACTION)
		_block_pose = true


func _update_trail(delta: float) -> void:
	if _trail_left <= 0:
		return
	_trail_seconds_left -= delta
	if position.distance_to(_trail_last) >= TRAIL_SPACING_PX:
		_spawn_ghost()
	if _trail_seconds_left <= 0.0:
		_trail_left = 0


## A fading copy of the current frame at the drawn position, in the parent (it stays
## where it was drawn while the body moves on).
func _spawn_ghost() -> void:
	_trail_left -= 1
	_trail_last = position
	var parent: Node = get_parent()
	var tex: Texture2D = visual.current_texture()
	if parent == null or tex == null:
		return
	var ghost: Sprite2D = Sprite2D.new()
	ghost.name = "Afterimage"
	ghost.texture = tex
	ghost.centered = false
	ghost.offset = visual.frame_offset()
	ghost.position = position
	ghost.scale = visual.scale
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ghost.modulate = Color(1.0, 1.0, 1.0, TRAIL_ALPHA * (0.3 if power.is_hidden_look else 1.0))
	parent.add_child(ghost)
	if ghost.is_inside_tree():
		var tween: Tween = ghost.create_tween()
		tween.tween_property(ghost, "modulate:a", 0.0, TRAIL_FADE_SECONDS)
		tween.tween_callback(ghost.queue_free)
	else:
		ghost.queue_free()


func _player_state() -> PlayerState:
	var state: GameState = GameServer.state
	return null if state == null else state.players.get(shown_player_id(), null)


func _is_me(player_id: int) -> bool:
	return player_id == shown_player_id()


func _swing(tile: Vector2i) -> void:
	if _fainted_shown:
		return
	_block_pose = false
	_held_facing = CharacterMotion.facing_toward_tile(_step_segment()[1], tile, _step_facing())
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
		if not _fainted_shown:
			visual.set_facing(_step_facing())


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


func _on_attack_swung(player_id: int, aim: Vector2, _item: StringName, _ranged: bool) -> void:
	if _is_me(player_id):
		play_swing(aim)


func _on_skill_used(player_id: int, skill_id: StringName, _slot: int, aim: Vector2) -> void:
	if not _is_me(player_id) or _fainted_shown:
		return
	var skill: SkillDef = ContentDB.skill(skill_id)
	if skill == null:
		return
	match skill.shape:
		SkillDef.SHAPE_ARC, SkillDef.SHAPE_CIRCLE:
			play_swing(aim)
		SkillDef.SHAPE_DASH:
			var dash_seconds: float = float(Motion.DASH_TICKS) / float(ClockState.TICKS_PER_SECOND)
			_block_pose = false
			_held_facing = CombatInput.aim_facing(aim, visual.get_facing())
			visual.set_facing(_held_facing)
			visual.hold_windup(dash_seconds, ATTACK_ACTION, LUNGE_STRIKE_SECONDS)
			start_trail(dash_seconds)
		SkillDef.SHAPE_HEAL:
			visual.flash(HEAL_FLASH_COLOR, HEAL_FLASH_FRAMES)


func _on_dodged(player_id: int, _direction: Vector2) -> void:
	if not _is_me(player_id) or _fainted_shown:
		return
	FxStrip.spawn(get_parent(), DODGE_FX, position - Vector2(0, 2), false)
	start_trail(float(Motion.DASH_TICKS) / float(ClockState.TICKS_PER_SECOND))


func _on_player_hit(player_id: int, _damage: int, hp_left: int, _source: Vector2, blocked: bool) -> void:
	if not _is_me(player_id) or hp_left <= 0:
		return
	if EffectHits.is_tick():
		visual.flash(Color(EffectHits.number_color(Color.WHITE), 0.45))
	elif blocked:
		visual.flash(BLOCK_FLASH_COLOR)
	else:
		play_hurt()


func _on_event(e: GameEvent) -> void:
	if not _is_me(e.player_id):
		return
	if e.type == &"mounted":
		_mounting = true
	elif e.type == &"dismounted":
		ride.stop(not _fainted_shown)
	elif e.type in SWING_EVENTS and e.data.get("tile") is Vector2i:
		_swing(e.data["tile"])

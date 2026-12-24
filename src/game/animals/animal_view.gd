class_name AnimalView
extends InterpolatedBody
## One animal (EntityState kind animal) on the map, built like EnemyView: whole-pixel motion
## one tick behind the newest state, an AnimatedCharacter over a DropShadow, a small health
## bar (only while it is hurt) and an AnimalBubble. AnimalsView makes it, gives it every
## tick's state (push_state()) and its events. The node origin is the feet. View only.
##
## - The sheet follows the state (AnimalLooks.sheet_for: baby, shorn, saddled, tame).
## - Standing still it does what its state says (AnimalLooks.pose_for): eats, sits, lies down.
## - on_hit(): hurt pose, flash (calm with "reduce flashing"); the push is the state's motion.
## - die(): a short hold, then it fades in a puff of dust; frees itself.
## - attack(): the attack frames with a small lunge towards the target.
## - hop(): a little jump (joy, getting up, a baby arriving).
## - set_rider(): not drawn, its rider's view draws it (MountRig); released at the place
##   where the rider showed it, it goes on from there.
## - set_awake(false): off the screen, nothing is drawn or animated; the state still comes in,
##   so it is in the right place when it comes back.

const CHARACTER_SCENE: PackedScene = preload("res://src/game/anim/animated_character.tscn")
const HURT_SECONDS: float = EnemyView.HURT_SECONDS
const EAT_LOOP_SECONDS: float = 0.6
const SIT_LOOP_SECONDS: float = 1.6
const ATTACK_SECONDS: float = 0.3
const LUNGE_PX: float = 3.0
const DEATH_HOLD_SECONDS: float = 0.12
const DEATH_FADE_SECONDS: float = 0.25
const HOP_SECONDS: float = 0.28
const HOP_PX: float = 5.0
const IDLE_FPS: float = 1.5
## Pictures change at most this often: smooth for 8 frames a second, and a big herd costs
## little. (A flash counts frames, so then every frame is taken.)
const ANIM_STEP_SECONDS: float = 1.0 / 24.0

var entity_id: int = 0
var def_id: StringName = &""
var shadow: DropShadow = null
var visual: AnimatedCharacter = null
var hp_bar: EnemyHpBar = null
var bubble: AnimalBubble = null
var fx_parent: Node = null
## Player who rides it, 0 = nobody.
var rider: int = 0

var _max_hp: int = 1
var _step_px: float = 1.0
var _flying: bool = false
var _pose: StringName = &""
var _ai_state: StringName = &""
var _staying: bool = false
var _awake: bool = true
var _height: int = 16
var _dying: bool = false
var _death_age: float = 0.0
var _poofed: bool = false
var _hop_left: float = 0.0
var _hop_px: float = HOP_PX
var _lunge: Vector2 = Vector2.ZERO
var _attack_left: float = 0.0
## Per pushed tick, aligned with InterpolatedBody's history.
var _hist_ticks: PackedInt32Array = PackedInt32Array()
var _hist_facing: Array[Vector2i] = []
var _hist_forced: Array[bool] = []
## Pushed ticks in a row without any change; HISTORY_SIZE of them = nothing to interpolate.
var _still_ticks: int = 0
var _pose_due: bool = true
## Tick whose walking and facing show now.
var _shown_tick: int = -1
## Of the state shown (0 = look at all of it again).
var _looks_key: int = 0
var _anim_time: float = 0.0


func _init() -> void:
	name = "Animal"
	shadow = DropShadow.create(DropShadow.CHARACTER_SIZE)
	add_child(shadow)
	visual = CHARACTER_SCENE.instantiate() as AnimatedCharacter
	visual.name = "Visual"
	visual.idle_fps = IDLE_FPS
	visual.action_finished.connect(_on_action_finished)
	# update_visual() gives it its time.
	visual.set_process(false)
	add_child(visual)
	hp_bar = EnemyHpBar.new()
	add_child(hp_bar)
	bubble = AnimalBubble.new()
	add_child(bubble)


## Shows `animal` at tick `tick`. False when its sheet is missing.
func setup(animal: EntityState, tick: int) -> bool:
	entity_id = animal.id
	def_id = animal.def_id
	name = "Animal%d" % animal.id
	var def: AnimalDef = Animals.def_of(animal)
	if def != null:
		_max_hp = maxi(def.hp, 1)
		_step_px = maxf(def.speed / float(ClockState.TICKS_PER_SECOND), 0.01)
		_flying = def.flying
	else:
		_max_hp = maxi(animal.hp, 1)
	var ok: bool = _use_sheet(animal)
	# A herd does not breathe and chew in step.
	var phase: float = float(posmod(animal.id * 7, 10)) / 10.0
	bubble.set_phase(phase)
	push_state(animal, tick)
	if ok:
		visual.set_facing(animal.facing)
		visual.set_loop_phase(phase * 2.0)
	return ok


## The state of `animal` at tick `tick` (once per tick).
func push_state(animal: EntityState, tick: int) -> void:
	var last: int = _hist_ticks.size() - 1
	var changed: bool = last < 0 or animal.position != authoritative_position() \
			or animal.facing != _hist_facing[last] or animal.forced_ticks_left > 0
	_still_ticks = 0 if changed else _still_ticks + 1
	push_position(animal.position, tick)
	if last >= 0 and _hist_ticks[last] == tick:
		_hist_facing[last] = animal.facing
		_hist_forced[last] = animal.forced_ticks_left > 0
	else:
		_hist_ticks.append(tick)
		_hist_facing.append(animal.facing)
		_hist_forced.append(animal.forced_ticks_left > 0)
		if last + 1 >= HISTORY_SIZE:
			_hist_ticks.remove_at(0)
			_hist_facing.remove_at(0)
			_hist_forced.remove_at(0)
	if not _awake:
		return
	if animal.ai_state != _ai_state:
		_ai_state = animal.ai_state
		_looks_key = 0
	# Everything else that shows is in its data and hp, which seldom change.
	var key: int = animal.data.hash() ^ (animal.hp + 1)
	if key == _looks_key:
		return
	_looks_key = key
	_pose_due = true
	_staying = Animals.is_staying(animal)
	_use_sheet(animal)
	hp_bar.set_values(animal.hp, _max_hp, false, _height)
	var mark: StringName = AnimalLooks.mark_for(animal)
	var def: AnimalDef = Animals.def_of(animal)
	bubble.set_mark(mark, def.product if mark == AnimalLooks.MARK_PRODUCT and def != null else &"")


## True when it is shown on the screen by this view.
func is_shown() -> bool:
	return _awake and rider == 0


func set_awake(awake: bool) -> void:
	if awake == _awake:
		return
	_awake = awake
	_show()


func is_awake() -> bool:
	return _awake


## Player `id` rides it (0 = nobody).
func set_rider(id: int) -> void:
	if id == rider:
		return
	rider = id
	_show()


func is_ridden() -> bool:
	return rider != 0


func on_hit(hp_left: int) -> void:
	hp_bar.set_values(hp_left, _max_hp, false, _height)
	if _dying:
		return
	if visual.has_action(AnimalLooks.HURT_ACTION):
		_pose = &""
		visual.play_action(AnimalLooks.HURT_ACTION, HURT_SECONDS)
	visual.flash()


## Its attack towards `aim` (a pet; pet_attacked).
func attack(aim: Vector2) -> void:
	if _dying:
		return
	visual.set_facing(Combat.cardinal(aim))
	_lunge = aim.normalized()
	_attack_left = ATTACK_SECONDS
	if visual.has_action(AnimalLooks.ATTACK_ACTION):
		_pose = &""
		visual.play_action(AnimalLooks.ATTACK_ACTION, ATTACK_SECONDS)


func hop(height_px: float = HOP_PX) -> void:
	_hop_left = HOP_SECONDS
	_hop_px = height_px


## Hunted: the view frees itself when the look is over.
func die() -> void:
	if _dying:
		return
	_dying = true
	_death_age = 0.0
	hp_bar.visible = false
	bubble.visible = false
	if not _awake or rider != 0:
		queue_free()
		return
	if visual.has_action(AnimalLooks.HURT_ACTION):
		_pose = &""
		visual.play_action(AnimalLooks.HURT_ACTION, DEATH_HOLD_SECONDS + DEATH_FADE_SECONDS + 1.0)
	visual.flash()


func is_dying() -> bool:
	return _dying


## The pose it keeps now (AnimalLooks.pose_for); &"" = none.
func pose() -> StringName:
	return _pose


## Height of the art over the feet, for what goes above it.
func art_height() -> int:
	return _height


## Where damage numbers start (world).
func number_anchor() -> Vector2:
	return Vector2(position.x, position.y + EnemyHpBar.offset_for(_height).y - 1.0)


## Middle of the drawn body (world).
func body_center() -> Vector2:
	var art: Rect2i = visual.row_art_rect()
	return position + Vector2(art.get_center())


## What the target brackets frame (world px): the body as it stands now.
func body_bounds() -> Rect2i:
	var art: Rect2i = visual.row_art_rect()
	return Rect2i(Vector2i(position) + art.position, art.size)


## Top of the head for hearts (world).
func head_point() -> Vector2:
	return position - Vector2(0, _height)


func _process(delta: float) -> void:
	if _still_ticks > HISTORY_SIZE:
		# Standing: only the clock goes on.
		_render_tick = shared_clock if shared_clock >= 0.0 else _render_tick + delta / TICK_SECONDS
	else:
		_move(delta)
	update_visual(delta)


## InterpolatedBody._process() for a herd: moves the node (and all it carries) only when
## that is a whole pixel.
func _move(delta: float) -> void:
	if shared_clock >= 0.0:
		_render_tick = shared_clock
	elif Engine.get_process_frames() != _sync_frame:
		_render_tick += delta / TICK_SECONDS
	var at: Vector2 = pixel_round(smooth_position())
	if at != position:
		position = at


## One frame of the visual (after the position moved).
func update_visual(delta: float) -> void:
	if _dying:
		visual.advance(delta)
		_advance_death(delta)
		return
	if _still_ticks <= HISTORY_SIZE:
		var i: int = _drawn_index()
		if not _ticks.is_empty() and (_ticks[i] != _shown_tick or _pose_due):
			_shown_tick = _ticks[i]
			_pose_due = false
			_update_motion(i)
	elif _pose_due:
		_pose_due = false
		visual.set_moving(false)
		if _attack_left <= 0.0:
			visual.set_facing(_hist_facing[_hist_facing.size() - 1])
		_update_pose(false)
	_anim_time += delta
	if _anim_time >= ANIM_STEP_SECONDS or visual.is_flashing():
		visual.advance(_anim_time)
		_anim_time = 0.0
	if _attack_left > 0.0 or _hop_left > 0.0:
		_update_offset(delta)
	if bubble.visible or bubble.is_passing():
		var top: int = -_height + int(visual.position.y)
		if hp_bar.visible:
			top -= EnemyHpBar.GAP_PX + EnemyHpBar.HEIGHT
		bubble.place(top, delta)


## Walking, facing and pose of the tick drawn now.
func _update_motion(i: int) -> void:
	var forced: bool = false
	var moving: bool = false
	var index: int = _hist_ticks.find(_ticks[i]) if not _ticks.is_empty() else -1
	if index >= 0:
		forced = _hist_forced[index]
		if _attack_left <= 0.0:
			visual.set_facing(_hist_facing[index])
	if i > 0 and not forced:
		moving = CharacterMotion.is_moving(_points[i - 1], _points[i])
	visual.set_moving(moving, EnemyView.walk_scale(_points[i - 1].distance_to(_points[i]), _step_px) if moving else 1.0)
	_update_pose(moving)


func _update_pose(moving: bool) -> void:
	var want: StringName = AnimalLooks.pose_for(visual, _ai_state, _staying, moving)
	if want != _pose and not _pose.is_empty():
		var old: StringName = _pose
		_pose = &""
		if visual.get_action() == old:
			visual.stop_action()
	# A hurt look or an attack plays out first.
	if want != _pose and visual.get_action() == &"":
		_pose = want
		_play_pose()


func _play_pose() -> void:
	if visual.has_action(_pose):
		visual.play_action(_pose, EAT_LOOP_SECONDS if _pose == AnimalLooks.EAT_ACTION else SIT_LOOP_SECONDS)


## A pose goes round for as long as it is kept.
func _on_action_finished(action: StringName) -> void:
	if action == _pose and not _dying:
		_play_pose()
	else:
		_pose_due = true


## Hop and lunge, in whole pixels.
func _update_offset(delta: float) -> void:
	var offset: Vector2 = Vector2.ZERO
	if _attack_left > 0.0:
		_attack_left = maxf(_attack_left - delta, 0.0)
		_pose_due = true
		offset = _lunge * LUNGE_PX * sin(PI * _attack_left / ATTACK_SECONDS)
	if _hop_left > 0.0:
		_hop_left = maxf(_hop_left - delta, 0.0)
		offset.y -= _hop_px * sin(PI * _hop_left / HOP_SECONDS)
	visual.position = offset.round()


func _advance_death(delta: float) -> void:
	_death_age += delta
	if _death_age <= DEATH_HOLD_SECONDS:
		return
	if not _poofed:
		_poofed = true
		var parent: Node = fx_parent if fx_parent != null else get_parent()
		var middle: Vector2 = body_center()
		var side: float = float(visual.row_art_rect().size.x) * 0.3
		FxStrip.spawn(parent, EnemyView.DUST_FX, middle + Vector2(-side, 2))
		FxStrip.spawn(parent, EnemyView.DUST_FX, middle + Vector2(side, 3), true, FxStrip.FPS * 0.8)
		FxStrip.spawn(parent, EnemyView.DUST_FX, middle - Vector2(0, 3), true, FxStrip.FPS * 0.7)
	var t: float = clampf((_death_age - DEATH_HOLD_SECONDS) / DEATH_FADE_SECONDS, 0.0, 1.0)
	visual.set_faded(1.0 - t)
	shadow.follow_alpha(1.0 - t)
	if t >= 1.0:
		queue_free()


func _use_sheet(animal: EntityState) -> bool:
	var sheet: StringName = AnimalLooks.sheet_for(animal)
	if sheet == visual.sheet_id:
		return true
	_pose = &""
	if not visual.setup(sheet):
		return false
	_height = visual.full_height()
	shadow.set_size(DropShadow.enemy_size(animal.radius, _flying))
	return true


func _show() -> void:
	visible = _awake and rider == 0
	set_process(visible)

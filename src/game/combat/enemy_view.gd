class_name EnemyView
extends InterpolatedBody
## One enemy entity (EntityState kind enemy) on the map: an InterpolatedBody (smooth
## whole-pixel motion between ticks, one tick behind the newest state) whose `Visual`
## is an AnimatedCharacter with the EnemyDef's sheet, plus its EnemyHpBar. EnemiesView
## creates it, feeds it every tick (push_state) and forwards hits and the death. The
## node origin is the feet (the y-sort point). View only: shows state and events, never
## changes them; timings come from the core constants.
##
## Each frame it draws the pushed step the render clock is in (drawn_segment()): it
## walks (the sheet's move loop) while that step has length and no knockback ran in it,
## at a rate scaled by the step's length over a step at the def's speed, and faces the
## facing of that tick (one-row sheets ignore facing). Knockback is visible as the
## interpolated push itself (Motion: 2 px per tick for 3 ticks).
##
## - on_hit(): hurt pose for the enemy's hit invulnerability
##   (Combat.ENEMY_HIT_INVULNERABLE_TICKS) and a white flash (2 frames); the HP bar shows
##   from the first hit on.
## - die(): hurt pose + flash, held DEATH_HOLD_SECONDS, then it rises 2 px and fades
##   over DEATH_FADE_SECONDS with a death_poof at the body centre, then frees itself.
## - play_windup(attack_id, ticks): the telegraph for task 16b (call it when the enemy
##   AI of task 15b reports a wind-up start in `entity.ai`): holds the attack's first
##   frame for the wind-up, then plays the strike.

const CHARACTER_SCENE: PackedScene = preload("res://src/game/anim/animated_character.tscn")
const HURT_ACTION: StringName = &"hurt"
const ATTACK_ACTION: StringName = &"attack"
const HURT_SECONDS: float = float(Combat.ENEMY_HIT_INVULNERABLE_TICKS) / float(ClockState.TICKS_PER_SECOND)
const DEATH_HOLD_SECONDS: float = 0.15
const DEATH_FADE_SECONDS: float = 0.25
const DEATH_FLASH_FRAMES: int = 3
const DEATH_RISE_PX: float = 2.0
const DEATH_FX: StringName = &"death_poof"
## Walk-cycle rate limits (as CharacterMotion).
const MIN_WALK_SCALE: float = 0.5
const MAX_WALK_SCALE: float = 1.6

var entity_id: int = 0
var def_id: StringName = &""
var visual: AnimatedCharacter = null
var hp_bar: EnemyHpBar = null
## Where the death poof goes (null = the parent).
var fx_parent: Node = null
var max_hp: int = 1
var hp: int = 0
var was_hit: bool = false

var _step_px: float = 1.0
var _dying: bool = false
var _death_elapsed: float = 0.0
var _poofed: bool = false
## Per pushed tick (aligned): tick, facing, knockback running in that step.
var _hist_ticks: PackedInt32Array = PackedInt32Array()
var _hist_facing: Array[Vector2i] = []
var _hist_forced: Array[bool] = []


func _init() -> void:
	name = "Enemy"
	visual = CHARACTER_SCENE.instantiate() as AnimatedCharacter
	visual.name = "Visual"
	add_child(visual)
	hp_bar = EnemyHpBar.new()
	add_child(hp_bar)


## Shows `entity` (its def's sheet, HP) at tick `tick`. False when the sheet is missing.
func setup(entity: EntityState, tick: int) -> bool:
	entity_id = entity.id
	def_id = entity.def_id
	name = "Enemy%d" % entity.id
	var def: EnemyDef = Enemies.def_of(entity)
	var sheet: StringName = entity.def_id
	if def != null:
		max_hp = maxi(def.hp, 1)
		_step_px = maxf(def.speed / float(ClockState.TICKS_PER_SECOND), 0.01)
		if not def.sprite.is_empty():
			sheet = def.sprite
	else:
		max_hp = maxi(entity.hp, 1)
	var ok: bool = visual.setup(sheet)
	push_state(entity, tick)
	return ok


## The authoritative state of `entity` at tick `tick` (once per tick).
func push_state(entity: EntityState, tick: int) -> void:
	push_position(entity.position, tick)
	if not _hist_ticks.is_empty() and _hist_ticks[_hist_ticks.size() - 1] == tick:
		_hist_facing[_hist_facing.size() - 1] = entity.facing
		_hist_forced[_hist_forced.size() - 1] = entity.forced_ticks_left > 0
	else:
		_hist_ticks.append(tick)
		_hist_facing.append(entity.facing)
		_hist_forced.append(entity.forced_ticks_left > 0)
		if _hist_ticks.size() > HISTORY_SIZE:
			_hist_ticks.remove_at(0)
			_hist_facing.remove_at(0)
			_hist_forced.remove_at(0)
	hp = entity.hp
	hp_bar.set_values(hp, max_hp, was_hit, visual.art_height())


## A hit for `damage` leaving `hp_left` (crit is shown by the damage number).
func on_hit(_damage: int, _crit: bool, hp_left: int) -> void:
	was_hit = true
	hp = hp_left
	hp_bar.set_values(hp, max_hp, was_hit, visual.art_height())
	if _dying:
		return
	if visual.has_action(HURT_ACTION):
		visual.play_action(HURT_ACTION, HURT_SECONDS)
	visual.flash()


## Starts the death look; the view frees itself when it is over.
func die() -> void:
	if _dying:
		return
	_dying = true
	_death_elapsed = 0.0
	hp_bar.visible = false
	if visual.has_action(HURT_ACTION):
		visual.play_action(HURT_ACTION, DEATH_HOLD_SECONDS + DEATH_FADE_SECONDS + 1.0)
	visual.flash(Color.WHITE, DEATH_FLASH_FRAMES)


func is_dying() -> bool:
	return _dying


## Wind-up telegraph (task 16b): holds the first frame of the attack animation for
## `attack_id` (attack_action()) for `ticks` simulation ticks, then plays its strike.
## False when the sheet has no attack animation.
func play_windup(attack_id: StringName, ticks: int) -> bool:
	if _dying:
		return false
	var action: StringName = attack_action(attack_id)
	if action.is_empty():
		return false
	return visual.hold_windup(float(maxi(ticks, 0)) / float(ClockState.TICKS_PER_SECOND), action)


## Sheet action for EnemyDef attack `attack_id`: an action of that name; else
## attack_a / attack_b / ... by the attack's index in the def (the troll's two
## patterns); else `attack`; &"" when the sheet has none.
func attack_action(attack_id: StringName) -> StringName:
	if not attack_id.is_empty() and visual.has_action(attack_id):
		return attack_id
	var def: EnemyDef = ContentDB.enemy(def_id)
	if def != null:
		for i: int in def.attacks.size():
			if SerialUtil.to_string_name(def.attacks[i].get("id")) == attack_id:
				var lettered: StringName = StringName("attack_%s" % char(97 + i))
				if visual.has_action(lettered):
					return lettered
				break
	if visual.has_action(ATTACK_ACTION):
		return ATTACK_ACTION
	return &""


## Feet-relative point just above the HP bar, where damage numbers start (world).
func number_anchor() -> Vector2:
	var top: float = position.y + EnemyHpBar.offset_for(visual.art_height()).y
	return Vector2(position.x, top - 1.0)


## Centre of the drawn sprite (world), for hit sparks and the death poof.
func body_center() -> Vector2:
	@warning_ignore("integer_division")
	return position - Vector2(0, visual.art_height() / 2)


func _process(delta: float) -> void:
	super(delta)
	update_visual(delta)


## One frame of the visual (after the position moved).
func update_visual(delta: float) -> void:
	if _dying:
		_advance_death(delta)
		return
	var segment: PackedVector2Array = drawn_segment()
	var index: int = _hist_ticks.find(drawn_tick())
	var forced: bool = index >= 0 and _hist_forced[index]
	if index >= 0:
		visual.set_facing(_hist_facing[index])
	var moving: bool = not forced and CharacterMotion.is_moving(segment[0], segment[1])
	visual.set_moving(moving, walk_scale(segment[0].distance_to(segment[1]), _step_px) if moving else 1.0)


## Walk-cycle rate for a drawn step of `length` px when a step at the def's speed is
## `step_px` px.
static func walk_scale(length: float, step_px: float) -> float:
	if step_px <= 0.0:
		return 1.0
	return clampf(length / step_px, MIN_WALK_SCALE, MAX_WALK_SCALE)


func _advance_death(delta: float) -> void:
	_death_elapsed += delta
	if _death_elapsed <= DEATH_HOLD_SECONDS:
		return
	if not _poofed:
		_poofed = true
		var parent: Node = fx_parent if fx_parent != null else get_parent()
		FxStrip.spawn(parent, DEATH_FX, body_center())
	var t: float = clampf((_death_elapsed - DEATH_HOLD_SECONDS) / DEATH_FADE_SECONDS, 0.0, 1.0)
	visual.set_faded(1.0 - t)
	visual.position = Vector2(0.0, -floorf(DEATH_RISE_PX * t))
	if t >= 1.0:
		queue_free()

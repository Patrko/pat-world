class_name DragonView
extends EnemyView
## The dragon (DragonSystem) on the map: an EnemyView that also flies, sleeps, roars and dies
## slowly. Everything it shows follows from its state in every tick, so it looks right for who
## joins in the middle of the fight; events only add the bursts (WastesFx `fx`).
##
## - asleep: nobody to fight and nothing moves: it lies in its nest and breathes, "z z" above;
##   it wakes with a roar when it notices somebody;
## - takeoff / flying / landing: `height` px above its ground point, where its shadow gets
##   smaller the higher it is (fx "dragon_shadow"); while it is up it spits a fireball
##   whenever new marks appear;
## - each new phase (DragonSystem.phase_of()) begins with a roar, a shake and a flash of its
##   outline; from phase 2 on the outline keeps a faint ember glow, stronger in phase 3;
## - its hurt pose comes at most every HURT_PAUSE seconds, or it would only twitch;
## - death: it falls in the four frames of its sheet while flames burst from it, then its
##   loot bursts out and it is gone.
## Its HP are on the BossBar, not over its head.

const HIGH_PX: float = 56.0
const DEATH_ACTION: StringName = &"death"
const ROAR_ACTION: StringName = &"summon"
const SPIT_ACTION: StringName = &"fireball"
const LAND_ACTION: StringName = &"land"
const TAKEOFF_ACTION: StringName = &"takeoff"
const FLY_ACTION: StringName = &"fly"
## The frame of DEATH_ACTION in which it lies with closed eyes.
const SLEEP_FRAME: int = 1
const SLEEP_AFTER: float = 1.0
const ROAR_SECONDS: float = 0.9
const SPIT_SECONDS: float = 0.35
const HURT_PAUSE: float = 1.6
const DEATH_SECONDS: float = 2.4
const LOOT_AT: float = 1.7
const EMBER: Color = Color("ff8a1f")
## Alpha of the outline glow per phase.
const GLOWS: Array[float] = [0.0, 0.0, 0.2, 0.4]
const ROAR_GLOW: float = 0.6
const PHASE_FLASH_SECONDS: float = 1.4
const STRIKES: Dictionary[StringName, float] = {
	DragonSystem.CLAW: 0.3, DragonSystem.TAIL: 0.42, DragonSystem.BREATH: 0.7, DragonSystem.SHOCKWAVE: 0.5,
}

## It roars, in phase `now`.
signal roared(now: int)

var fx: WastesFx = null
## Pixels above the ground point now.
var height: float = 0.0
var phase: int = 0
var is_asleep: bool = false

var _air_shadow: Sprite2D = null
var _bubble: SleepBubble = null
var _look: ShaderMaterial = null
var _ai: StringName = &""
var _until: int = 0
var _marks: int = 0
var _is_calm: bool = false
var _calm_time: float = 0.0
var _roar_waits: bool = false
var _phase_flash: float = 0.0
var _hurt_pause: float = 0.0
var _time: float = 0.0
var _burst_left: float = 0.0
var _loot_burst: bool = false


func _init() -> void:
	super()
	hp_bar.modulate.a = 0.0
	_air_shadow = Sprite2D.new()
	_air_shadow.name = "AirShadow"
	_air_shadow.visible = false
	FxSheet.of(&"dragon_shadow").apply_to(_air_shadow)
	add_child(_air_shadow)
	move_child(_air_shadow, 0)
	_bubble = SleepBubble.new()
	add_child(_bubble)
	_look = ShaderMaterial.new()
	_look.shader = PowerLook.SHADER
	_look.set_shader_parameter(&"cell_height", 48.0)


func setup(entity: EntityState, tick: int) -> bool:
	phase = DragonSystem.phase_of(entity)
	_marks = SerialUtil.to_array(entity.ai.get(DragonSystem.KEY_MARKS)).size()
	var ok: bool = super(entity, tick)
	_calm_time = SLEEP_AFTER
	_show_glow()
	return ok


func push_state(entity: EntityState, tick: int) -> void:
	super(entity, tick)
	var was: StringName = _ai
	_ai = entity.ai_state
	_until = EnemyAI.get_int(entity, DragonSystem.KEY_PHASE_UNTIL)
	_is_calm = EnemyAI.target_of(entity) == 0 and (_ai == EnemyAI.STATE_IDLE or _ai == EnemyAI.STATE_WANDER) \
			and entity.velocity.length_squared() < 0.01
	if _ai == DragonSystem.STATE_TAKEOFF and was != _ai:
		visual.play_action(TAKEOFF_ACTION, float(maxi(_until - tick, 1)) / float(ClockState.TICKS_PER_SECOND))
	var marks: int = SerialUtil.to_array(entity.ai.get(DragonSystem.KEY_MARKS)).size()
	if marks > _marks and _ai == DragonSystem.STATE_FLYING:
		visual.play_action(SPIT_ACTION, SPIT_SECONDS)
		if fx != null:
			fx.dragon_spits(self)
	_marks = marks
	var now: int = DragonSystem.phase_of(entity)
	if now > phase:
		_roar_waits = true
	phase = now


func strike_seconds(attack_id: StringName) -> float:
	return STRIKES.get(attack_id, STRIKE_SECONDS)


func on_attacked(attack_id: StringName) -> bool:
	if _dying:
		return false
	if attack_id == DragonSystem.SHOCKWAVE:
		_ai = EnemyAI.STATE_ATTACK
		visual.set_loop_override(&"")
		visual.position = Vector2.ZERO
		height = 0.0
		return visual.play_action(LAND_ACTION, strike_seconds(attack_id))
	return super(attack_id)


## Roars as soon as it is free to (it called helpers, or a new phase begins).
func roar_soon() -> void:
	_roar_waits = true


func show_notice() -> void:
	super()
	if is_asleep or _calm_time > 0.0:
		_calm_time = 0.0
		_wake()
		roar_soon()


func on_hit(damage: int, crit: bool, hp_left: int) -> void:
	if _hurt_pause <= 0.0 and visual.get_action().is_empty() and not _is_winding:
		_hurt_pause = HURT_PAUSE
		super(damage, crit, hp_left)
		return
	was_hit = true
	hp = hp_left
	visual.flash()


func marker_offset() -> Vector2:
	return Vector2(0, -float(visual.art_height()) - 4.0)


func number_anchor() -> Vector2:
	return position - Vector2(0.0, float(visual.art_height()) + 3.0 + height)


func body_center() -> Vector2:
	return super() - Vector2(0.0, height)


## The mouth, for what comes out of it.
func mouth() -> Vector2:
	var side: Vector2 = Vector2(visual.get_facing())
	return position + Vector2(side.x * 20.0, -20.0 + side.y * 8.0 - height)


func die(_big: bool = false) -> void:
	if _dying:
		return
	_dying = true
	_death_elapsed = 0.0
	_clear_markers()
	_wake()
	visual.set_loop_override(&"")
	visual.play_action(DEATH_ACTION, DEATH_SECONDS)
	visual.flash(Color.WHITE, BOSS_DEATH_FLASH_FRAMES)
	_set_glow(ROAR_GLOW)


func update_visual(delta: float) -> void:
	_time += delta
	if _dying:
		_advance_fall(delta)
		return
	super(delta)
	_hurt_pause = maxf(_hurt_pause - delta, 0.0)
	_update_height()
	_update_sleep(delta)
	if _roar_waits and _ai == DragonSystem.STATE_TAKEOFF:
		# Phase 3 begins with a flight: it roars on the way up.
		_roar(false)
	elif _roar_waits and visual.get_action().is_empty() and height <= 0.0 and not _is_winding:
		_roar()
	if _phase_flash > 0.0:
		_phase_flash -= delta
		_show_glow()
	elif phase >= 3:
		_show_glow()


func _update_height() -> void:
	# In ticks of the render clock, like the position.
	var left: float = maxf(float(_until) - render_tick(), 0.0)
	match _ai:
		DragonSystem.STATE_TAKEOFF:
			var t: float = 1.0 - left / float(DragonSystem.TAKEOFF_TICKS)
			height = HIGH_PX * smoothstep(0.5, 1.0, t)
		DragonSystem.STATE_FLYING:
			height = HIGH_PX + roundf(2.0 * sin(_time * 5.0))
		DragonSystem.STATE_LANDING:
			var part: float = left / float(maxi(_landing_ticks(), 1))
			height = HIGH_PX * clampf(part * 2.2, 0.0, 1.0)
		_:
			height = 0.0
	height = roundf(height)
	var is_up: bool = height > 3.0 and (_ai != DragonSystem.STATE_TAKEOFF or visual.get_action() != TAKEOFF_ACTION)
	visual.set_loop_override(FLY_ACTION if is_up else &"")
	visual.position = Vector2(0.0, -height)
	shadow.visible = height < 4.0
	_air_shadow.visible = not shadow.visible
	if _air_shadow.visible:
		var size: int = 0 if height > HIGH_PX * 0.7 else 1 if height > HIGH_PX * 0.35 else 2
		_air_shadow.frame = size * 2 + int(_time * 5.0) % 2


func _landing_ticks() -> int:
	var def: EnemyDef = ContentDB.enemy(def_id)
	return EnemyDef.attack_windup_ticks(DragonSystem.attack_of(def, DragonSystem.SHOCKWAVE)) if def != null else 1


func _update_sleep(delta: float) -> void:
	_calm_time = _calm_time + delta if _is_calm else 0.0
	is_asleep = _calm_time >= SLEEP_AFTER and visual.get_action().is_empty()
	visual.set_pose(DEATH_ACTION if is_asleep else &"", SLEEP_FRAME)
	_bubble.update(is_asleep, -30, delta)
	if is_asleep and fx != null and fmod(_time, 2.6) < delta:
		fx.dragon_snores(self)


func _wake() -> void:
	is_asleep = false
	visual.set_pose(&"")
	_bubble.update(false, 0, 0.0)


func _roar(with_pose: bool = true) -> void:
	_roar_waits = false
	if with_pose:
		visual.play_action(ROAR_ACTION, ROAR_SECONDS)
	_phase_flash = PHASE_FLASH_SECONDS
	roared.emit(phase)
	if fx != null:
		fx.dragon_roars(self, phase)


func _show_glow() -> void:
	var alpha: float = GLOWS[clampi(phase, 0, 3)]
	if _phase_flash > 0.0:
		alpha = ROAR_GLOW
	elif phase >= 3 and AccessOptions.allows_flashing():
		alpha = 0.3 if int(_time * 3.0) % 2 == 0 else 0.45
	_set_glow(alpha)


func _set_glow(alpha: float) -> void:
	_look.set_shader_parameter(&"edge_glow", Color(EMBER, alpha))
	visual.set_look(_look if alpha > 0.0 else null)


func _advance_fall(delta: float) -> void:
	_death_elapsed += delta
	height = maxf(height - delta * 160.0, 0.0)
	visual.position = Vector2(0.0, -roundf(height))
	_air_shadow.visible = false
	shadow.visible = true
	if fx != null:
		_burst_left -= delta
		if _burst_left <= 0.0 and _death_elapsed < LOOT_AT:
			_burst_left = 0.2
			fx.dragon_burns_out(self)
		if not _loot_burst and _death_elapsed >= LOOT_AT:
			_loot_burst = true
			fx.dragon_bursts(self)
	if _death_elapsed >= DEATH_SECONDS - 0.05:
		queue_free()
		return
	shadow.follow_alpha(clampf((DEATH_SECONDS - _death_elapsed) / 0.6, 0.0, 1.0))

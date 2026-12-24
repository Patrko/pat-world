class_name EnemyView
extends InterpolatedBody
## One enemy entity (EntityState kind enemy) on the map: an InterpolatedBody (smooth
## whole-pixel motion between ticks, one tick behind the newest state) whose `Visual`
## is an AnimatedCharacter with the EnemyDef's sheet over a DropShadow sized from the
## def (DropShadow.enemy_size, task 23c), plus its EnemyHpBar. EnemiesView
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
## - play_windup(attack_id, ticks) (enemy_windup, task 16b): holds the attack's first
##   frame (the sheet's wind-up pose) for the wind-up plus WINDUP_SLACK_SECONDS;
##   on_attacked() (enemy_attacked) releases it, so the strike frames start on the hit,
##   or plays the attack at once when no pose is held. The ground shape is Telegraph's.
##   The pose follows the state (_keep_windup()): it is there too for who joins in the
##   middle, and waits while a stunned enemy's wind-up waits. A hit during it only flashes.
## - on_effect_hit(): damage of a status effect: the bar and a faint flash in its colour.
## - The small ones of a fire slime have their own sheet (SMALL_SUFFIX).
## - show_notice() (entering notice): a "!" pops above the head (EnemyMarker);
##   show_flee() (entering flee): a sweat drop and a dust puff behind it.
## - die(big): `big` (the lair boss) holds and flashes longer, then bursts into a ring of
##   death poofs and a gold ring (CombatViews shakes the screen on boss_defeated).
## - crumble() (night-only kinds at dawn, enemy_despawned "dawn"): trembles, then falls
##   apart into bone chips (CrumbleFx) with a dust puff and fades; no white flash.

const CHARACTER_SCENE: PackedScene = preload("res://src/game/anim/animated_character.tscn")
const HURT_ACTION: StringName = &"hurt"
const SMALL_SUFFIX: String = "_small"
const ATTACK_ACTION: StringName = &"attack"
const HURT_SECONDS: float = float(Combat.ENEMY_HIT_INVULNERABLE_TICKS) / float(ClockState.TICKS_PER_SECOND)
const DEATH_HOLD_SECONDS: float = 0.15
const DEATH_FADE_SECONDS: float = 0.25
const DEATH_FLASH_FRAMES: int = 3
const DEATH_RISE_PX: float = 2.0
const DEATH_FX: StringName = &"death_poof"
const DUST_FX: StringName = &"dust_puff"
## Extra time the wind-up pose may be held waiting for enemy_attacked (the strike event
## normally releases it on time; this only bounds a missing event).
const WINDUP_SLACK_SECONDS: float = 0.15
## Strike frames after the release (AnimatedCharacter.WINDUP_STRIKE_SECONDS).
const STRIKE_SECONDS: float = AnimatedCharacter.WINDUP_STRIKE_SECONDS
## Boss death: longer hold with more flash frames, a longer fade, poofs around the body.
const BOSS_DEATH_HOLD_SECONDS: float = 0.4
const BOSS_DEATH_FADE_SECONDS: float = 0.5
const BOSS_DEATH_FLASH_FRAMES: int = 8
const BOSS_POOF_OFFSETS: Array[Vector2] = [Vector2(0, 0), Vector2(-10, -5), Vector2(10, -5), Vector2(-7, 6),
		Vector2(7, 6)]
const BOSS_POOF_STAGGER_SECONDS: float = 0.06
const BOSS_RING_COLOR: Color = Color("ffd23f") # GOLD (SPEC 9.1)
const BOSS_RING_SECONDS: float = 0.4
## Dawn crumble: tremble, then fade while the chips fall.
const CRUMBLE_TREMBLE_SECONDS: float = 0.15
const CRUMBLE_TREMBLE_STEP_SECONDS: float = 0.04
const CRUMBLE_FADE_SECONDS: float = 0.2
## Walk-cycle rate limits (as CharacterMotion).
const MIN_WALK_SCALE: float = 0.5
const MAX_WALK_SCALE: float = 1.6

var entity_id: int = 0
var def_id: StringName = &""
## Ground shadow (task 23c), sized from the def's body radius (smaller when flying),
## drawn under `visual` and fading with it; it stays put while the visual rises or
## trembles.
var shadow: DropShadow = null
var visual: AnimatedCharacter = null
var hp_bar: EnemyHpBar = null
## Where the death poof goes (null = the parent).
var fx_parent: Node = null
var max_hp: int = 1
var hp: int = 0
var was_hit: bool = false
## Room a name takes above the health bar (EliteLook): markers and numbers go above it.
var name_room: float = 0.0

var _step_px: float = 1.0
var _dying: bool = false
var _is_winding: bool = false
var _big_death: bool = false
var _crumbling: bool = false
var _death_elapsed: float = 0.0
var _poofed: bool = false
var _boss_poofs_left: Array[Vector2] = []
## Per pushed tick (aligned): tick, facing, knockback running in that step.
var _hist_ticks: PackedInt32Array = PackedInt32Array()
var _hist_facing: Array[Vector2i] = []
var _hist_forced: Array[bool] = []


func _init() -> void:
	name = "Enemy"
	shadow = DropShadow.create(DropShadow.CHARACTER_SIZE)
	add_child(shadow)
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
		max_hp = Enemies.max_hp(entity)
		_step_px = maxf(def.speed / float(ClockState.TICKS_PER_SECOND), 0.01)
		if not def.sprite.is_empty():
			sheet = def.sprite
		if Enemies.is_minor(entity) and ResourceLoader.exists("%s%s%s.json" % [AnimatedCharacter.CHARS_DIR, sheet, SMALL_SUFFIX]):
			sheet = StringName(String(sheet) + SMALL_SUFFIX)
		shadow.set_size(DropShadow.enemy_size(entity.radius if entity.radius > 0.0 else def.body_radius_px,
				Enemies.is_flying(entity)))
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
	_keep_windup(entity)


## See the class comment.
func _keep_windup(entity: EntityState) -> void:
	_is_winding = entity.ai_state == EnemyAI.STATE_WINDUP
	if not _is_winding or _dying:
		return
	var left: int = EnemyAI.windup_left_of(entity)
	if left <= 0:
		return
	if not visual.extend_windup(float(left) / float(ClockState.TICKS_PER_SECOND) + WINDUP_SLACK_SECONDS) \
			and visual.get_action().is_empty():
		play_windup(EnemyAI.attack_id_of(entity), left)


## A hit for `damage` leaving `hp_left` (crit is shown by the damage number).
func on_hit(_damage: int, _crit: bool, hp_left: int) -> void:
	was_hit = true
	hp = hp_left
	hp_bar.set_values(hp, max_hp, was_hit, visual.art_height())
	if _dying:
		return
	if visual.has_action(HURT_ACTION) and not (_is_winding and visual.is_winding_up()):
		visual.play_action(HURT_ACTION, HURT_SECONDS)
	visual.flash()


## Damage of a status effect in `color`, leaving `hp_left`.
func on_effect_hit(hp_left: int, color: Color) -> void:
	was_hit = true
	hp = hp_left
	hp_bar.set_values(hp, max_hp, was_hit, visual.art_height())
	if not _dying:
		visual.flash(Color(color, 0.45))


## Seconds of the strike frames of `attack_id`.
func strike_seconds(_attack_id: StringName) -> float:
	return STRIKE_SECONDS


## Starts the death look (`big`: the boss's); the view frees itself when it is over.
func die(big: bool = false) -> void:
	if _dying:
		return
	_dying = true
	_big_death = big
	_death_elapsed = 0.0
	hp_bar.visible = false
	_clear_markers()
	if visual.has_action(HURT_ACTION):
		visual.play_action(HURT_ACTION, _hold_seconds() + _fade_seconds() + 1.0)
	visual.flash(Color.WHITE, BOSS_DEATH_FLASH_FRAMES if big else DEATH_FLASH_FRAMES)
	if big:
		_boss_poofs_left = BOSS_POOF_OFFSETS.duplicate()


## Dawn crumble (night-only kinds): the view frees itself when it is over.
func crumble() -> void:
	if _dying:
		return
	_dying = true
	_crumbling = true
	_death_elapsed = 0.0
	hp_bar.visible = false
	_clear_markers()
	if visual.has_action(HURT_ACTION):
		visual.play_action(HURT_ACTION, CRUMBLE_TREMBLE_SECONDS + CRUMBLE_FADE_SECONDS + 1.0)


func is_dying() -> bool:
	return _dying


func is_crumbling() -> bool:
	return _crumbling


## Wind-up (task 16b): holds the first frame of the attack animation for `attack_id`
## (attack_action()) for `ticks` simulation ticks plus WINDUP_SLACK_SECONDS; the strike
## frames start on on_attacked(). False when the sheet has no attack animation.
func play_windup(attack_id: StringName, ticks: int) -> bool:
	if _dying:
		return false
	var action: StringName = attack_action(attack_id)
	if action.is_empty():
		return false
	var hold: float = float(maxi(ticks, 0)) / float(ClockState.TICKS_PER_SECOND) + WINDUP_SLACK_SECONDS
	return visual.hold_windup(hold, action, strike_seconds(attack_id))


## The strike of `attack_id` (enemy_attacked): releases the held wind-up pose, or plays
## the attack frames now when none is held. False when nothing could be shown.
func on_attacked(attack_id: StringName) -> bool:
	if _dying:
		return false
	if visual.release_windup():
		return true
	var action: StringName = attack_action(attack_id)
	if action.is_empty():
		return false
	return visual.play_action(action, strike_seconds(attack_id))


## A "!" above the head (the enemy noticed a player).
func show_notice() -> void:
	if _dying:
		return
	_clear_markers()
	add_child(EnemyMarker.notice(marker_offset()))


## Sweat drop by the head and a dust puff at the feet (it starts fleeing).
func show_flee() -> void:
	if _dying:
		return
	add_child(EnemyMarker.sweat(Vector2(5, -visual.art_height() + 2)))
	var parent: Node = fx_parent if fx_parent != null else get_parent()
	if parent != null:
		FxStrip.spawn(parent, DUST_FX, position - Vector2(0, 3), false)


## Feet-relative bottom centre of a marker: just above the HP bar's place.
func marker_offset() -> Vector2:
	return Vector2(0, EnemyHpBar.offset_for(visual.art_height()).y - 1.0 - name_room)


func _clear_markers() -> void:
	for child: Node in get_children():
		if child is EnemyMarker:
			child.queue_free()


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
	return Vector2(position.x, top - 1.0 - name_room)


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
		shadow.follow_alpha(visual.modulate.a)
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


func _hold_seconds() -> float:
	if _crumbling:
		return CRUMBLE_TREMBLE_SECONDS
	return BOSS_DEATH_HOLD_SECONDS if _big_death else DEATH_HOLD_SECONDS


func _fade_seconds() -> float:
	if _crumbling:
		return CRUMBLE_FADE_SECONDS
	return BOSS_DEATH_FADE_SECONDS if _big_death else DEATH_FADE_SECONDS


func _advance_death(delta: float) -> void:
	_death_elapsed += delta
	var parent: Node = fx_parent if fx_parent != null else get_parent()
	var hold: float = _hold_seconds()
	if _crumbling and _death_elapsed <= hold:
		# Tremble: 1 px left / right in whole pixels.
		var step: int = int(_death_elapsed / CRUMBLE_TREMBLE_STEP_SECONDS)
		visual.position = Vector2(1.0 if step % 2 == 0 else -1.0, 0.0)
		return
	if _big_death:
		# Flash the hold away in bursts, then the poof ring (staggered).
		if _death_elapsed <= hold:
			return
		var since: float = _death_elapsed - hold
		while not _boss_poofs_left.is_empty() \
				and since >= BOSS_POOF_STAGGER_SECONDS * float(BOSS_POOF_OFFSETS.size() - _boss_poofs_left.size()):
			var offset: Vector2 = _boss_poofs_left.pop_front()
			if parent != null:
				FxStrip.spawn(parent, DEATH_FX, body_center() + offset)
		if not _poofed:
			_poofed = true
			if parent != null:
				ArcFlash.ring(parent, body_center(), 6.0, 30.0, BOSS_RING_COLOR, 1.0, BOSS_RING_SECONDS)
	elif _death_elapsed <= hold:
		return
	if not _poofed:
		_poofed = true
		if parent != null:
			if _crumbling:
				visual.position = Vector2.ZERO
				CrumbleFx.spawn(parent, position, visual.art_height(), entity_id)
				FxStrip.spawn(parent, DUST_FX, position - Vector2(0, 4), false)
			else:
				FxStrip.spawn(parent, DEATH_FX, body_center())
	var t: float = clampf((_death_elapsed - hold) / _fade_seconds(), 0.0, 1.0)
	visual.set_faded(1.0 - t)
	if not _crumbling:
		visual.position = Vector2(0.0, -floorf(DEATH_RISE_PX * t))
	if t >= 1.0 and _boss_poofs_left.is_empty():
		queue_free()

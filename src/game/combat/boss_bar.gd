class_name BossBar
extends CanvasLayer
## Boss HP bar (task 16b) at the top centre of the screen, on its own canvas layer (the
## HUD's, so the night tint never touches it): the boss's EnemyDef display_name in the
## 5x7 pixel font (text colour, 1 px INK outline) above a WIDTH x HEIGHT bar in the
## enemy HP bar style (EnemyHpBar: bar-track colour, health-red fill from the left, at
## least 1 px while alive) with a 1 px INK frame. A hit leaves a pale trail over the
## lost part that drains after TRAIL_HOLD_SECONDS. Marks on it show where the dragon's phases
## begin.
##
## Shown (boss_for()) for a lair boss (EnemyDef.lair_boss) that is alive and either
## engaged with the local player (its ai target is that player) or damaged (HP below its
## def's) and within SHOW_RANGE_TILES tiles of the player. update_from() once per frame
## (CombatViews). View only.

const LAYER: int = 5
const WIDTH: int = 120
const HEIGHT: int = 4
const MARGIN: int = 4
## Gap between the name and the bar.
const GAP: int = 1
const SHOW_RANGE_TILES: int = 20
const TRAIL_HOLD_SECONDS: float = 0.25
## The trail drains this share of the max HP per second.
const TRAIL_DRAIN_PER_SECOND: float = 0.6
const FONT: FontFile = preload("res://assets/placeholder/ui/font_5x7.fnt")
const FONT_SIZE: int = 8
## SPEC 9.1 palette: UI_EDGE frame and text outline, UI_TRACK track, RED health, CREAM
## text, PARCHMENT trail.
const EDGE_COLOR: Color = Color("0e0a1c")
const TRACK_COLOR: Color = Color("150e26")
const FILL_COLOR: Color = Color("ff4d4d")
const TEXT_COLOR: Color = Color("fff6e0")
const TRAIL_COLOR: Color = Color("f2e2c0")
const DRAGON_PHASES: Array[float] = [DragonSystem.PHASE_2_BELOW, DragonSystem.PHASE_3_BELOW]
const NO_PHASES: Array[float] = []
const PHASE_COLOR: Color = Color("ffd23f") # GOLD

## Entity id of the boss shown (0 = none).
var boss_id: int = 0
var title: String = ""
## Shares of the HP at which the boss gets a new phase (the dragon), marked on the bar.
var phases: Array[float] = []
var hp: int = 0
var max_hp: int = 1
## HP the pale trail reaches down to.
var trail_hp: float = 0.0

var _canvas: Node2D = null
var _trail_hold: float = 0.0


func _init() -> void:
	name = "BossBar"
	layer = LAYER
	_canvas = Node2D.new()
	_canvas.name = "Bar"
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)
	_canvas.visible = false


## The lair boss to show for player `player_id` in `state` (see the class comment), or
## null. Several bosses: the lowest id.
static func boss_for(state: GameState, player_id: int) -> EntityState:
	var player: PlayerState = state.players.get(player_id, null) if state != null else null
	if player == null:
		return null
	var best: EntityState = null
	for id: int in state.entities:
		var e: EntityState = state.entities[id]
		if e.kind != EntityState.KIND_ENEMY or (best != null and id > best.id):
			continue
		var def: EnemyDef = Enemies.def_of(e)
		if def != null and should_show(e, def, player):
			best = e
	return best


## True when the bar shows boss `entity` (def `def`) to `player`.
static func should_show(entity: EntityState, def: EnemyDef, player: PlayerState) -> bool:
	if not def.lair_boss or entity.hp <= 0 or player == null:
		return false
	if EnemyAI.target_of(entity) == player.id:
		return true
	var range_px: float = float(SHOW_RANGE_TILES * WorldMap.TILE_SIZE)
	return entity.hp < Enemies.max_hp(entity) and entity.position.distance_to(player.position) <= range_px


## Filled pixels of the bar for `p_hp` of `p_max_hp` (as EnemyHpBar.fill_width).
static func fill_width(p_hp: float, p_max_hp: int) -> int:
	if p_hp <= 0.0 or p_max_hp <= 0:
		return 0
	return clampi(ceili(float(WIDTH) * p_hp / float(p_max_hp)), 1, WIDTH)


func is_shown() -> bool:
	return _canvas.visible


## One frame: shows / hides and follows the boss's HP.
func update_from(state: GameState, player_id: int, delta: float) -> void:
	var boss: EntityState = boss_for(state, player_id)
	if boss == null:
		if _canvas.visible:
			_canvas.visible = false
			boss_id = 0
		return
	var def: EnemyDef = Enemies.def_of(boss)
	if boss.id != boss_id:
		boss_id = boss.id
		title = def.display_name if not def.display_name.is_empty() else String(def.id)
		phases = DRAGON_PHASES if DangerRules.is_dragon(boss) else NO_PHASES
		hp = boss.hp
		trail_hp = float(boss.hp)
		_trail_hold = 0.0
	max_hp = Enemies.max_hp(boss)
	if boss.hp < hp:
		_trail_hold = TRAIL_HOLD_SECONDS
	hp = boss.hp
	if trail_hp < float(hp):
		trail_hp = float(hp)
	elif trail_hp > float(hp):
		if _trail_hold > 0.0:
			_trail_hold -= delta
		else:
			trail_hp = maxf(float(hp), trail_hp - TRAIL_DRAIN_PER_SECOND * float(max_hp) * delta)
	_canvas.visible = true
	_canvas.queue_redraw()


## Top-left of the bar on the screen (480 px wide viewport: centred).
func bar_origin() -> Vector2:
	var width: float = 480.0
	if is_inside_tree():
		width = _canvas.get_viewport_rect().size.x
	var name_h: float = ceilf(FONT.get_height(FONT_SIZE))
	@warning_ignore("integer_division")
	return Vector2(floorf(width * 0.5) - float(WIDTH / 2), float(MARGIN) + name_h + 2.0 + float(GAP))


func _on_draw() -> void:
	var origin: Vector2 = bar_origin()
	# Name: centred above the bar, with the font's outline.
	var size: Vector2 = FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	@warning_ignore("integer_division")
	var left: float = origin.x + float(WIDTH / 2) - roundf(ceilf(size.x) * 0.5)
	var baseline: Vector2 = Vector2(left, float(MARGIN) + 1.0 + FONT.get_ascent(FONT_SIZE))
	_canvas.draw_string_outline(FONT, baseline, title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 1, EDGE_COLOR)
	_canvas.draw_string(FONT, baseline, title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)
	# Frame, track, trail, fill.
	_canvas.draw_rect(Rect2(origin - Vector2.ONE, Vector2(WIDTH + 2, HEIGHT + 2)), EDGE_COLOR)
	_canvas.draw_rect(Rect2(origin, Vector2(WIDTH, HEIGHT)), TRACK_COLOR)
	var trail: int = fill_width(trail_hp, max_hp)
	if trail > 0:
		_canvas.draw_rect(Rect2(origin, Vector2(trail, HEIGHT)), TRAIL_COLOR)
	var fill: int = fill_width(float(hp), max_hp)
	if fill > 0:
		_canvas.draw_rect(Rect2(origin, Vector2(fill, HEIGHT)), FILL_COLOR)
	for share: float in phases:
		var x: float = origin.x + roundf(float(WIDTH) * share)
		_canvas.draw_rect(Rect2(x, origin.y - 2.0, 1, HEIGHT + 4), EDGE_COLOR)
		var is_over: bool = float(hp) <= float(max_hp) * share
		_canvas.draw_rect(Rect2(x - 1.0, origin.y + HEIGHT + 1.0, 3, 3), EDGE_COLOR)
		_canvas.draw_rect(Rect2(x, origin.y + HEIGHT + 2.0, 1, 1), FILL_COLOR if is_over else PHASE_COLOR)

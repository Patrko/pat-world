class_name GrapplePreview
extends Node2D
## What the grapple hook in the hand would do where the player aims (Grapple.plan, the rule
## itself): a dotted line to the place it holds on to, and where the player lands (or around
## the body it pulls) brackets. Grey with a cross when it would not work. Only for the player
## at this computer. The plan is made anew when the aim, the place or the tick changes. View
## only.

const GOOD: Color = Color("fff6e0") # CREAM
const LAND: Color = Color("ffd23f") # GOLD
const BAD: Color = Color("8c9cc8") # STONE
const INK: Color = Color("1a1230")
const DOT_EVERY: int = 6
const DOTS_PER_SECOND: float = 14.0
## Seconds a plan holds at least: making one looks at every body around.
const PLAN_SECONDS: float = 0.1
## Drawn this far above the ground, like the rope.
const LIFT: Vector2 = Vector2(0, -5)

var plan: Grapple.Plan = null
var from: Vector2 = Vector2.ZERO
var to: Vector2 = Vector2.ZERO
var _time: float = 0.0
var _key: Array = []
var _age: float = 0.0


func _init() -> void:
	name = "GrapplePreview"
	visible = false
	var light: CanvasItemMaterial = CanvasItemMaterial.new()
	light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = light


func clear() -> void:
	plan = null
	_key.clear()
	visible = false


## True when `player` holds a hook it could use now.
static func is_wanted(player: PlayerState) -> bool:
	return player != null and not player.fainted and not player.sleeping and player.mount == 0 \
			and player.dialogue_npc == 0 and Combat.weapon_of(player).style() == ItemDef.STYLE_GRAPPLE


## One frame: `feet` of the player as predicted, `drawn` as drawn, the aim at `point` (world px).
func update(state: GameState, player: PlayerState, feet: Vector2, drawn: Vector2, point: Vector2, delta: float) -> void:
	_time += delta
	var aim: Vector2 = CombatInput.aim(feet, point)
	if aim == Vector2.ZERO or player.forced_ticks_left > 0 or player.action_cooldown_ticks > 0:
		visible = false
		return
	var key: Array = [state.tick, feet, aim]
	_age += delta
	if plan == null or (key != _key and _age >= PLAN_SECONDS):
		_key = key
		_age = 0.0
		var reach: float = Combat.weapon_of(player).reach_px
		plan = Grapple.plan(state, player, feet, aim, reach)
		var end: Vector2 = Interaction.feet_center(feet) + aim * reach
		to = (end if plan.hook == Vector2.ZERO else plan.hook) + LIFT
	from = Interaction.feet_center(drawn) + LIFT
	visible = true
	queue_redraw()


func is_good() -> bool:
	return plan != null and plan.reason.is_empty()


func _draw() -> void:
	if plan == null:
		return
	var good: bool = is_good()
	var color: Color = GOOD if good else BAD
	var way: Vector2 = to - from
	var length: int = int(way.length())
	var shift: int = int(_time * DOTS_PER_SECOND) % DOT_EVERY if good else 0
	for i: int in range(8 + shift, length, DOT_EVERY):
		var at: Vector2 = (from + way * (float(i) / float(length))).round()
		draw_rect(Rect2(at - Vector2.ONE, Vector2(4, 4)), Color(INK, 0.55))
		draw_rect(Rect2(at, Vector2(2, 2)), color)
	if not good:
		_draw_cross(to.round())
		return
	if plan.body != null:
		_draw_brackets(plan.hook.round() + Vector2(0, -3), Vector2(10, 9), LAND)
	else:
		_draw_brackets(to.round(), Vector2(6, 6), GOOD)
		_draw_landing(plan.landing.round())


func _draw_cross(at: Vector2) -> void:
	for i: int in range(-3, 4):
		for p: Vector2 in [Vector2(i, i), Vector2(i, -i)]:
			draw_rect(Rect2(at + p - Vector2.ONE, Vector2(3, 3)), Color(INK, 0.6))
	for i: int in range(-3, 4):
		for p: Vector2 in [Vector2(i, i), Vector2(i, -i)]:
			draw_rect(Rect2(at + p, Vector2.ONE), BAD)


## Four corners around `at`, `half` px away.
func _draw_brackets(at: Vector2, half: Vector2, color: Color) -> void:
	var pulse: float = float(int(_time * 5.0) % 2)
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			var corner: Vector2 = at + Vector2(x, y) * (half + Vector2.ONE * pulse)
			for tint: Color in [Color(INK, 0.6), color]:
				var off: Vector2 = Vector2.ONE if tint != color else Vector2.ZERO
				draw_rect(Rect2(corner + off, Vector2(-3.0 * x, 1)).abs(), tint)
				draw_rect(Rect2(corner + off, Vector2(1, -3.0 * y)).abs(), tint)


## Two small feet rings where the player comes down.
func _draw_landing(feet: Vector2) -> void:
	var at: Vector2 = feet - Vector2(0, 2)
	var pulse: float = float(int(_time * 5.0) % 2)
	for ring: Array in [[Vector2(9 + pulse, 5), Color(INK, 0.55)], [Vector2(8 + pulse, 4), LAND]]:
		var half: Vector2 = ring[0]
		for i: int in 24:
			if i % 6 < 4:
				var p: Vector2 = at + Vector2.from_angle(TAU * float(i) / 24.0) * half
				draw_rect(Rect2(p.round(), Vector2(2, 1)), ring[1] as Color)

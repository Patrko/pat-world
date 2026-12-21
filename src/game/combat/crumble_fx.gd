class_name CrumbleFx
extends Node2D
## Bone chips of a skeleton crumbling at dawn (task 16b), drawn in code: CHIP_COUNT
## 1-2 px chips in bone colours start inside the body's art, pop up a little, fall
## with GRAVITY onto the ground line around the feet (one small bounce), lie there and
## fade out. Whole pixels, deterministic per seed (the entity id), no physics engine.
## It is world matter, so the night tint applies (no unshaded material). Frees itself
## after LIFE_SECONDS. View only.

const CHIP_COUNT: int = 14
const GRAVITY: float = 260.0
const LIFE_SECONDS: float = 1.0
## Chips start fading at this age.
const FADE_FROM_SECONDS: float = 0.7
const BOUNCE: float = 0.3
## Palette (tools/gen_placeholder_art.gd): PARCHMENT (bone), CREAM, TAN, INK.
## PARCHMENT (bone) x2, CREAM, TAN, INK (SPEC 9.1).
const COLORS: Array[Color] = [Color("f2e2c0"), Color("f2e2c0"), Color("fff6e0"), Color("d9b98a"), Color("1a1230")]


class Chip:
	extends RefCounted
	var pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var floor_y: float = 0.0
	var size: Vector2 = Vector2.ONE
	var color: Color = Color.WHITE
	var bounced: bool = false
	var resting: bool = false


var chips: Array[Chip] = []
var age: float = 0.0


## Chips of a body `art_height` px tall standing at `feet` (world), under `parent`.
static func spawn(parent: Node, feet: Vector2, art_height: int, seed_value: int) -> CrumbleFx:
	var fx: CrumbleFx = CrumbleFx.new()
	fx.name = "CrumbleFx"
	fx.position = InterpolatedBody.pixel_round(feet)
	fx.z_index = 1
	fx.build(art_height, seed_value)
	if parent != null:
		parent.add_child(fx)
	return fx


## Makes the chips (relative to the feet).
func build(art_height: int, seed_value: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(seed_value) & 0x7fffffff
	chips.clear()
	var top: float = -float(maxi(art_height, 4)) + 2.0
	for i: int in CHIP_COUNT:
		var c: Chip = Chip.new()
		c.pos = Vector2(rng.randf_range(-5.0, 5.0), rng.randf_range(top, -2.0))
		c.vel = Vector2(rng.randf_range(-24.0, 24.0), rng.randf_range(-40.0, -8.0))
		c.floor_y = float(rng.randi_range(-1, 2))
		c.size = Vector2(2, 1) if rng.randf() < 0.3 else Vector2.ONE
		c.color = COLORS[rng.randi_range(0, COLORS.size() - 1)]
		chips.append(c)


func _process(delta: float) -> void:
	advance(delta)


## Moves the chips by `delta`; frees the node after LIFE_SECONDS. False once over.
func advance(delta: float) -> bool:
	age += delta
	if age >= LIFE_SECONDS:
		queue_free()
		return false
	for c: Chip in chips:
		if c.resting:
			continue
		c.vel.y += GRAVITY * delta
		c.pos += c.vel * delta
		if c.pos.y >= c.floor_y and c.vel.y > 0.0:
			c.pos.y = c.floor_y
			if c.bounced:
				c.resting = true
				c.vel = Vector2.ZERO
			else:
				c.bounced = true
				c.vel = Vector2(c.vel.x * 0.5, -c.vel.y * BOUNCE)
	queue_redraw()
	return true


func _draw() -> void:
	var alpha: float = 1.0
	if age > FADE_FROM_SECONDS:
		alpha = clampf(1.0 - (age - FADE_FROM_SECONDS) / (LIFE_SECONDS - FADE_FROM_SECONDS), 0.0, 1.0)
	for c: Chip in chips:
		draw_rect(Rect2(c.pos.round(), c.size), Color(c.color, alpha))

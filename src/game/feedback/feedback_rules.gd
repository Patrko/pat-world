class_name FeedbackRules
extends RefCounted
## Pure view decisions of the world feedback (task 14): which chips a resource node
## throws, how a node goes when depleted, whole-pixel wobble / pop / squash curves,
## the crop-growth ripple stagger, the ground-item hop and magnet, the fly path of an
## item icon into the player and the "+N <item>" lines. Static, no nodes, no state
## changes; WorldFeedback, GroundItemsView and the tests call these.
##
## Curves are sampled in steps of STEP_SECONDS (30 Hz), so a squash reads as a few
## crisp poses at any frame rate, and every sprite rect they produce is whole pixels
## (pixel_rect()).

## Chip kinds (ChipParticles colours / textures in WorldFeedback).
const CHIP_WOOD: StringName = &"wood"
const CHIP_LEAF: StringName = &"leaf"
const CHIP_STONE: StringName = &"stone"
const CHIP_BRICK: StringName = &"brick"
const CHIP_BERRY: StringName = &"berry"
const CHIP_GRASS: StringName = &"grass"
const CHIP_CLAY: StringName = &"clay"
const CHIP_COPPER: StringName = &"copper"
const CHIP_IRON: StringName = &"iron"
const CHIP_DIRT: StringName = &"dirt"
const CHIP_SEED: StringName = &"seed"
const CHIP_WATER: StringName = &"water"
const CHIP_EMBER: StringName = &"ember"
const CHIP_SPARK: StringName = &"spark"

## How a depleted node goes (deplete_style()).
const DEPLETE_FELL: StringName = &"fell"
const DEPLETE_CRUMBLE: StringName = &"crumble"
const DEPLETE_PICK: StringName = &"pick"
const DEPLETE_POOF: StringName = &"poof"

const STEP_SECONDS: float = 1.0 / 30.0
## Node hit wobble (whole px per step, + = away from the player); 6 steps = 0.2 s.
const WOBBLE_STRONG: Array[int] = [2, -2, 1, -1, 1, 0]
const WOBBLE_WEAK: Array[int] = [1, -1, 1, 0, 0, 0]
## Grow pop: [time s, scale] keys (0.6 -> 1.1 -> 1.0).
const POP_KEYS: Array[Vector2] = [Vector2(0.0, 0.6), Vector2(0.1, 1.1), Vector2(0.2, 1.0)]
const POP_SECONDS: float = 0.2
## Structure placed: squash, stretch, settle ([time, scale x, scale y]).
const PLACE_KEYS: Array[Vector3] = [Vector3(0.0, 1.3, 0.6), Vector3(0.067, 0.85, 1.2),
		Vector3(0.133, 1.08, 0.94), Vector3(0.2, 1.0, 1.0)]
const PLACE_SECONDS: float = 0.2
## Door / chest: 1 px squash for this long.
const NUDGE_SECONDS: float = 0.067
## Structure removed: shrinks to nothing.
const SHRINK_SECONDS: float = 0.18
## Tree felled: squashes down to FELL_MIN_SCALE, leaning FELL_LEAN_PX away, fading.
const FELL_SECONDS: float = 0.4
const FELL_MIN_SCALE: float = 0.25
const FELL_LEAN_PX: int = 4
## Rock crumbling: flattens and widens, fading.
const CRUMBLE_SECONDS: float = 0.2
## Harvested crop: pops up RISE_PX and fades.
const HARVEST_SECONDS: float = 0.3
const HARVEST_RISE_PX: int = 6

## Crop growth ripple: delay per tile ring (Chebyshev distance) from the player, cap.
const STAGGER_SECONDS_PER_RING: float = 2.0 / 60.0
const STAGGER_MAX_SECONDS: float = 0.5
## Extra margin (px) around the camera view for "on screen".
const SCREEN_MARGIN_PX: float = 24.0

## Ground items: spawn hop, magnet.
const HOP_SECONDS: float = 0.3
const HOP_PX: float = 6.0
const MAGNET_RADIUS_PX: float = 24.0
## Part of the distance the item is drawn closer at the pickup radius.
const MAGNET_PULL: float = 0.6
## Smoothing rate (1/s) of the drawn magnet offset.
const MAGNET_RATE: float = 25.0
## Item icon flying into the player.
const FLY_SECONDS: float = 0.22
const FLY_ARC_PX: float = 10.0
## "+N <item>" lines per gain at most.
const MAX_GAIN_LINES: int = 3


## Chip kinds a hit on `def` throws, primary first (by tool kind, then drops).
static func hit_chips(def: NodeDef) -> Array[StringName]:
	var out: Array[StringName] = []
	if def == null:
		out.append(CHIP_LEAF)
		return out
	match def.tool_kind:
		&"axe":
			out.append(CHIP_WOOD)
			out.append(CHIP_LEAF)
			return out
		&"pickaxe":
			out.append(CHIP_STONE)
			var ore: StringName = _ore_chip(def)
			if not ore.is_empty():
				out.append(ore)
			return out
	var drops: Array[StringName] = drop_ids(def)
	if drops.has(&"berries"):
		out.append(CHIP_LEAF)
		out.append(CHIP_BERRY)
	elif drops.has(&"clay"):
		out.append(CHIP_CLAY)
	elif drops.has(&"fiber"):
		out.append(CHIP_GRASS)
	else:
		out.append(CHIP_LEAF)
	return out


## How `def` goes when depleted: a tree (stump) falls, a mined rock (gone) crumbles, a
## picked bush shakes its leaves, anything else poofs into chips.
static func deplete_style(def: NodeDef) -> StringName:
	if def == null:
		return DEPLETE_POOF
	if def.depleted_to == NodeDef.DEPLETED_STUMP:
		return DEPLETE_FELL
	if def.depleted_to == NodeDef.DEPLETED_PICKED:
		return DEPLETE_PICK
	if def.tool_kind == &"pickaxe":
		return DEPLETE_CRUMBLE
	return DEPLETE_POOF


## Chip kinds of the depletion burst, primary first (a falling tree sheds leaves).
static func deplete_chips(def: NodeDef) -> Array[StringName]:
	var hit: Array[StringName] = hit_chips(def)
	if deplete_style(def) == DEPLETE_FELL:
		var out: Array[StringName] = [CHIP_LEAF, CHIP_WOOD]
		return out
	return hit


## Item ids of `def`'s drops.
static func drop_ids(def: NodeDef) -> Array[StringName]:
	var out: Array[StringName] = []
	for drop: Dictionary in def.drops:
		out.append(NodeDef.drop_item_id(drop))
	return out


static func _ore_chip(def: NodeDef) -> StringName:
	for id: StringName in drop_ids(def):
		if id == &"copper_ore":
			return CHIP_COPPER
		if id == &"iron_ore":
			return CHIP_IRON
	return &""


## +1 when `from_x` is right of (or at) `player_x`, else -1: the side away from the player.
static func away_sign(from_x: float, player_x: float) -> int:
	return 1 if from_x >= player_x else -1


## Horizontal wobble (whole px) `t` s into a node hit, `dir` = away_sign(); 0 when done.
static func wobble_px(t: float, dir: int, strong: bool = true) -> int:
	var pattern: Array[int] = WOBBLE_STRONG if strong else WOBBLE_WEAK
	if t < 0.0:
		return 0
	var index: int = int(t / STEP_SECONDS)
	if index >= pattern.size():
		return 0
	return pattern[index] * dir


## Length of a wobble.
static func wobble_seconds() -> float:
	return WOBBLE_STRONG.size() * STEP_SECONDS


## `t` snapped down to the curve step.
static func stepped(t: float) -> float:
	return floorf(t / STEP_SECONDS + 0.0001) * STEP_SECONDS


## Grow-pop scale at `t` (stepped; 1.0 from POP_SECONDS on).
static func pop_scale(t: float) -> float:
	var s: float = stepped(maxf(t, 0.0))
	for i: int in range(1, POP_KEYS.size()):
		var a: Vector2 = POP_KEYS[i - 1]
		var b: Vector2 = POP_KEYS[i]
		if s < b.x:
			return lerpf(a.y, b.y, (s - a.x) / (b.x - a.x))
	return POP_KEYS[POP_KEYS.size() - 1].y


## Placement squash-stretch scale at `t` (stepped; ONE when done).
static func place_scale(t: float) -> Vector2:
	var s: float = stepped(maxf(t, 0.0))
	for i: int in range(1, PLACE_KEYS.size()):
		var a: Vector3 = PLACE_KEYS[i - 1]
		var b: Vector3 = PLACE_KEYS[i]
		if s < b.x:
			var u: float = (s - a.x) / (b.x - a.x)
			return Vector2(lerpf(a.y, b.y, u), lerpf(a.z, b.z, u))
	return Vector2.ONE


## Whole-pixel rect of `base` (a sprite's local rect) scaled by `s` about its bottom
## centre: the bottom edge stays, the width keeps the parity of the base width (so the
## centre stays on the same pixel grid), sizes at least 1 px (2 for even widths).
static func pixel_rect(base: Rect2i, s: Vector2) -> Rect2i:
	var w: int = _parity_round(base.size.x * s.x, base.size.x)
	var h: int = maxi(roundi(base.size.y * s.y), 1)
	@warning_ignore("integer_division")
	var left: int = (base.position.x * 2 + base.size.x - w) / 2
	return Rect2i(left, base.end.y - h, w, h)


static func _parity_round(v: float, parity_of: int) -> int:
	var n: int = roundi(v)
	if posmod(n - parity_of, 2) != 0:
		n += 1 if v > float(n) else -1
	var smallest: int = 2 if parity_of % 2 == 0 else 1
	return maxi(n, smallest)


## The rect of a 1 px squash (`grow` false: 1 px shorter) or stretch (1 px taller).
static func nudge_rect(base: Rect2i, grow: bool) -> Rect2i:
	var h: int = maxi(base.size.y + (1 if grow else -1), 1)
	return Rect2i(base.position.x, base.end.y - h, base.size.x, h)


## Felled tree at `t`: squashes down while leaning `dir` (away from the player).
static func fell_rect(base: Rect2i, t: float, dir: int) -> Rect2i:
	var eased: float = _fell_eased(t)
	var rect: Rect2i = pixel_rect(base, Vector2(1.0, lerpf(1.0, FELL_MIN_SCALE, eased)))
	rect.position.x += roundi(FELL_LEAN_PX * eased) * dir
	return rect


static func fell_alpha(t: float) -> float:
	var u: float = clampf(stepped(t) / FELL_SECONDS, 0.0, 1.0)
	return 1.0 - clampf((u - 0.4) / 0.6, 0.0, 1.0)


static func _fell_eased(t: float) -> float:
	var u: float = clampf(stepped(t) / FELL_SECONDS, 0.0, 1.0)
	return u * u


## Crumbling rock at `t`: flattens and widens.
static func crumble_rect(base: Rect2i, t: float) -> Rect2i:
	var u: float = clampf(stepped(t) / CRUMBLE_SECONDS, 0.0, 1.0)
	return pixel_rect(base, Vector2(lerpf(1.0, 1.25, u), lerpf(1.0, 0.3, u)))


static func crumble_alpha(t: float) -> float:
	return 1.0 - clampf(stepped(t) / CRUMBLE_SECONDS, 0.0, 1.0) * 0.8


## Removed structure at `t`: shrinks to nothing.
static func shrink_rect(base: Rect2i, t: float) -> Rect2i:
	var k: float = 1.0 - clampf(stepped(t) / SHRINK_SECONDS, 0.0, 1.0)
	return pixel_rect(base, Vector2(k, k))


static func shrink_alpha(t: float) -> float:
	return lerpf(1.0, 0.4, clampf(stepped(t) / SHRINK_SECONDS, 0.0, 1.0))


## Harvested crop at `t`: swells a little while rising HARVEST_RISE_PX.
static func harvest_rect(base: Rect2i, t: float) -> Rect2i:
	var u: float = clampf(stepped(t) / HARVEST_SECONDS, 0.0, 1.0)
	var k: float = 1.0 + 0.15 * sin(u * PI)
	var rect: Rect2i = pixel_rect(base, Vector2(k, k))
	rect.position.y -= roundi(HARVEST_RISE_PX * (1.0 - (1.0 - u) * (1.0 - u)))
	return rect


static func harvest_alpha(t: float) -> float:
	var u: float = clampf(stepped(t) / HARVEST_SECONDS, 0.0, 1.0)
	return 1.0 - clampf((u - 0.3) / 0.7, 0.0, 1.0)


## Delay before the grow pop of a crop on `tile` when a day start grows many crops at
## once: STAGGER_SECONDS_PER_RING per tile ring around `origin` (the player's tile),
## so the pops ripple outward; capped at STAGGER_MAX_SECONDS.
static func stagger_delay(tile: Vector2i, origin: Vector2i) -> float:
	var d: Vector2i = (tile - origin).abs()
	return minf(float(maxi(d.x, d.y)) * STAGGER_SECONDS_PER_RING, STAGGER_MAX_SECONDS)


## True when `tile` overlaps `view` (world px) grown by SCREEN_MARGIN_PX.
static func tile_on_screen(tile: Vector2i, view: Rect2) -> bool:
	var size: float = float(WorldMap.TILE_SIZE)
	var r: Rect2 = Rect2(Vector2(tile) * size, Vector2(size, size))
	return view.grow(SCREEN_MARGIN_PX).intersects(r)


## Ground item hop height (whole px, up) `t` s after it appeared; 0 once landed.
static func hop_px(t: float) -> int:
	if t < 0.0 or t >= HOP_SECONDS:
		return 0
	var u: float = t / HOP_SECONDS
	return roundi(HOP_PX * 4.0 * u * (1.0 - u))


## Where to draw a ground item at `item` relative to its position, pulled toward the
## feet centre `feet` once within MAGNET_RADIUS_PX: zero outside, growing to
## MAGNET_PULL of the distance at the pickup radius and inside it. Never reaches the
## feet. Cosmetic: the pickup itself is PickupSystem's.
static func magnet_offset(item: Vector2, feet: Vector2,
		radius: float = MAGNET_RADIUS_PX, pickup_radius: float = GroundItems.PICKUP_RADIUS_PX) -> Vector2:
	var to_feet: Vector2 = feet - item
	var d: float = to_feet.length()
	if d >= radius or d < 0.001:
		return Vector2.ZERO
	var f: float = clampf((radius - d) / maxf(radius - pickup_radius, 0.001), 0.0, 1.0)
	return to_feet * (MAGNET_PULL * f * f)


## `current` eased toward `target` over `delta` s (frame-rate independent).
static func ease_toward(current: Vector2, target: Vector2, delta: float, rate: float = MAGNET_RATE) -> Vector2:
	return current.lerp(target, 1.0 - exp(-rate * maxf(delta, 0.0)))


## Point `u` (0..1) along the flight of an item icon from `from` to `to`: a quadratic
## arc bulging FLY_ARC_PX up, accelerating into the target. Whole pixels.
static func fly_point(from: Vector2, to: Vector2, u: float) -> Vector2:
	var k: float = clampf(u, 0.0, 1.0)
	k = k * k
	var control: Vector2 = (from + to) * 0.5 - Vector2(0.0, FLY_ARC_PX)
	var a: Vector2 = from.lerp(control, k)
	var b: Vector2 = control.lerp(to, k)
	return a.lerp(b, k).round()


## True when `inventory` has room for at least one `item_id` (a free slot, or a stack
## of it below its max). View-side guess for the magnet only.
static func inventory_fits(inventory: Inventory, item_id: StringName) -> bool:
	if inventory == null:
		return false
	var max_stack: int = Inventory.max_stack_of(item_id)
	for i: int in inventory.slot_count():
		var stack: ItemStack = inventory.get_slot(i)
		if stack == null:
			return true
		if stack.item_id == item_id and stack.count < max_stack:
			return true
	return false


## "+N <name>" lines for an items_gained dictionary {item_id: count}: largest count
## first (then by name), at most `max_lines`.
static func gain_lines(items: Dictionary, max_lines: int = MAX_GAIN_LINES) -> Array[String]:
	var pairs: Array[Array] = []
	for key: Variant in items:
		var count: int = SerialUtil.to_int(items[key], 0)
		if count <= 0:
			continue
		var def: ItemDef = ContentDB.item(StringName(str(key)))
		var item_name: String = str(key) if def == null or def.display_name.is_empty() else def.display_name
		pairs.append([count, item_name])
	pairs.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] if a[0] != b[0] else str(a[1]) < str(b[1]))
	var out: Array[String] = []
	for pair: Array in pairs:
		if out.size() >= max_lines:
			break
		out.append("+%d %s" % [pair[0], pair[1]])
	return out

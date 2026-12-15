class_name CharacterMotion
extends RefCounted
## Pure view decisions for character visuals (no nodes, no state changes), shared by
## PlayerView now and by enemy/NPC views later.
##
## A view draws a body on a "segment": the movement of one simulation tick, from where
## it stood at the previous tick to where it stands now, interpolated across the tick
## (PlayerController.previous -> predicted for the local player). The visual walks while
## the segment it is drawing has length, at a rate matching that length, and faces the
## way the tick that produced the segment faced. So it turns exactly when the drawn
## position starts moving the new way (the same tick), not a tick before, and walking
## into a wall (a zero segment) idles.

## Segments shorter than this (px) count as standing still.
const MOVE_EPSILON_PX: float = 0.01
## Distance one walking tick covers (px).
const WALK_STEP_PX: float = MoveCommand.WALK_SPEED / float(ClockState.TICKS_PER_SECOND)
## Slowest walk-cycle rate (sliding along a wall, the last sub-pixel step into it).
const MIN_WALK_SCALE: float = 0.5
## Fastest walk-cycle rate: sprinting.
const MAX_WALK_SCALE: float = MoveCommand.SPRINT_MULTIPLIER


## True when the drawn position moves along the segment `from` -> `to`.
static func is_moving(from: Vector2, to: Vector2) -> bool:
	return from.distance_squared_to(to) > MOVE_EPSILON_PX * MOVE_EPSILON_PX


## Walk-cycle rate for the segment `from` -> `to` (AnimatedCharacter.set_moving's
## speed_scale): its length over a walking tick, so walking is 1.0 and sprinting
## MoveCommand.SPRINT_MULTIPLIER (1.6), clamped to MIN_WALK_SCALE..MAX_WALK_SCALE.
## 1.0 when not moving.
static func walk_speed_scale(from: Vector2, to: Vector2) -> float:
	if not is_moving(from, to):
		return 1.0
	return clampf(from.distance_to(to) / WALK_STEP_PX, MIN_WALK_SCALE, MAX_WALK_SCALE)


## Facing to draw: `held` while an action holds one (a swing toward its target), else
## the facing of the tick whose segment is drawn (`segment_facing`). Zero = none.
static func visual_facing(segment_facing: Vector2i, held: Vector2i) -> Vector2i:
	return held if held != Vector2i.ZERO else segment_facing


## Cardinal facing from feet position `feet` toward `tile` (a swing target): along the
## tile offset when it is straight, else the larger pixel axis from the feet centre to
## the tile centre, `current` on ties when it is one of the two, else horizontal.
## `current` when the target is the feet's own tile.
static func facing_toward_tile(feet: Vector2, tile: Vector2i, current: Vector2i) -> Vector2i:
	var center: Vector2 = Interaction.feet_center(feet)
	var offset: Vector2i = tile - WorldMap.world_to_tile(center)
	if offset == Vector2i.ZERO:
		return current
	if offset.x == 0:
		return Vector2i(0, signi(offset.y))
	if offset.y == 0:
		return Vector2i(signi(offset.x), 0)
	var tile_center: Vector2 = (Vector2(tile) + Vector2(0.5, 0.5)) * float(WorldMap.TILE_SIZE)
	var d: Vector2 = tile_center - center
	var horizontal: Vector2i = Vector2i(signi(offset.x), 0)
	var vertical: Vector2i = Vector2i(0, signi(offset.y))
	if absf(d.x) > absf(d.y):
		return horizontal
	if absf(d.y) > absf(d.x):
		return vertical
	return current if current == vertical else horizontal


## Opacity `elapsed_s` after fainting: opaque while the hurt pose shows (`hurt_s`), then
## fading linearly to `faded_alpha` over `fade_s`.
static func faint_alpha(elapsed_s: float, hurt_s: float, fade_s: float, faded_alpha: float) -> float:
	if elapsed_s <= hurt_s:
		return 1.0
	if fade_s <= 0.0:
		return faded_alpha
	return lerpf(1.0, faded_alpha, clampf((elapsed_s - hurt_s) / fade_s, 0.0, 1.0))

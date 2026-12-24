class_name SpatialRules
extends RefCounted
## How loud and where a world sound is heard by the local player (SPEC 10.1): full
## volume close by, fading to nothing at RANGE_TILES, panned by the horizontal offset.
## Pure, distances in world pixels.

const RANGE_TILES: int = 16
const RANGE_PX: float = RANGE_TILES * 16.0
## Full volume inside this distance: things the player does at arm's length.
const NEAR_PX: float = 32.0
## Fall-off curve: 1 = linear, higher drops faster at first.
const FALLOFF: float = 1.7
## The pan reaches MAX_PAN (1 = one ear only) this far to the side.
const PAN_PX: float = 160.0
const MAX_PAN: float = 0.65


## Volume factor 0..1 for a sound `offset` away from the listener; 0 at `range_px` and beyond
## (longer than RANGE_PX for the few things heard from afar, like thunder).
static func gain(offset: Vector2, range_px: float = RANGE_PX) -> float:
	var distance: float = offset.length()
	if distance <= NEAR_PX:
		return 1.0
	if distance >= range_px:
		return 0.0
	return pow(1.0 - (distance - NEAR_PX) / (range_px - NEAR_PX), FALLOFF)


## -MAX_PAN (left) .. MAX_PAN (right) for a sound `offset` away from the listener.
static func pan(offset: Vector2) -> float:
	return clampf(offset.x / PAN_PX, -1.0, 1.0) * MAX_PAN

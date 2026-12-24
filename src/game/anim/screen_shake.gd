class_name ScreenShake
extends RefCounted
## Screen shake as a whole-pixel camera offset (SPEC 8: player hit, 1-2 px for 0.15 s).
## Pure: advance(delta) once per rendered frame returns the offset to put on
## Camera2D.offset (zero when no shake runs). The offset follows a fixed pattern of
## small jumps (each axis -1, 0 or 1 times the amplitude), changing every STEP_SECONDS so
## it reads as a shake at any frame rate, and is exactly zero once the time is up.
## A new shake replaces a running one when it is at least as strong, else it only
## extends it. `strength` is the player's screen shake setting: the amplitudes are that
## part of the full ones, rounded up to whole pixels; 0 = no shake at all.

## Seconds between jumps (30 Hz).
const STEP_SECONDS: float = 1.0 / 30.0
## Unit offsets in order; none repeats its neighbour, and the sequence wanders around 0.
const PATTERN: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 0), Vector2i(0, 1),
	Vector2i(1, -1), Vector2i(-1, -1),
]

## 0..1.
var strength: float = 1.0

var _amplitude: int = 0
var _left: float = 0.0
var _elapsed: float = 0.0
var _offset: Vector2 = Vector2.ZERO


## Starts a shake of `full_amplitude_px` (whole pixels, >= 1, at full strength) lasting
## `seconds`.
func start(full_amplitude_px: int, seconds: float) -> void:
	var amplitude_px: int = ceili(full_amplitude_px * clampf(strength, 0.0, 1.0))
	if amplitude_px <= 0 or seconds <= 0.0:
		return
	if _left > 0.0 and amplitude_px < _amplitude:
		_left = maxf(_left, seconds)
		return
	_amplitude = amplitude_px
	_left = seconds
	_elapsed = 0.0
	_offset = Vector2(PATTERN[0] * _amplitude)


## Advances by `delta` seconds and returns the offset for this frame.
func advance(delta: float) -> Vector2:
	if _left <= 0.0:
		_offset = Vector2.ZERO
		return _offset
	_left -= delta
	_elapsed += delta
	if _left <= 0.0:
		_left = 0.0
		_amplitude = 0
		_offset = Vector2.ZERO
		return _offset
	var index: int = int(_elapsed / STEP_SECONDS) % PATTERN.size()
	_offset = Vector2(PATTERN[index] * _amplitude)
	return _offset


## Offset of the last advance() (or of start()).
func offset() -> Vector2:
	return _offset


func is_active() -> bool:
	return _left > 0.0

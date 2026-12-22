class_name InterpolatedBody
extends Node2D
## Smooth motion between 20 Hz simulation ticks for one body (player, enemy, NPC).
##
## Feed it the authoritative position of every tick with push_position(p, tick); each
## frame it is drawn at the position of a render clock that runs about one tick behind
## the newest push, interpolated between the pushed positions around it and rounded to
## whole pixels. snap(p) jumps without interpolation (teleport, respawn,
## position_corrected). Positions are in the parent's space: put it under the world
## layer, whose origin is the world origin. Children (an AnimatedCharacter) move with it.
##
## Timing: the render clock (in ticks) is started at "first tick - 1" on the frame of the
## first push and then advances by delta / TICK_SECONDS every frame, the same deltas
## GameServer's accumulator adds, so it stays phase-locked to the simulation and motion
## is even at any frame rate. It does not depend on whether a push comes before or after
## this node's _process. It never runs past the newest push (no extrapolation); it is
## re-synced when it gets more than a tick ahead (pushes stopped, or GameServer dropped
## backlog) or LAG_RESYNC_TICKS behind.
## A co-op client runs the host's ticks a few percent faster or slower than real time
## (PlaybackClock), so there every body takes the clock from `shared_clock` instead.

## Seconds per simulation tick.
const TICK_SECONDS: float = 1.0 / ClockState.TICKS_PER_SECOND
## More ticks than this between two pushes snaps instead of sliding (the body was not
## updated for a while, e.g. it came back into view).
const MAX_INTERPOLATED_TICKS: int = 5
## Render clock further behind the newest push than this re-syncs to one tick behind.
const LAG_RESYNC_TICKS: float = 3.0
## The render clock of all bodies in ticks, while >= 0: set every frame by the game scene of a
## co-op client (main.gd), -1 everywhere else.
static var shared_clock: float = -1.0
## Pushed positions kept for interpolation.
const HISTORY_SIZE: int = 6

var _ticks: PackedInt32Array = PackedInt32Array()
var _points: PackedVector2Array = PackedVector2Array()
## Render clock in ticks (fractional).
var _render_tick: float = 0.0
## Frame of the last (re)sync: that frame adds no time, whichever of push and _process
## ran first.
var _sync_frame: int = -1
## Set by snap(): the next push slides from here over one tick.
var _snap_pending: bool = false
var _snap_point: Vector2 = Vector2.ZERO


## Position between `from` and `to` at `alpha` (0 = from, 1 = to; clamped, so never past
## `to`). Not rounded.
static func interpolate(from: Vector2, to: Vector2, alpha: float) -> Vector2:
	return from.lerp(to, clampf(alpha, 0.0, 1.0))


## `p` rounded to the nearest whole pixel, halves up on both axes (floor(x + 0.5)), so
## steps stay even across 0 (round() would jump from -1 to 1 at -0.5 / 0.5).
static func pixel_round(p: Vector2) -> Vector2:
	return (p + Vector2(0.5, 0.5)).floor()


## Position at fractional tick `t` from pushed `ticks` (ascending) and `points`: clamped
## to the first and last entries, linear in between. Not rounded.
static func sample(ticks: PackedInt32Array, points: PackedVector2Array, t: float) -> Vector2:
	var n: int = ticks.size()
	if n == 0:
		return Vector2.ZERO
	if t <= float(ticks[0]):
		return points[0]
	for i: int in range(1, n):
		if t <= float(ticks[i]):
			var t0: float = float(ticks[i - 1])
			return interpolate(points[i - 1], points[i], (t - t0) / (float(ticks[i]) - t0))
	return points[n - 1]


## Records the authoritative position `p` of simulation tick `tick`. Pushes of an older
## tick than the newest are ignored; a second push for the same tick replaces its
## position. The first push (and one after a long gap) snaps.
func push_position(p: Vector2, tick: int) -> void:
	_push(p, tick, Engine.get_process_frames())


## Jumps to `p` with no interpolation; the next push slides from `p` over one tick
## whatever its tick number.
func snap(p: Vector2) -> void:
	_ticks.clear()
	_points.clear()
	_snap_pending = true
	_snap_point = p
	position = pixel_round(p)


## Newest authoritative position pushed (or snapped to).
func authoritative_position() -> Vector2:
	if _snap_pending or _points.is_empty():
		return _snap_point
	return _points[_points.size() - 1]


## Unrounded position drawn now (before pixel_round()).
func smooth_position() -> Vector2:
	if _snap_pending or _ticks.is_empty():
		return _snap_point
	return sample(_ticks, _points, _render_tick)


## Render clock in ticks (for debugging and tests).
func render_tick() -> float:
	return _render_tick


## Index i of the pushed segment ticks[i - 1] -> ticks[i] the render clock is in (the
## last one once past it); 0 when fewer than two positions are known.
func _drawn_index() -> int:
	var n: int = _ticks.size()
	if _snap_pending or n < 2:
		return 0
	for i: int in range(1, n):
		if _render_tick <= float(_ticks[i]):
			return i
	return n - 1


## The segment drawn now: [from, to] of the pushed step the render clock is in (one
## point twice when no step is known), for walk/idle and facing decisions.
func drawn_segment() -> PackedVector2Array:
	var i: int = _drawn_index()
	if i == 0:
		var p: Vector2 = authoritative_position()
		return PackedVector2Array([p, p])
	return PackedVector2Array([_points[i - 1], _points[i]])


## Tick whose position ends the segment drawn now (-1 when nothing was pushed).
func drawn_tick() -> int:
	if _snap_pending or _ticks.is_empty():
		return -1
	var i: int = _drawn_index()
	return _ticks[i] if i > 0 else _ticks[0]


func _process(delta: float) -> void:
	_advance(delta, Engine.get_process_frames())


## One frame; `frame` = Engine.get_process_frames() (passed in so tests can drive it).
func _advance(delta: float, frame: int) -> void:
	if _ticks.is_empty():
		return
	if shared_clock >= 0.0:
		_render_tick = shared_clock
	elif frame != _sync_frame:
		_render_tick += delta / TICK_SECONDS
	position = pixel_round(smooth_position())


func _push(p: Vector2, tick: int, frame: int) -> void:
	if _snap_pending:
		_snap_pending = false
		_reset_history(tick - 1, _snap_point)
		_append(tick, p)
		_sync(float(tick - 1), frame)
	elif _ticks.is_empty():
		_reset_history(tick, p)
		_sync(float(tick - 1), frame)
	else:
		var newest: int = _ticks[_ticks.size() - 1]
		if tick < newest:
			return
		if tick == newest:
			_points[_points.size() - 1] = p
		elif tick - newest > MAX_INTERPOLATED_TICKS:
			_reset_history(tick, p)
			_sync(float(tick - 1), frame)
		else:
			_append(tick, p)
			if _render_tick > float(tick) or _render_tick < float(tick) - LAG_RESYNC_TICKS:
				_sync(float(tick - 1), frame)
	position = pixel_round(smooth_position())


func _reset_history(tick: int, p: Vector2) -> void:
	_ticks.clear()
	_points.clear()
	_ticks.append(tick)
	_points.append(p)


func _append(tick: int, p: Vector2) -> void:
	_ticks.append(tick)
	_points.append(p)
	if _ticks.size() > HISTORY_SIZE:
		_ticks.remove_at(0)
		_points.remove_at(0)


func _sync(render_tick_value: float, frame: int) -> void:
	_render_tick = render_tick_value
	_sync_frame = frame

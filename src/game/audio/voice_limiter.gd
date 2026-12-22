class_name VoiceLimiter
extends RefCounted
## Which of a fixed number of voices plays the next effect (SPEC 10.1): at most
## MAX_COPIES of one effect at once, MIN_GAP_MSEC between two of them, and when every
## voice is busy the one that started first gives way. Pure bookkeeping in milliseconds;
## a voice is free once the length it was claimed for has passed. Allocates nothing.

const MAX_COPIES: int = 3
const MIN_GAP_MSEC: int = 40
## claim(): the effect must not play now.
const REFUSED: int = -1

var _effect: Array[StringName] = []
var _start: PackedInt64Array = PackedInt64Array()
var _end: PackedInt64Array = PackedInt64Array()


func _init(voices: int) -> void:
	_effect.resize(voices)
	_start.resize(voices)
	_end.resize(voices)
	reset()


## Every voice free again.
func reset() -> void:
	for i: int in _effect.size():
		_effect[i] = &""
		_start[i] = 0
		_end[i] = 0


## The voice for `effect` starting at `now` for `length_msec`, or REFUSED.
func claim(effect: StringName, now: int, length_msec: int) -> int:
	var copies: int = 0
	var free: int = REFUSED
	var oldest: int = 0
	for i: int in _effect.size():
		if _end[i] <= now:
			if free == REFUSED:
				free = i
			# A very short effect may be over within the gap.
			if _effect[i] == effect and now - _start[i] < MIN_GAP_MSEC:
				return REFUSED
			continue
		if _effect[i] == effect:
			copies += 1
			if copies >= MAX_COPIES or now - _start[i] < MIN_GAP_MSEC:
				return REFUSED
		if _start[i] < _start[oldest]:
			oldest = i
	var voice: int = free if free != REFUSED else oldest
	_effect[voice] = effect
	_start[voice] = now
	_end[voice] = now + length_msec
	return voice


## Voices busy at `now`.
func busy(now: int) -> int:
	var count: int = 0
	for end: int in _end:
		if end > now:
			count += 1
	return count

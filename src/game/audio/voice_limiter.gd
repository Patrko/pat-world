class_name VoiceLimiter
extends RefCounted
## Which of a fixed number of voices plays the next effect (SPEC 10.1): at most
## MAX_COPIES of one effect at once, MIN_GAP_MSEC between two of them (a caller may ask for
## less), and when every voice is busy the least important one gives way, among equals the one
## that started first; nothing gives way to something less important. Pure bookkeeping in
## milliseconds; a voice is free once the length it was claimed for has passed. Allocates
## nothing.

const MAX_COPIES: int = 3
const MIN_GAP_MSEC: int = 40
## claim(): the effect must not play now.
const REFUSED: int = -1
## Importance of an effect.
const BACKGROUND: int = -1
const NORMAL: int = 0
const IMPORTANT: int = 1

var _effect: Array[StringName] = []
var _start: PackedInt64Array = PackedInt64Array()
var _end: PackedInt64Array = PackedInt64Array()
var _rank: PackedInt32Array = PackedInt32Array()


func _init(voices: int) -> void:
	_effect.resize(voices)
	_start.resize(voices)
	_end.resize(voices)
	_rank.resize(voices)
	reset()


## Every voice free again.
func reset() -> void:
	for i: int in _effect.size():
		_effect[i] = &""
		_start[i] = 0
		_end[i] = 0
		_rank[i] = NORMAL


## The voice for `effect` starting at `now` for `length_msec`, or REFUSED.
func claim(effect: StringName, now: int, length_msec: int, rank: int = NORMAL, most: int = MAX_COPIES,
		gap_msec: int = MIN_GAP_MSEC) -> int:
	var copies: int = 0
	var free: int = REFUSED
	var oldest: int = REFUSED
	for i: int in _effect.size():
		if _end[i] <= now:
			if free == REFUSED:
				free = i
			# A very short effect may be over within the gap.
			if _effect[i] == effect and now - _start[i] < gap_msec:
				return REFUSED
			continue
		if _effect[i] == effect:
			copies += 1
			if copies >= most or now - _start[i] < gap_msec:
				return REFUSED
		if _rank[i] <= rank and (oldest == REFUSED or _rank[i] < _rank[oldest]
				or (_rank[i] == _rank[oldest] and _start[i] < _start[oldest])):
			oldest = i
	var voice: int = free if free != REFUSED else oldest
	if voice == REFUSED:
		return REFUSED
	_effect[voice] = effect
	_start[voice] = now
	_end[voice] = now + length_msec
	_rank[voice] = rank
	return voice


## True when `voice` plays something less important than IMPORTANT at `now`.
func gives_way(voice: int, now: int) -> bool:
	return _end[voice] > now and _rank[voice] < IMPORTANT


## Voices busy at `now`.
func busy(now: int) -> int:
	var count: int = 0
	for end: int in _end:
		if end > now:
			count += 1
	return count

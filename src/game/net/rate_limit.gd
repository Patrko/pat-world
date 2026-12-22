class_name RateLimit
extends RefCounted
## A budget that fills over time: at most `burst` at once and `per_second` on average. Pure:
## time is passed in.

var _per_second: float
var _burst: float
var _left: float


func _init(per_second: float, burst: float) -> void:
	_per_second = per_second
	_burst = burst
	_left = burst


## `seconds` passed.
func refill(seconds: float) -> void:
	_left = minf(_left + seconds * _per_second, _burst)


## Takes `amount` when there is that much; false (nothing taken) otherwise.
func take(amount: float = 1.0) -> bool:
	if _left < amount:
		return false
	_left -= amount
	return true

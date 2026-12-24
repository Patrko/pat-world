class_name HintGuide
extends RefCounted
## Runs the tutorial hints (SPEC 11.9): one at a time, each once, with a pause between two.
## Pure but for HintStore: HintView passes the time, the state and whether something is in
## the way (`blocked`), and shows `shown`.
##
## A hint goes away after its time, when the player does what it says (on_event) and with Esc
## (close). It counts as seen when it was there for SEEN_SECONDS; one that a fight or a window
## cut off earlier comes back, up to TRIES times in all. After one the player followed the
## next may come soon (DONE_PAUSE).

const FIRST_WAIT: float = 4.0
const PAUSE: float = 12.0
const DONE_PAUSE: float = 4.0
const CHECK_EVERY: float = 0.5
const SHOW_SECONDS: float = 14.0
const SEEN_SECONDS: float = 4.0
const TRIES: int = 3

## HintRules id, or &"" for none.
var shown: StringName = &""
var seen: Dictionary[StringName, bool] = {}

## The world the seen hints are for (HintStore); "" = nothing is stored.
var _world: String = ""
var _wait: float = FIRST_WAIT
var _check: float = 0.0
var _age: float = 0.0
## Hint -> how often it was cut off.
var _cut_off: Dictionary[StringName, int] = {}


## Starts in world `world` with what was seen there; somebody who comes back to an old world
## for the first time with hints does not get the basics.
func start(world: String, day: int) -> void:
	_world = world
	seen = HintStore.load_seen(world)
	shown = &""
	_wait = FIRST_WAIT
	if seen.is_empty() and day >= HintRules.START_DAYS:
		for id: StringName in HintRules.BASICS:
			seen[id] = true
		HintStore.save_seen(_world, seen)


func advance(delta: float, state: GameState, player: PlayerState, blocked: bool) -> void:
	if not shown.is_empty():
		_age += delta
		if _age >= SHOW_SECONDS:
			_settle(shown)
		elif shown in HintRules.MOMENTS and not HintRules.wanted(state, player, shown):
			_settle(shown)
			_wait = DONE_PAUSE
		elif blocked or HintRules.is_busy(state, player):
			_cut_off[shown] = _cut_off.get(shown, 0) + 1
			if _age >= SEEN_SECONDS or _cut_off[shown] >= TRIES:
				_settle(shown)
			else:
				_hide()
		return
	_wait = maxf(_wait - delta, 0.0)
	_check -= delta
	if _wait > 0.0 or _check > 0.0 or blocked:
		return
	_check = CHECK_EVERY
	if seen.size() >= HintRules.TEXTS.size() or HintRules.is_busy(state, player):
		return
	shown = HintRules.first_wanted(state, player, seen)
	_age = 0.0


## An event of the player: what it does settles its hint, shown or not.
func on_event(e: GameEvent) -> void:
	for id: StringName in HintRules.settled_by(e):
		if not seen.has(id):
			var followed: bool = shown == id
			_settle(id)
			if followed:
				_wait = DONE_PAUSE


## Esc: read and understood.
func close() -> void:
	if not shown.is_empty():
		_settle(shown)


## Seconds the hint has been there.
func age() -> float:
	return _age


func _settle(id: StringName) -> void:
	seen[id] = true
	HintStore.save_seen(_world, seen)
	if shown == id:
		_hide()


func _hide() -> void:
	shown = &""
	_wait = PAUSE

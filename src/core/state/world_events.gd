class_name WorldEvents
extends RefCounted
## What happens in the world by itself (SPEC 11.7): weather, blood moon, meteors, marked
## circles something is about to land in, and the difficulty. Held as WorldState.events, saved
## with the world and part of StateHash. Only data: the rules are in Weather, BloodMoon,
## Meteors, Strikes and Difficulty.
##
## A world saved before there were events has no "events": it gets the defaults, so its
## weather starts clear and its first blood moon is planned when the systems first run.

## Off on hand-made test maps (MapFixture), so nothing falls on them. On for every real world.
var enabled: bool = true
## Difficulty id (Difficulty.IDS).
var difficulty: StringName = &"normal"

## The weather of the whole world (Weather.GLOBAL); Weather.at() gives what falls at a place.
var weather: StringName = &"clear"
## ClockState.total_ticks() at which it changes; -1 = not planned yet.
var weather_until: int = -1
## GameState.tick of the next lightning.
var lightning_tick: int = 0

## ClockState.day whose night has the next blood moon; -1 = not planned yet.
var moon_day: int = -1
## True during a blood moon.
var moon_active: bool = false
## Number of the wave (1 = first), GameState.tick of the next one, and what is left of this
## one: enemies to put on the map, tries to find room for them, and where it comes from
## (radians).
var wave: int = 0
var wave_tick: int = 0
var wave_left: int = 0
var wave_tries: int = 0
var wave_angle: float = 0.0
## Ids of the players who fainted during this blood moon, ascending: no chest for them.
var fallen: Array[int] = []

## Last ClockState.day whose dusk decided about meteors.
var meteor_rolled_day: int = -1
## Meteors still to fall tonight, and GameState.tick of the next one.
var meteors_left: int = 0
var meteor_tick: int = 0

## Things about to land (Strikes): {"kind": StringName, "position": Vector2, "radius": float,
## "tick": int, "power": int, "by": int}, in the order they were made.
var strikes: Array[Dictionary] = []


## The numbers of this class, as they are saved.
const _INTS: Array[String] = ["weather_until", "lightning_tick", "moon_day", "wave", "wave_tick", "wave_left",
		"wave_tries", "meteor_rolled_day", "meteors_left", "meteor_tick"]
const _IDS: Array[String] = ["difficulty", "weather"]
const _FLAGS: Array[String] = ["enabled", "moon_active"]


func to_dict() -> Dictionary:
	var out: Dictionary = {}
	for key: String in _FLAGS:
		out[key] = get(key)
	for key: String in _IDS:
		out[key] = str(get(key))
	for key: String in _INTS:
		out[key] = get(key)
	out["wave_angle"] = wave_angle
	# Array(fallen) would stay a typed array, which the network does not take.
	var fallen_ids: Array = []
	fallen_ids.append_array(fallen)
	out["fallen"] = fallen_ids
	var marks: Array = []
	for strike: Dictionary in strikes:
		marks.append({
			"kind": str(strike["kind"]), "position": SerialUtil.vec2_to(strike["position"]),
			"radius": strike["radius"], "tick": strike["tick"], "power": strike["power"], "by": strike["by"],
		})
	out["strikes"] = marks
	return out


static func from_dict(d: Dictionary) -> WorldEvents:
	var e: WorldEvents = WorldEvents.new()
	for key: String in _FLAGS:
		e.set(key, SerialUtil.to_bool(d.get(key), e.get(key)))
	for key: String in _INTS:
		e.set(key, SerialUtil.to_int(d.get(key), e.get(key)))
	e.difficulty = Difficulty.clean(SerialUtil.to_string_name(d.get("difficulty")))
	e.weather = Weather.clean(SerialUtil.to_string_name(d.get("weather")))
	var angle: float = SerialUtil.to_float(d.get("wave_angle"), 0.0)
	e.wave_angle = angle if is_finite(angle) else 0.0
	for value: Variant in SerialUtil.to_array(d.get("fallen")):
		var player_id: int = SerialUtil.to_int(value, 0)
		if player_id > 0 and not e.fallen.has(player_id):
			e.fallen.append(player_id)
	e.fallen.sort()
	for value: Variant in SerialUtil.to_array(d.get("strikes")):
		var mark: Dictionary = SerialUtil.to_dict(value)
		var kind: StringName = SerialUtil.to_string_name(mark.get("kind"))
		var position: Vector2 = SerialUtil.vec2_from(mark.get("position"), Vector2.INF)
		var radius: float = SerialUtil.to_float(mark.get("radius"), 0.0)
		if Strikes.KINDS.has(kind) and position.is_finite() and is_finite(radius):
			e.strikes.append(make_strike(kind, position, radius, SerialUtil.to_int(mark.get("tick"), 0),
					SerialUtil.to_int(mark.get("power"), 0), SerialUtil.to_int(mark.get("by"), 0)))
	return e


static func make_strike(kind: StringName, position: Vector2, radius: float, tick: int, power: int,
		by: int) -> Dictionary:
	return {"kind": kind, "position": position, "radius": radius, "tick": tick, "power": power, "by": by}


## A copy no later change touches.
func copy() -> WorldEvents:
	return from_dict(to_dict())

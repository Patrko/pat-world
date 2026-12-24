class_name FallLook
extends RefCounted
## What falls from the sky and how (FallLayer draws it): picture, number of pieces, speeds.
## Every frame of the picture is one kind of piece with its own speed: near, middle, far.
## Static data.

const RAIN: StringName = &"rain"
const SNOW: StringName = &"snow"
const ASH: StringName = &"ash"
const IDS: Array[StringName] = [RAIN, SNOW, ASH]

## Effect picture, most pieces on a 480x270 screen, speed of each kind (px per second), how
## often each kind comes (parts), sway (px to the side) and its speed.
const LOOKS: Dictionary[StringName, Dictionary] = {
	RAIN: {"sheet": &"rain_drop", "count": 460, "sway": 0.0, "sway_speed": 0.0,
		"speeds": [Vector2(-76, 380), Vector2(-62, 310), Vector2(-50, 250)], "parts": [3, 4, 4]},
	SNOW: {"sheet": &"snow_flake", "count": 200, "sway": 5.0, "sway_speed": 1.3,
		"speeds": [Vector2(-9, 30), Vector2(-7, 26), Vector2(-5, 20), Vector2(-3, 14)], "parts": [1, 2, 4, 5]},
	ASH: {"sheet": &"ash_flake", "count": 150, "sway": 4.0, "sway_speed": 0.9,
		"speeds": [Vector2(12, 20), Vector2(9, 16), Vector2(6, 11), Vector2(10, 13)], "parts": [2, 4, 5, 1]},
}
## Which part of the pieces a weather needs.
const DENSITY: Dictionary[StringName, Dictionary] = {
	Weather.RAIN: {RAIN: 0.38}, Weather.STORM: {RAIN: 1.0}, Weather.SNOW: {SNOW: 1.0}, Weather.ASH: {ASH: 1.0},
}


## Part 0..1 of the pieces of `id` that fall for the weights of `fade`.
static func density(id: StringName, fade: WeatherFade) -> float:
	var out: float = 0.0
	for weather: StringName in DENSITY:
		var parts: Dictionary = DENSITY[weather]
		if parts.has(id):
			out += float(parts[id]) * fade.weight(weather)
	return clampf(out, 0.0, 1.0)


## Kind (frame) of piece `index` out of `count`, spread by "parts".
static func kind_of(id: StringName, index: int) -> int:
	var parts: Array = LOOKS[id]["parts"]
	var total: int = 0
	for part: int in parts:
		total += part
	var place: int = posmod(index, total)
	for kind: int in parts.size():
		place -= int(parts[kind])
		if place < 0:
			return kind
	return 0

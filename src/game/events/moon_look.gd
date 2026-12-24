class_name MoonLook
extends RefCounted
## How red the world is and what the HUD says about the blood moon (SPEC 11.7), all from the
## state, so it is right after loading or joining in the middle of it:
## - the dusk before: the light turns red bit by bit until the night (DUSK_RED at its end);
## - the blood moon itself: full red; when it is over the red fades in FADE_SECONDS.
## BLOOD_NIGHT keeps some green and blue: people, enemies and the red warnings (which no tint
## touches) stay easy to tell from the ground. Pure.

const DUSK_RED: float = 0.75
const FADE_SECONDS: float = 4.0
const BLOOD_DUSK: Color = Color(0.94, 0.6, 0.56)
const BLOOD_NIGHT: Color = Color(0.8, 0.46, 0.55)
## The arrow toward a new wave stays this long.
const ARROW_TICKS: int = 60

## 0..1.
var red: float = 0.0
var _known: bool = false


func advance(state: GameState, fraction: float, delta: float) -> void:
	var target: float = red_of(state, fraction)
	red = move_toward(red, target, delta / FADE_SECONDS) if _known else target
	_known = true


func forget() -> void:
	_known = false


## How red it should be now, `fraction` = part of the running tick.
static func red_of(state: GameState, fraction: float = 0.0) -> float:
	if BloodMoon.is_active(state):
		return 1.0
	if is_dusk_before(state):
		var dusk: float = float(ClockState.ticks_at(ClockState.DUSK_HOUR))
		var night: float = float(ClockState.ticks_at(ClockState.NIGHT_HOUR))
		return DUSK_RED * clampf((float(state.clock.tick_in_day) + fraction - dusk) / (night - dusk), 0.0, 1.0)
	return 0.0


static func is_dusk_before(state: GameState) -> bool:
	return not BloodMoon.is_active(state) and BloodMoon.keeps_awake(state)


## `base` (NightTint.color_at) in the light of the moon.
func grade(base: Color, darkness: float) -> Color:
	return base if red <= 0.0 else base.lerp(BLOOD_DUSK.lerp(BLOOD_NIGHT, darkness), red)


## The part of the weather's `tint` that stays under the red: a storm in a blood moon would be
## too dark to fight in.
func calm(tint: Color) -> Color:
	return tint.lerp(Color.WHITE, red * 0.7)


## What stands beside the moon on the HUD; "" = no moon there.
static func badge_text(state: GameState) -> String:
	if BloodMoon.is_active(state):
		var wave: int = state.world.events.wave
		return "Wave %d" % wave if wave > 0 else "Get ready"
	return "Tonight" if is_dusk_before(state) else ""


## Part 0..1 of the arrow's time that is over, -1 when there is none now.
static func arrow_age(state: GameState, fraction: float = 0.0) -> float:
	var e: WorldEvents = state.world.events
	if not e.moon_active or e.wave <= 0:
		return -1.0
	var age: float = float(state.tick - (e.wave_tick - BloodMoon.WAVE_TICKS)) + fraction
	return age / float(ARROW_TICKS) if age >= 0.0 and age < float(ARROW_TICKS) else -1.0


## "north-east" for the way `direction` points.
static func direction_name(direction: Vector2) -> String:
	const NAMES: Array[String] = ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
	return NAMES[posmod(roundi(direction.angle() / (PI / 4.0)), 8)]

class_name NightTint
extends CanvasModulate
## Day/night look (SPEC 4.3, 8): tints the whole world canvas by the in-game clock.
## Add it to the game scene's world canvas (a child of the main scene root); everything
## on a CanvasLayer (HUD, panels, debug text) and items with an unshaded
## CanvasItemMaterial (the target outline) are not tinted.
##
## The colour is a smooth function of the time of day (color_at(); no steps at phase
## boundaries): white all day, warming to rose through the first half of dusk and
## fading to a blue-violet night (SPEC 9.2, darkest #5464b8, still readable); at dawn
## the night fades through lilac back to white. Keyframes sit on ClockState's phase
## boundaries, so they follow its tuning. Read every frame from GameServer.state.clock plus tick_fraction(), so it
## moves continuously between the 20 Hz ticks. View only.
##
## Lights (task 7b, LightLayer) go on top: PointLight2D nodes (blend mode Add) brighten
## the art through the tint (the CanvasModulate colour is the ambient light of the
## canvas and 2D lights add to it), and an additive unshaded glow paints the warm orange
## pool (a light alone only scales the art's own colours: green on grass).
## Checked in the Compatibility renderer (Godot 4.7.2): a PointLight2D brightens through
## the tint, while CanvasLayers and unshaded materials ignore both tint and lights.

const DAY: Color = Color(1.0, 1.0, 1.0)
## Middle of dusk: warm rose (#ffb0a0).
const DUSK: Color = Color(1.0, 0.690196, 0.627451)
## Night: blue-violet (#5464b8), the darkest tint, bright enough that the player and
## nearby tiles stay readable at 480x270 without lights.
const NIGHT: Color = Color(0.329412, 0.392157, 0.721569)
## Middle of dawn: lilac (#d4bcf0).
const DAWN: Color = Color(0.831373, 0.737255, 0.941176)

## The light of the weather, multiplied into the tint, and the red of a blood moon (null: none).
## Set by EventViews.
var weather_tint: Color = Color.WHITE
var moon: MoonLook = null
## Lightning over the view.
var flash: SkyFlash = null


func _init() -> void:
	name = "NightTint"


func _ready() -> void:
	_update()


func _process(_delta: float) -> void:
	_update()


func _update() -> void:
	var state: GameState = GameServer.state
	if state == null:
		return
	var tick: float = float(state.clock.tick_in_day) + GameServer.tick_fraction()
	var now: Color = color_at(tick)
	if moon != null and moon.red > 0.0:
		now = moon.grade(now, LightLayer.darkness_of(now))
	now *= weather_tint
	color = now if flash == null else flash.light_up(now)


## Tint for a (fractional) ClockState.tick_in_day; wraps around the day. Eases
## (smoothstep) between neighbouring keyframes of keyframes().
static func color_at(tick_in_day: float) -> Color:
	var day: float = float(ClockState.TICKS_PER_DAY)
	var t: float = fposmod(tick_in_day, day)
	var keys: Array[Array] = keyframes()
	for i: int in range(1, keys.size()):
		var b: float = keys[i][0]
		if t <= b:
			var a: float = keys[i - 1][0]
			var from: Color = keys[i - 1][1]
			var to: Color = keys[i][1]
			var w: float = 0.0 if b <= a else smoothstep(a, b, t)
			return from.lerp(to, w)
	var last: Color = keys[keys.size() - 1][1]
	return last


## Keyframes [tick_in_day (float), Color], ascending from 0 (05:00, start of dawn) to
## TICKS_PER_DAY (05:00 next day): night until dawn starts, lilac halfway through dawn,
## white from the start of the day until dusk, rose halfway through dusk, night from
## the start of the night.
static func keyframes() -> Array[Array]:
	var dawn: float = float(ClockState.ticks_at(ClockState.DAWN_HOUR))
	var day: float = float(ClockState.ticks_at(ClockState.DAY_HOUR))
	var dusk: float = float(ClockState.ticks_at(ClockState.DUSK_HOUR))
	var night: float = float(ClockState.ticks_at(ClockState.NIGHT_HOUR))
	return [
		[dawn, NIGHT],
		[(dawn + day) * 0.5, DAWN],
		[day, DAY],
		[dusk, DAY],
		[(dusk + night) * 0.5, DUSK],
		[night, NIGHT],
		[float(ClockState.TICKS_PER_DAY), NIGHT],
	]

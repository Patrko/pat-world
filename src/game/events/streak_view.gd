class_name StreakView
extends Control
## The kill streak on the HUD (SPEC 11.7): the XP multiplier in big digits, the kills under it
## and a thin bar that runs down over the time for the next kill. A new kill makes it hop, a
## higher multiplier makes it swell and flash. Everything comes from PlayerState.kill_streak
## and kill_streak_until, so it is right after loading in the middle of one. View only:
## show_streak() every frame; EventHud places it.

const DIGITS: Vector2 = Vector2(40, 28)
const SIZE: Vector2 = Vector2(44, 44)
const BAR: Vector2 = Vector2(38, 4)
const FONT: FontFile = preload("res://assets/placeholder/ui/font_5x7.fnt")
const FONT_SIZE: int = 8
const INK: Color = Color("0e0a1c")
const TRACK: Color = Color("150e26")
const CREAM: Color = Color("fff6e0")
## Of the bar, for x1 to x5: as the digits.
const COLORS: Array[Color] = [Color("ffe9a0"), Color("ffd23f"), Color("ff8a1f"), Color("ff4d4d"), Color("b083f0")]
const POP_SECONDS: float = 0.3
const FLASH_SECONDS: float = 0.09
## Swelling of the digits in a pop, one after the other.
const SWELL: Array[float] = [1.5, 1.35, 1.2, 1.1, 1.0]
const HOP: Array[int] = [-2, -4, -3, -1, 0]

var kills: int = 0
var multiplier: int = 1
## 0..1 of the time for the next kill.
var left: float = 0.0
var _pop: float = 0.0
## True when the last pop was a higher multiplier.
var _is_rise: bool = false
var _known: bool = false
var _drawn: Array = []


func _init() -> void:
	name = "KillStreak"
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false
	size = SIZE


## Kills of a streak that shows: from the second on, while its time runs.
static func shown_kills(player: PlayerState, tick: int) -> int:
	return player.kill_streak if player != null and player.kill_streak > 1 and tick < player.kill_streak_until else 0


## Part 0..1 of the time that is left for the next kill.
static func time_left(player: PlayerState, tick: int, fraction: float) -> float:
	return clampf((float(player.kill_streak_until - tick) - fraction) / float(KillStreak.WINDOW_TICKS), 0.0, 1.0)


func show_streak(player: PlayerState, tick: int, fraction: float, delta: float) -> void:
	var now: int = shown_kills(player, tick)
	_pop = maxf(_pop - delta, 0.0)
	if now > 0:
		var factor: int = KillStreak.multiplier(now)
		if now > kills and _known:
			_pop = POP_SECONDS
			_is_rise = factor > multiplier or kills == 0
		multiplier = factor
		left = time_left(player, tick, fraction)
	kills = now
	_known = player != null
	visible = kills > 0
	if not visible:
		return
	var drawn: Array = [kills, ceili(left * BAR.x), pop_step(), is_flashing()]
	if drawn != _drawn:
		_drawn = drawn
		queue_redraw()


## The next show_streak() pops for nothing it finds.
func forget() -> void:
	_known = false
	kills = 0
	_pop = 0.0


func is_popping() -> bool:
	return _pop > 0.0


func is_flashing() -> bool:
	return _pop > POP_SECONDS - FLASH_SECONDS and _is_rise and AccessOptions.allows_flashing()


## Index into SWELL and HOP.
func pop_step() -> int:
	return mini(int((1.0 - _pop / POP_SECONDS) * float(SWELL.size())), SWELL.size() - 1)


func _draw() -> void:
	var step: int = pop_step()
	if multiplier >= 2:
		var digits: Vector2 = (DIGITS * (SWELL[step] if _is_rise else 1.0)).round()
		var at: Vector2 = (Vector2(SIZE.x * 0.5, DIGITS.y * 0.5) - digits * 0.5).round()
		if not _is_rise:
			at.y += float(HOP[step])
		draw_texture_rect(EventArt.streak(multiplier, is_flashing()), Rect2(at, digits), false)
	var words: String = "%d kills" % kills
	var width: float = float(TextWrap.text_width(words, FONT, FONT_SIZE))
	var baseline: Vector2 = Vector2(roundf((SIZE.x - width) * 0.5), DIGITS.y + 8.0 + (float(HOP[step]) * 0.5 if multiplier < 2 else 0.0))
	draw_string_outline(FONT, baseline.round(), words, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 1, INK)
	draw_string(FONT, baseline.round(), words, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, CREAM)
	var bar: Rect2 = Rect2(Vector2((SIZE.x - BAR.x) * 0.5, SIZE.y - BAR.y), BAR)
	draw_rect(bar.grow(1.0), INK)
	draw_rect(bar, TRACK)
	var fill: float = ceilf(left * BAR.x)
	if fill > 0.0:
		var color: Color = COLORS[clampi(multiplier - 1, 0, COLORS.size() - 1)]
		draw_rect(Rect2(bar.position, Vector2(fill, BAR.y)), color)
		draw_rect(Rect2(bar.position, Vector2(fill, 1)), color.lerp(Color.WHITE, 0.5))

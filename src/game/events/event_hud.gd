class_name EventHud
extends CanvasLayer
## What the world events put on the screen (SPEC 11.7): the notices at the top, the red moon
## beside the clock, the arrow toward a wave and the kill streak. It runs after the HUD, keeps
## clear of what the HUD covers (Hud.covered_rects()) and tells it its own places
## (Hud.event_rects). View only.

const LAYER: int = 5
const GAP: int = 2
const EDGE: int = 6
## Heights the streak tries, at the left edge, then at the right one.
const STREAK_ROWS: Array[int] = [112, 92, 132, 152, 72, 172]

var hud: Hud = null
var notices: EventNotices = EventNotices.new()
var notice_panel: NoticePanel = null
var badge: MoonBadge = null
var arrow: WaveArrow = null
var streak: StreakView = null


func _init() -> void:
	name = "EventHud"
	layer = LAYER
	arrow = WaveArrow.new()
	streak = StreakView.new()
	badge = MoonBadge.new()
	notice_panel = NoticePanel.new()
	for control: Control in [arrow, streak, badge, notice_panel]:
		add_child(control)


## One frame. `state` and the player `player_id` as they are now, on a screen of
## `screen` px.
func update(state: GameState, player_id: int, screen: Vector2i, fraction: float, delta: float) -> void:
	var player: PlayerState = state.players.get(player_id, null)
	var arrow_age: float = MoonLook.arrow_age(state, fraction)
	badge.show_text(MoonLook.badge_text(state), arrow_age >= 0.0, delta)
	if hud != null:
		hud.clock_side = int(badge.size.x) + GAP * 2 if badge.visible else 0
		badge.position = Vector2(hud.clock.position.x - GAP * 2 - badge.size.x, 1)
	notices.advance(delta)
	if notice_panel.show_notice(notices.current, notices.alpha()):
		var fitted: Vector2i = MenuUi.fit(notice_panel)
		notice_panel.position = notice_place(fitted, screen, _top(), _right(screen))
		notice_panel.position.y -= float(notice_panel.rise())
	var taken: Array[Rect2i] = []
	if hud != null:
		taken = hud.covered_rects()
	streak.show_streak(player, state.tick, fraction, delta)
	if streak.visible:
		streak.position = Vector2(streak_place(screen, _without(taken, streak)))
	arrow.point(arrow_age, Vector2.from_angle(state.world.events.wave_angle), screen, taken)
	if hud != null:
		hud.event_rects = rects()


## Places taken by the parts that show now.
func rects() -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	for control: Control in [badge, notice_panel, streak]:
		if control.visible:
			out.append(Rect2i(control.get_rect()))
	return out


func resync() -> void:
	streak.forget()


## The notice is centred at `top`, a little to the left when it would reach into what starts at
## `right`. Pure.
static func notice_place(size: Vector2i, screen: Vector2i, top: int, right: int) -> Vector2:
	return Vector2(maxi(mini(floori(float(screen.x - size.x) / 2.0), right - GAP - size.x), GAP), top)


## Where the streak goes: beside the fight, at the left or right edge, clear of `taken`. Pure.
static func streak_place(screen: Vector2i, taken: Array[Rect2i]) -> Vector2i:
	var size: Vector2i = Vector2i(StreakView.SIZE)
	for x: int in [EDGE, screen.x - EDGE - size.x]:
		for y: int in STREAK_ROWS:
			var spot: Rect2i = Rect2i(Vector2i(x, y), size)
			var is_free: bool = true
			for rect: Rect2i in taken:
				if rect.grow(GAP).intersects(spot):
					is_free = false
					break
			if is_free:
				return spot.position
	return Vector2i(EDGE, STREAK_ROWS[0])


## Left edge of what stands at the top right, for a notice beside it.
func _right(screen: Vector2i) -> int:
	if hud == null or AccessOptions.big_messages:
		return screen.x
	if hud.save_toast.visible:
		return int(hud.save_toast.position.x)
	return int(badge.position.x) if badge.visible else int(hud.clock.position.x)


## First free line at the top centre: under the co-op message and the boss's bar.
func _top() -> int:
	if hud == null:
		return Hud.MARGIN
	var top: int = Hud.MARGIN
	if hud.boss_bar != null and hud.boss_bar.is_shown():
		top = int(hud.boss_bar.bar_origin().y) + BossBar.HEIGHT + BossBar.GAP + GAP
	if hud.coop_message.visible:
		top = maxi(top, int(hud.coop_message.get_rect().end.y) + GAP)
	# The badge and the bars reach into the middle when the notice is twice as big.
	if AccessOptions.big_messages:
		top = maxi(top, int(badge.get_rect().end.y) + GAP if badge.visible else 0)
		top = maxi(top, int(hud.stats.get_rect().end.y) + GAP)
	return top


## `taken` without the place `control` had in the last frame.
static func _without(taken: Array[Rect2i], control: Control) -> Array[Rect2i]:
	var own: Rect2i = Rect2i(control.get_rect())
	return taken.filter(func(rect: Rect2i) -> bool: return rect != own)

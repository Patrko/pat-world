extends Control
## Style gallery for src/game/ui/theme.tres: every theme style on one 480x270 screen,
## for screenshots and visual review. States are shown statically: the "Hover" button
## gets the hover style as its normal style, "Focus" holds keyboard focus, "Pressed"
## is a pressed toggle and "Disabled" is disabled.
##
## HUD components (task 7, src/game/hud/) in sample states, fed sample data (no game
## state): stats panel normal and starving (hunger 0, its icon blinking red, starting
## on), clock by day (sun) and by night (moon) right-aligned like in the HUD, the quest
## tracker below them, the target brackets with the "[E] Chop" prompt above them, the
## fainted message, and the hotbar (no number row) with a selected (raised) slot and the
## Q/R skill slots (Q: the Power Strike icon with the cooldown sweep at COOLDOWN_SAMPLE, R:
## empty).

## Hotbar sample: [icon key, count] per filled slot, left to right; the rest stay empty.
const SLOT_SAMPLES: Array[Array] = [
	[&"wood", 24], [&"stone_axe", 1], [&"stone", 12], [&"berries", 5], [&"torch", 3],
]
const SELECTED_SLOT: int = 1
const SELECTED_LIST_ITEM: int = 1

const MARGIN: int = 8
const GAP: int = 2
const QUEST_SAMPLE: Dictionary = {
	"title": "The Hermit's Request",
	"objectives": [
		{"text": "Gather wood", "count": 7, "need": 10},
		{"text": "Craft a stone axe", "count": 1, "need": 1},
		{"text": "Visit the hermit", "count": 0, "need": 1},
	],
}
## Skill icon of the Q slot sample (skill_icons.json key).
const SKILL_ICON_SAMPLE: StringName = &"skill_power_strike"
const COOLDOWN_SAMPLE: float = 0.6
## Top-left of the sample target tile under the prompt.
const OUTLINE_TILE_POS: Vector2i = Vector2i(272, 184)

@onready var _hover_button: Button = %HoverButton
@onready var _focus_button: Button = %FocusButton
@onready var _list: ItemList = %List
@onready var _stats: StatsPanel = %HudStats
@onready var _stats_starving: StatsPanel = %HudStatsStarving
@onready var _clock_day: ClockPanel = %HudClockDay
@onready var _clock_night: ClockPanel = %HudClockNight
@onready var _quest: QuestTracker = %HudQuest
@onready var _outline: TargetOutline = %HudOutline
@onready var _prompt: InteractionPrompt = %HudPrompt
@onready var _fainted: HudMessage = %HudFainted
@onready var _hotbar: Hotbar = %HudHotbar


func _ready() -> void:
	_hover_button.add_theme_stylebox_override(&"normal", _hover_button.get_theme_stylebox(&"hover"))
	_focus_button.grab_focus()
	_list.select(SELECTED_LIST_ITEM)
	_hud_samples()


func _hud_samples() -> void:
	var screen: Vector2i = Vector2i(size)
	_stats.set_values(85, 100, 62, 100, 40, 100)
	var stats_size: Vector2i = _fit(_stats)
	_place(_stats, Vector2i(MARGIN, 152))
	_stats_starving.set_values(37, 100, 0, 100, 90, 100)
	_stats_starving.set_starving(true)
	_fit(_stats_starving)
	_place(_stats_starving, Vector2i(MARGIN, 152 + stats_size.y + GAP))

	var day: ClockState = ClockState.new()
	day.day = 3
	day.tick_in_day = ClockState.ticks_at(12, 7)
	_clock_day.set_clock(HudModel.clock_text(day), HudModel.shows_moon(day.phase()))
	var night: ClockState = ClockState.new()
	night.day = 3
	night.tick_in_day = ClockState.ticks_at(23, 48)
	_clock_night.set_clock(HudModel.clock_text(night), HudModel.shows_moon(night.phase()))
	var clock_size: Vector2i = _fit(_clock_day)
	_place(_clock_day, Vector2i(screen.x - MARGIN - clock_size.x, MARGIN))
	var night_size: Vector2i = _fit(_clock_night)
	_place(_clock_night, Vector2i(screen.x - MARGIN - night_size.x, MARGIN + clock_size.y + GAP))

	_quest.set_quest(QUEST_SAMPLE)
	var quest_size: Vector2i = _fit(_quest)
	quest_size.x = maxi(quest_size.x, clock_size.x)
	_quest.size = Vector2(quest_size)
	_place(_quest, Vector2i(screen.x - MARGIN - quest_size.x, MARGIN + 2 * (clock_size.y + GAP)))

	_outline.show_tile(Vector2i.ZERO)
	_outline.position = Vector2(OUTLINE_TILE_POS)
	_prompt.set_verb(HudModel.node_verb(ContentDB.node(&"oak_tree")))
	var prompt_size: Vector2i = _fit(_prompt)
	var bounds: Rect2i = Rect2i(OUTLINE_TILE_POS, Vector2i(WorldMap.TILE_SIZE, WorldMap.TILE_SIZE))
	var prompt_pos: Vector2i = HudModel.prompt_position(bounds, prompt_size, Vector2i.UP, screen)
	_place(_prompt, prompt_pos)
	_prompt.set_pointer(HudModel.PROMPT_ABOVE, HudModel.prompt_pointer(bounds, prompt_pos, prompt_size,
			HudModel.PROMPT_ABOVE))

	_fainted.set_text("You passed out...")
	var fainted_size: Vector2i = _fit(_fainted)
	_place(_fainted, Vector2i(screen.x - MARGIN - fainted_size.x, 160))

	for i: int in SLOT_SAMPLES.size():
		var key: StringName = SLOT_SAMPLES[i][0]
		var count: int = SLOT_SAMPLES[i][1]
		_hotbar.set_slot(i, key, count)
	_hotbar.set_selected(SELECTED_SLOT)
	_hotbar.skill_q().set_icon(UiAssets.skill_icon(SKILL_ICON_SAMPLE))
	_hotbar.skill_q().set_cooldown(COOLDOWN_SAMPLE)
	_place(_hotbar, Vector2i(floori((screen.x - _hotbar.items_width()) / 2.0),
			screen.y - MARGIN - int(_hotbar.size.y)))


static func _fit(control: Control) -> Vector2i:
	var fitted: Vector2i = Vector2i(control.get_combined_minimum_size())
	control.size = Vector2(fitted)
	return fitted


static func _place(control: Control, pos: Vector2i) -> void:
	control.position = Vector2(pos)

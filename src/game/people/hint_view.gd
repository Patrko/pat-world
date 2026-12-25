class_name HintView
extends CanvasLayer
## The tutorial hint on the screen (SPEC 11.9): a small panel above the hotbar, with the key
## that closes it. View only: HintGuide decides, this passes it the time, the player's events
## and what is in the way (a window, the pause menu). Esc closes the hint and nothing else.
## Off with the setting `tutorial_hints` and in worlds that are not saved.

const LAYER: int = 5
const CLOSE_TEXT: String = "{pause}: got it"
const TITLE: String = "Tip"
const TEXT_WIDTH: int = 230
const BIG_TEXT_WIDTH: int = 380
const ABOVE_HOTBAR: int = 4
const FADE_SECONDS: float = 0.2
## Comes up this many pixels while it fades in.
const RISE: int = 4

var player_id: int = GameServer.local_player_id
var guide: HintGuide = HintGuide.new()
## False = no hints at all (an unsaved world).
var enabled: bool = false
var hud: Hud = null
var panels: PanelManager = null
var pause_menu: PauseMenu = null

var panel: PanelContainer = null
var title_label: Label = null
var text_label: Label = null
var close_label: KeyLabel = null

var _text_of: StringName = &""


func _init() -> void:
	name = "Hints"
	layer = LAYER
	process_priority = Hud.PROCESS_PRIORITY + 1
	panel = PanelContainer.new()
	panel.name = "Hint"
	panel.theme_type_variation = &"SmallPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.visible = false
	add_child(panel)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override(&"separation", 1)
	panel.add_child(rows)
	var head: HBoxContainer = HBoxContainer.new()
	head.name = "Head"
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(head)
	title_label = GamePanel._label(TITLE, &"LabelHighlight")
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_label)
	close_label = KeyLabel.new(CLOSE_TEXT, &"LabelMuted")
	head.add_child(close_label)
	text_label = GamePanel._label("", &"")
	rows.add_child(text_label)


func _ready() -> void:
	GameServer.event.connect(_on_event)
	GameSettings.changed.connect(_on_settings_changed)
	var state: GameState = GameServer.state
	if state != null:
		start(HintStore.world_key(GameServer.current_world_slug, state.world.seed,
				GameServer.role == GameServer.ROLE_CLIENT), state.clock.day)


func _exit_tree() -> void:
	if GameServer.event.is_connected(_on_event):
		GameServer.event.disconnect(_on_event)
		GameSettings.changed.disconnect(_on_settings_changed)


func start(world: String, day: int) -> void:
	enabled = not world.is_empty()
	if enabled:
		guide.start(world, day)
	if hud != null and hud.buff_bar != null:
		hud.buff_bar.start(world)


func _process(delta: float) -> void:
	var state: GameState = GameServer.state
	var player: PlayerState = null if state == null else state.players.get(player_id, null)
	if player == null or state.world.map == null or not is_on():
		guide.shown = &""
	else:
		guide.advance(delta, state, player, in_the_way())
	show_hint(guide.shown, guide.age())


func is_on() -> bool:
	return enabled and GameSettings.settings.tutorial_hints


## True while a window or the pause menu is open, or the player builds.
func in_the_way() -> bool:
	return (panels != null and panels.open_panel() != PanelRules.NONE) or (pause_menu != null and pause_menu.is_open()) \
			or (hud != null and hud.building)


## Draws hint `id` (&"" = none), `age` seconds after it came.
func show_hint(id: StringName, age: float) -> void:
	panel.visible = not id.is_empty()
	if id.is_empty():
		_text_of = &""
		return
	if id != _text_of:
		_text_of = id
		_write(id)
	var fade: float = clampf(age / FADE_SECONDS, 0.0, 1.0)
	panel.modulate.a = fade
	var screen: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(480, 270)
	var bottom: float = hud.hotbar.position.y if hud != null else screen.y - 32.0
	panel.position = Vector2(floorf((screen.x - panel.size.x) / 2.0),
			bottom - ABOVE_HOTBAR - panel.size.y + roundf((1.0 - fade) * RISE))


## Where the hint is on the screen (an empty rect without one): bubbles keep clear of it.
func covered_rect() -> Rect2i:
	return Rect2i(panel.get_rect()) if panel.visible else Rect2i()


func _write(id: StringName) -> void:
	var text: String = KeyNames.fill(HintRules.TEXTS[id])
	if AccessOptions.big_messages:
		AccessOptions.show_message(text_label, text, BIG_TEXT_WIDTH)
	else:
		AccessOptions.show_message(text_label, "\n".join(BubbleLayout.fit_text(text, TextWrap.theme_font(),
				TextWrap.theme_font_size(), TEXT_WIDTH)))
	panel.reset_size()
	panel.size = panel.get_combined_minimum_size()


func _input(event: InputEvent) -> void:
	if panel.visible and event.is_action_pressed(&"pause") and not in_the_way():
		guide.close()
		get_viewport().set_input_as_handled()


func _on_event(e: GameEvent) -> void:
	if enabled and e.player_id == player_id:
		guide.on_event(e)


## A key or the text size may have changed.
func _on_settings_changed(_settings: SettingsModel) -> void:
	_text_of = &""

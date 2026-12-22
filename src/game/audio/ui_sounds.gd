class_name UiSounds
extends Node
## Interface sounds (SPEC 10.1) of the button screens and panels: watch() hooks every
## button and slider under a node, also ones added later. One sound per frame at most: a
## click may close a screen, move the focus and send a command all at once, and only the
## most telling of these is heard. say() plays now and wins; queue() plays at the end of
## the frame unless something was said. Focus sounds are for moving around with the
## keyboard or the mouse, so a screen focusing its first button right after opening
## or after another interface sound is silent.

## No focus sound this long after another interface sound, or after the scene opened.
const FOCUS_REST_MSEC: int = 90
const OPENING_MSEC: int = 250
## A dragged slider ticks at most this often.
const SLIDER_MSEC: int = 110
const _WATCHED: StringName = &"ui_sound_watched"

var player: EffectPlayer = null

var _roots: Array[Node] = []
var _focus_roots: Array[Node] = []
var _queued: StringName = &""
var _said: bool = false
var _last_msec: int = -1000
var _open_msec: int = 0


func _init(p_player: EffectPlayer = null) -> void:
	name = "UiSounds"
	player = p_player
	_open_msec = Time.get_ticks_msec()


func _enter_tree() -> void:
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_on_node_added)


## Hooks the controls under `root`; `focus` = also tick when the focus moves (menus).
func watch(root: Node, focus: bool) -> void:
	_roots.append(root)
	if focus:
		_focus_roots.append(root)
	_hook_all(root, focus)


## Plays `effect` now (SoundRules.HANDLED = another event makes the sound: only keeps the
## rest of this frame quiet; &"" = nothing).
func say(effect: StringName) -> void:
	if effect.is_empty():
		return
	_said = true
	_last_msec = Time.get_ticks_msec()
	if effect != SoundRules.HANDLED:
		player.play(effect)


## Plays `effect` (&"" = nothing) at the end of the frame if nothing else was said. The
## last one queued wins, but a focus sound never replaces another.
func queue(effect: StringName) -> void:
	if effect.is_empty() or (effect == SoundBank.UI_FOCUS and not _queued.is_empty()):
		return
	_queued = effect


func _process(_delta: float) -> void:
	flush()


## Ends the frame: plays what is queued (see queue()).
func flush() -> void:
	var effect: StringName = _queued
	var said: bool = _said
	_queued = &""
	_said = false
	if effect.is_empty() or said:
		return
	if effect == SoundBank.UI_FOCUS:
		var now: int = Time.get_ticks_msec()
		if now - _last_msec < FOCUS_REST_MSEC or now - _open_msec < OPENING_MSEC:
			return
		player.play(effect)
		return
	say(effect)
	_said = false


func _hook_all(node: Node, focus: bool) -> void:
	_hook(node, focus)
	for child: Node in node.get_children():
		_hook_all(child, focus)


func _hook(node: Node, focus: bool) -> void:
	var button: BaseButton = node as BaseButton
	var slider: Slider = node as Slider
	if (button == null and slider == null) or node.has_meta(_WATCHED):
		return
	node.set_meta(_WATCHED, true)
	if button != null:
		button.pressed.connect(_on_pressed.bind(button))
	else:
		slider.value_changed.connect(_on_slid)
	if focus:
		(node as Control).focus_entered.connect(_on_focused)


func _on_node_added(node: Node) -> void:
	if not (node is BaseButton or node is Slider):
		return
	for root: Node in _roots:
		if root.is_ancestor_of(node):
			_hook(node, _focus_roots.has(root))
			return


func _on_pressed(button: BaseButton) -> void:
	# Its own handlers ran first: a command it sent has already spoken.
	if _said:
		return
	var labelled: Button = button as Button
	say(SoundRules.button_effect(labelled.text if labelled != null else ""))


func _on_focused() -> void:
	# A click focuses the button on its way down; the press that follows is the sound.
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		queue(SoundBank.UI_FOCUS)


func _on_slid(_value: float) -> void:
	if Time.get_ticks_msec() - _last_msec >= SLIDER_MSEC:
		queue(SoundBank.UI_CONFIRM)

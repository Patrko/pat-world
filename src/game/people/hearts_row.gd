class_name HeartsRow
extends Control
## Five hearts with halves (SPEC 11.8), beside an NPC's name. View only: set_friend(), then
## advance() every frame. New points fill the hearts one half after the other, and a wave
## runs through the row; fewer points simply show. `asked` is true while the mouse is on it,
## it has the focus, or for a moment after the points changed: the window then shows
## FriendInfo.text() (`info_changed`).

signal info_changed

const GAP: int = 1
const CELL: int = 9
const FILL_SECONDS: float = 0.16
## A heart hops 1 px up for this long, the next one starts HOP_STEP_SECONDS later.
const HOP_SECONDS: float = 0.12
const HOP_STEP_SECONDS: float = 0.07
const TELL_SECONDS: float = 3.0

var asked: bool = false

var _npc_id: StringName = &""
var _points: int = 0
var _halves: int = 0
var _fill: float = 0.0
## Seconds since the wave started; negative = no wave.
var _wave: float = -1.0
var _tell_left: float = 0.0
var _hovered: bool = false


func _init() -> void:
	name = "Hearts"
	custom_minimum_size = Vector2(row_width(), CELL + 1)
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_STOP
	focus_mode = FOCUS_ALL
	mouse_entered.connect(_on_hover.bind(true))
	mouse_exited.connect(_on_hover.bind(false))
	focus_entered.connect(_update_asked)
	focus_exited.connect(_update_asked)


static func row_width() -> int:
	return Friendship.MAX_HEARTS * (CELL + GAP) - GAP


## Shows `points` of friendship with NPC `npc_id`; the same NPC with other points: animated.
func set_friend(npc_id: StringName, points: int) -> void:
	if npc_id == _npc_id and points == _points:
		return
	var up: bool = npc_id == _npc_id and points > _points
	var same: bool = npc_id == _npc_id
	_npc_id = npc_id
	_points = points
	if up:
		_wave = 0.0
		_fill = 0.0
	else:
		_halves = FriendInfo.halves(points)
	if same:
		tell()
	else:
		_tell_left = 0.0
		_update_asked()
	queue_redraw()


## Shows the text for TELL_SECONDS (also the keyboard's way to it).
func tell() -> void:
	_tell_left = TELL_SECONDS
	_update_asked()
	info_changed.emit()


func info() -> String:
	return FriendInfo.text(_npc_id, _points) if not _npc_id.is_empty() else ""


## Half hearts drawn now (on their way while they fill).
func shown_halves() -> int:
	return _halves


func advance(delta: float) -> void:
	if _tell_left > 0.0:
		_tell_left -= delta
		_update_asked()
	var target: int = FriendInfo.halves(_points)
	if _halves < target:
		_fill += delta
		while _fill >= FILL_SECONDS and _halves < target:
			_fill -= FILL_SECONDS
			_halves += 1
			queue_redraw()
	if _wave >= 0.0:
		_wave += delta
		if _wave > HOP_SECONDS + HOP_STEP_SECONDS * float(Friendship.MAX_HEARTS):
			_wave = -1.0
		queue_redraw()


## Pixels heart `index` is up now: 1 while the wave passes it.
func hop_of(index: int) -> int:
	if _wave < 0.0:
		return 0
	var since: float = _wave - HOP_STEP_SECONDS * float(index)
	return 1 if since >= 0.0 and since < HOP_SECONDS else 0


func _draw() -> void:
	for i: int in Friendship.MAX_HEARTS:
		var filled: int = clampi(_halves - i * 2, 0, 2)
		var key: StringName = &"empty" if filled == 0 else (&"half" if filled == 1 else &"full")
		draw_texture(UiAssets.heart(key), Vector2(i * (CELL + GAP), 1 - hop_of(i)))


func _on_hover(inside: bool) -> void:
	_hovered = inside
	_update_asked()


func _update_asked() -> void:
	var now: bool = _hovered or has_focus() or _tell_left > 0.0
	if now != asked:
		asked = now
		info_changed.emit()

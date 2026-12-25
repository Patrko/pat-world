class_name EventNotices
extends RefCounted
## The big notices about world events (SPEC 11.7), one at a time: which events have one, the
## words, and how long each stays. A notice of the same topic takes the place of an older one
## ("Wave 3" of "Wave 2"). Pure; NoticePanel draws `current`.

const TOPIC_MOON: StringName = &"moon"
const TOPIC_METEORS: StringName = &"meteors"
const TOPIC_BOSS: StringName = &"boss"
const LONG_SECONDS: float = 7.0
const SHORT_SECONDS: float = 3.5
const MAX_WAITING: int = 3
const FADE_SECONDS: float = 0.25


class Notice:
	extends RefCounted
	var topic: StringName = &""
	## Name in ui/weather.png, or a map marker with is_marker.
	var icon: StringName = &""
	var is_marker: bool = false
	var title: String = ""
	var text: String = ""
	var is_alarm: bool = false
	var seconds: float = LONG_SECONDS
	var age: float = 0.0


var current: Notice = null
var _waiting: Array[Notice] = []


## Event `e` as the player `player_id` sees it; events of other players say nothing.
func on_event(e: GameEvent, player_id: int) -> void:
	var notice: Notice = notice_of(e, player_id)
	if notice == null:
		return
	if current != null and current.topic == notice.topic:
		current = notice
		return
	for i: int in _waiting.size():
		if _waiting[i].topic == notice.topic:
			_waiting[i] = notice
			return
	if current == null:
		current = notice
	elif _waiting.size() < MAX_WAITING:
		_waiting.append(notice)


func advance(delta: float) -> void:
	if current == null:
		return
	current.age += delta
	if current.age >= current.seconds:
		current = _waiting.pop_front() if not _waiting.is_empty() else null


func clear() -> void:
	current = null
	_waiting.clear()


## 0..1: how much of the current notice shows.
func alpha() -> float:
	if current == null:
		return 0.0
	return clampf(minf(current.age, current.seconds - current.age) / FADE_SECONDS, 0.0, 1.0)


static func notice_of(e: GameEvent, player_id: int) -> Notice:
	if e.player_id != 0 and e.player_id != player_id:
		return null
	match e.type:
		&"blood_moon_coming":
			return _make(TOPIC_MOON, &"blood_moon", "A blood moon rises tonight",
					"Go home, repair your walls\nand light your fires.", true)
		&"blood_moon_started":
			return _make(TOPIC_MOON, &"blood_moon", "The blood moon is up", "They are coming for your home.", true)
		&"blood_moon_wave":
			var way: Variant = e.data.get("direction")
			var from: String = "From the %s!" % MoonLook.direction_name(way) if way is Vector2 else ""
			return _make(TOPIC_MOON, &"blood_moon", "Wave %d" % SerialUtil.to_int(e.data.get("wave"), 1), from, true,
					SHORT_SECONDS)
		&"blood_moon_ended":
			return _make(TOPIC_MOON, &"clear", "The blood moon is over", "The sun is coming up.", false)
		&"blood_moon_survived":
			return _make(TOPIC_MOON, &"clear", "You made it!", "A chest waits beside your bed.", false)
		&"meteor_shower_coming":
			return _make(TOPIC_METEORS, &"meteor", "Shooting stars tonight", "Some will land. Keep out of the circles\nand look for glowing rocks.", false)
		&"boss_returned":
			var boss: EnemyDef = ContentDB.enemy(SerialUtil.to_string_name(e.data.get("def_id")))
			if boss == null:
				return null
			var back: Notice = _make(TOPIC_BOSS, boss.lair, "The %s is back" % boss.display_name.to_lower(),
					"It guards its lair again,\nand new treasure.", false)
			back.is_marker = true
			return back
	return null


static func _make(topic: StringName, icon: StringName, title: String, text: String, is_alarm: bool,
		seconds: float = LONG_SECONDS) -> Notice:
	var out: Notice = Notice.new()
	out.topic = topic
	out.icon = icon
	out.title = title
	out.text = text
	out.is_alarm = is_alarm
	out.seconds = seconds
	return out

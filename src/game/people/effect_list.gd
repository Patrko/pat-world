class_name EffectList
extends RefCounted
## What the buff bar shows of the local player (SPEC 11.3, 11.7): the running buffs, then the
## status effects, then the heat. Pure but for its memory of how long each one lasted when it
## began, which the shrinking ring needs and the state does not have.
##
## update() gives one {id, icon, name, text, fraction, seconds, good} per effect; `seconds`
## -1 = until something else ends it. Status effects (PlayerState.effects) and the heat
## (class Heat) are read by name, so this also runs with a simulation that has neither.

const STATUS: Dictionary[StringName, Array] = {
	&"burning": ["Burning", "You lose health. Water puts it out."],
	&"poisoned": ["Poisoned", "You lose health, slowly."],
	&"frozen": ["Frozen", "You walk slowly."],
	&"stunned": ["Stunned", "You can't do anything for a moment."],
	&"wet": ["Wet", "You can't catch fire, but lightning hits harder."],
}
const HOT: StringName = &"hot"
const HOT_NAME: String = "Too hot"
const HOT_TEXT: String = "You get hungry twice as fast. Wear something cool, or wait for the night."
const HOT_ICON: Texture2D = preload("res://assets/placeholder/ui/icon_sun.png")
const HEAT_CLASS: StringName = &"Heat"

## Effect id -> ticks it had when it began.
var _totals: Dictionary[StringName, int] = {}

static var _heat: GDScript = null
static var _heat_known: bool = false


func update(state: GameState, player: PlayerState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var running: Dictionary[StringName, bool] = {}
	for buff: Dictionary in Buffs.active(player):
		var id: StringName = buff["id"]
		var key: StringName = StringName("buff_%s" % id)
		running[key] = true
		out.append(_entry(key, UiAssets.effect_icon(buff["icon"]), buff["name"], ContentDB.buff(id).description,
				buff["ticks"], _known_total(id, buff["ticks"]), true))
	var effects: Dictionary = SerialUtil.to_dict(player.get(&"effects"))
	for id: StringName in STATUS:
		if not effects.has(id):
			continue
		var ticks: int = (effects[id] as Vector2i).x
		running[id] = true
		out.append(_entry(id, UiAssets.effect_icon(id), STATUS[id][0], STATUS[id][1], ticks, ticks, false))
	if is_hot(state, player.id):
		out.append({"id": HOT, "icon": HOT_ICON, "name": HOT_NAME, "text": HOT_TEXT, "fraction": 1.0, "seconds": -1,
				"good": false})
	for id: StringName in _totals.keys():
		if not running.has(id):
			_totals.erase(id)
	return out


func _entry(id: StringName, icon: Texture2D, title: String, text: String, ticks: int, total: int, good: bool) -> Dictionary:
	_totals[id] = maxi(_totals.get(id, total), ticks)
	return {"id": id, "icon": icon, "name": title, "text": text, "fraction": clampf(float(ticks) / float(_totals[id]), 0.0, 1.0),
			"seconds": ceili(float(ticks) / float(ClockState.TICKS_PER_SECOND)), "good": good}


## How long buff `id` lasted when `ticks` are left and nobody saw it begin (a loaded game):
## the shortest time a thing gives it for that is not shorter.
static func _known_total(id: StringName, ticks: int) -> int:
	var out: int = 0
	for item_id: StringName in ContentDB.item_ids():
		var def: ItemDef = ContentDB.item(item_id)
		if def.buff == id and def.buff_ticks >= ticks and (out == 0 or def.buff_ticks < out):
			out = def.buff_ticks
	return maxi(out, ticks)


## Heat.is_hot(state, player_id); false without that class.
static func is_hot(state: GameState, player_id: int) -> bool:
	if not _heat_known:
		_heat_known = true
		for entry: Dictionary in ProjectSettings.get_global_class_list():
			if entry["class"] == HEAT_CLASS:
				_heat = load(str(entry["path"])) as GDScript
	return _heat != null and bool(_heat.call(&"is_hot", state, player_id))

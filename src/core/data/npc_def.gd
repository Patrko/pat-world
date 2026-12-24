class_name NpcDef
extends Resource
## One non-hostile character (SPEC 4.11, 6). Instances are data: data/npcs/<id>.tres,
## loaded and validated by ContentDB. Rules live in Npcs, NpcSystem and TraderSystem.
##
## A dwelling NPC (home_dwelling set) lives at its WorldMap dwelling from the start of a
## new game (or from the next load, when the world is older than the NPC); a visitor
## (home_dwelling empty: the wandering trader) only appears when TraderSystem brings it.

## Dwelling ids an NPC can live in (WorldGen.DWELLING_NPCS); &"" = a visitor.
const HOMES: Array[StringName] = [&"", &"hermit", &"smith", &"farmer", &"ranger", &"alchemist", &"fisher"]
## What a schedule entry can make it do (NpcLife).
const DO_WORK: StringName = &"work"
const DO_DOOR: StringName = &"door"
const DO_INSIDE: StringName = &"inside"
const ACTIVITIES: Array[StringName] = [DO_WORK, DO_DOOR, DO_INSIDE]

## Unique id; also the file name (data/npcs/<id>.tres).
@export var id: StringName = &""
@export var display_name: String = ""
## Character sheet id: assets/placeholder/chars/<sheet>.png (resolved by views).
@export var sheet: StringName = &""
## WorldMap.dwellings key of its home (one of HOMES); &"" = visitor.
@export var home_dwelling: StringName = &""
## DialogueDef id opened when a player talks to it (at that dialogue's start node).
@export var dialogue: StringName = &""
## ShopDef id of its trades; &"" = it does not trade.
@export var shop: StringName = &""
## It wanders within this many tiles (each axis) of its home tile; 0 = stands still.
@export var wander_radius_tiles: int = 2
## Walking speed in pixels per tick while wandering.
@export var wander_speed_px: float = 0.5
## Dwelling NPCs: the places it works at by day, each {"offset": Vector2i (tiles from its
## home tile), "facing": Vector2i, "act": StringName (what it does there, for views)}.
@export var work_spots: Array[Dictionary] = []
## Dwelling NPCs: its day, each {"hour": int, "do": one of ACTIVITIES, "spots": indexes
## into work_spots (work only)}, by hour; an entry lasts until the next one, the last one
## until the first one of the next day.
@export var schedule: Array[Dictionary] = []:
	set(value):
		schedule = value
		_by_hour.clear()
## Dwelling NPCs: how far from its home tile it goes (each axis).
@export var life_radius_tiles: int = 8
## Speed in pixels per tick while running from an enemy.
@export var flee_speed_px: float = 1.3
## Item ids it is happy to get / would rather not get (Friendship).
@export var likes: Array[StringName] = []
@export var dislikes: Array[StringName] = []
## What it gives a friend, by hearts: {"hearts": int, "items": {item id: count},
## "recipes": [recipe id, ...]} (Friendship.give_present).
@export var presents: Array[Dictionary] = []

## The entry of `schedule` for each hour of the day (entry_at()), made when first asked for.
var _by_hour: Array[Dictionary] = []


func is_visitor() -> bool:
	return home_dwelling.is_empty()


static func spot_offset(spot: Dictionary) -> Vector2i:
	var value: Variant = spot.get("offset")
	return value if value is Vector2i else Vector2i.ZERO


static func spot_facing(spot: Dictionary) -> Vector2i:
	var value: Variant = spot.get("facing")
	return value if value is Vector2i else Vector2i.DOWN


static func spot_act(spot: Dictionary) -> StringName:
	return SerialUtil.to_string_name(spot.get("act"))


## The entry of `schedule` that holds at `hour` (0..23); {} without a schedule.
func entry_at(hour: int) -> Dictionary:
	if schedule.is_empty():
		return {}
	if _by_hour.is_empty():
		var current: Dictionary = schedule[schedule.size() - 1]
		for h: int in ClockState.HOURS_PER_DAY:
			for entry: Dictionary in schedule:
				if entry_hour(entry) == h:
					current = entry
			_by_hour.append(current)
	return _by_hour[hour]


static func entry_hour(entry: Dictionary) -> int:
	return SerialUtil.to_int(entry.get("hour"), -1)


static func entry_do(entry: Dictionary) -> StringName:
	return SerialUtil.to_string_name(entry.get("do"))


## Indexes into work_spots.
static func entry_spots(entry: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for value: Variant in SerialUtil.to_array(entry.get("spots")):
		out.append(SerialUtil.to_int(value, -1))
	return out


static func present_hearts(present: Dictionary) -> int:
	return SerialUtil.to_int(present.get("hearts"), 0)


static func present_items(present: Dictionary) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	var items: Dictionary = SerialUtil.to_dict(present.get("items"))
	for key: Variant in items:
		out[SerialUtil.to_string_name(key)] = SerialUtil.to_int(items[key], 0)
	return out


static func present_recipes(present: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	for value: Variant in SerialUtil.to_array(present.get("recipes")):
		out.append(SerialUtil.to_string_name(value))
	return out


## Problems with this definition's values (empty when valid). Dialogue, shop, item and
## recipe ids are checked by ContentDB.
func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if id.is_empty():
		out.append("id is empty")
	if display_name.is_empty():
		out.append("display_name is empty")
	if sheet.is_empty():
		out.append("sheet is empty")
	if not HOMES.has(home_dwelling):
		out.append("unknown home_dwelling \"%s\"" % home_dwelling)
	if dialogue.is_empty():
		out.append("dialogue is empty")
	if wander_radius_tiles < 0 or wander_radius_tiles > 8:
		out.append("wander_radius_tiles %d outside 0..8" % wander_radius_tiles)
	if not is_finite(wander_speed_px) or wander_speed_px <= 0.0 or wander_speed_px > 4.0:
		out.append("wander_speed_px %s outside (0, 4]" % str(wander_speed_px))
	if not is_finite(flee_speed_px) or flee_speed_px <= 0.0 or flee_speed_px > 4.0:
		out.append("flee_speed_px %s outside (0, 4]" % str(flee_speed_px))
	if life_radius_tiles < 1 or life_radius_tiles > 8:
		out.append("life_radius_tiles %d outside 1..8" % life_radius_tiles)
	_check_life(out)
	for item_id: StringName in likes:
		if dislikes.has(item_id):
			out.append("both likes and dislikes \"%s\"" % item_id)
	var last_hearts: int = 0
	for i: int in presents.size():
		var hearts: int = present_hearts(presents[i])
		if hearts <= last_hearts or hearts > Friendship.MAX_HEARTS:
			out.append("present %d: hearts %d not rising within 1..%d" % [i, hearts, Friendship.MAX_HEARTS])
		last_hearts = hearts
		var items: Dictionary[StringName, int] = present_items(presents[i])
		if items.is_empty() and present_recipes(presents[i]).is_empty():
			out.append("present %d: is empty" % i)
		for item_id: StringName in items:
			if items[item_id] < 1:
				out.append("present %d: item \"%s\" count < 1" % [i, item_id])
	return out


## Problems with work_spots and schedule.
func _check_life(out: PackedStringArray) -> void:
	for i: int in work_spots.size():
		var offset: Vector2i = spot_offset(work_spots[i])
		if maxi(absi(offset.x), absi(offset.y)) > life_radius_tiles:
			out.append("work_spot %d: offset %s is farther than life_radius_tiles" % [i, str(offset)])
		if spot_facing(work_spots[i]).length_squared() != 1:
			out.append("work_spot %d: facing is not up, down, left or right" % i)
		if spot_act(work_spots[i]).is_empty():
			out.append("work_spot %d: act is empty" % i)
	var last_hour: int = -1
	for i: int in schedule.size():
		var hour: int = entry_hour(schedule[i])
		if hour <= last_hour or hour >= ClockState.HOURS_PER_DAY:
			out.append("schedule %d: hour %d not rising within 0..23" % [i, hour])
		last_hour = hour
		if not ACTIVITIES.has(entry_do(schedule[i])):
			out.append("schedule %d: unknown activity \"%s\"" % [i, entry_do(schedule[i])])
		var spots: Array[int] = entry_spots(schedule[i])
		if entry_do(schedule[i]) == DO_WORK and spots.is_empty():
			out.append("schedule %d: work without spots" % i)
		for spot: int in spots:
			if spot < 0 or spot >= work_spots.size():
				out.append("schedule %d: unknown work spot %d" % [i, spot])

class_name WorldListModel
extends RefCounted
## Pure helpers behind the Load World list and the main menu's Continue (task 21, SPEC
## 4.12, 4.13). Static and node-free: turns SaveStore.list_worlds() entries
## (SaveFormat.summary() + "slug"; an unreadable save only {error, slug}) into rows.
##
## rows(): one row per entry, the most recently saved first; entries without a saved
## time after those with one; ties by name, then slug. A row:
##   slug     the save slot (GameServer.load_world / SaveStore.delete_world)
##   name     the world name; the slug for a save without one
##   broken   true when the save cannot be loaded (its "error" is not empty): the list
##            shows it greyed out with `error` instead of the details and Load is off
##   error    why (first letter capitalized), "" when loadable
##   day      "Day N" (in-game day); "" when broken
##   played   play time "h:mm" from played_ticks (ClockState.TICKS_PER_SECOND); "" when
##            broken
##   saved    "Saved YYYY-MM-DD HH:MM" in local time (`bias_minutes` east of UTC), ""
##            when the time is unknown
## continue_row(): the first loadable row (the newest), {} when there is none (the menu
## then hides Continue).

const SAVED_PREFIX: String = "Saved "


## Rows for `worlds` (class comment); `bias_minutes` = local time offset from UTC.
static func rows(worlds: Array[Dictionary], bias_minutes: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in worlds:
		out.append(row(entry, bias_minutes))
	out.sort_custom(_newer_first)
	return out


## One row for a list_worlds() entry (without sorting).
static func row(entry: Dictionary, bias_minutes: int) -> Dictionary:
	var slug: String = str(entry.get("slug", ""))
	var world_name: String = str(entry.get("world_name", "")).strip_edges()
	var error: String = str(entry.get("error", ""))
	var broken: bool = not error.is_empty()
	var saved_unix: int = maxi(SerialUtil.to_int(entry.get("saved"), 0), 0)
	return {
		"slug": slug,
		"name": world_name if not world_name.is_empty() else slug,
		"broken": broken,
		"error": CraftingModel.reason_text(error) if broken else "",
		"day": "" if broken else "Day %d" % maxi(SerialUtil.to_int(entry.get("day"), 1), 1),
		"played": "" if broken else play_time_text(SerialUtil.to_int(entry.get("played_ticks"), 0)),
		"saved": "" if saved_unix <= 0 else SAVED_PREFIX + date_text(saved_unix, bias_minutes),
		"saved_unix": saved_unix,
	}


## The first loadable row of `row_list` (rows() order), or {}.
static func continue_row(row_list: Array[Dictionary]) -> Dictionary:
	for r: Dictionary in row_list:
		if not r["broken"]:
			return r
	return {}


## Play time "h:mm" for `ticks` simulation ticks (minutes rounded down).
static func play_time_text(ticks: int) -> String:
	var minutes: int = floori(maxi(ticks, 0) / float(ClockState.TICKS_PER_SECOND * 60))
	return "%d:%02d" % [floori(minutes / 60.0), minutes % 60]


## "YYYY-MM-DD HH:MM" of unix time `unix` shifted by `bias_minutes`.
static func date_text(unix: int, bias_minutes: int) -> String:
	var d: Dictionary = Time.get_datetime_dict_from_unix_time(unix + bias_minutes * 60)
	return "%04d-%02d-%02d %02d:%02d" % [int(d["year"]), int(d["month"]), int(d["day"]),
			int(d["hour"]), int(d["minute"])]


## The system's offset from UTC in minutes (for date_text()).
static func local_bias_minutes() -> int:
	var zone: Dictionary = Time.get_time_zone_from_system()
	return SerialUtil.to_int(zone.get("bias"), 0)


static func _newer_first(a: Dictionary, b: Dictionary) -> bool:
	var sa: int = a["saved_unix"]
	var sb: int = b["saved_unix"]
	if sa != sb:
		return sa > sb
	var na: String = str(a["name"]).to_lower()
	var nb: String = str(b["name"]).to_lower()
	if na != nb:
		return na < nb
	return str(a["slug"]) < str(b["slug"])

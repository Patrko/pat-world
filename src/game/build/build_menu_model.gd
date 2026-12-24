class_name BuildMenuModel
extends RefCounted
## What the build menu shows (SPEC 11.5): its tabs, the pieces of the open tab and the
## details of the picked one, and the way the keys move through them. It remembers the last
## tab and the last piece of every tab. Built from BuildMenu's entries; reads the state,
## never changes it.

## The tabs whose pieces say how much damage they take.
const STRONG_TABS: Array[StringName] = [StructureDef.CATEGORY_WALLS, StructureDef.CATEGORY_DOORS, StructureDef.CATEGORY_DEFENCE]
## Cells next to each other in the grid.
const COLUMNS: int = 6

## The open tab and the piece picked in each tab.
var tab: StringName = &""
var picked: Dictionary[StringName, StringName] = {}
var entries: Array[BuildMenu.Entry] = []


## The tabs that have pieces, in the core's order.
static func tabs() -> Array[StringName]:
	var out: Array[StringName] = []
	for category: StringName in BuildMenu.categories():
		if not BuildMenu.pieces(category).is_empty():
			out.append(category)
	return out


## Reads the entries of the open tab again.
func refresh(state: GameState, player_id: int) -> void:
	var all: Array[StringName] = tabs()
	if tab not in all:
		tab = all[0] if not all.is_empty() else &""
	entries.clear()
	if state != null:
		entries = BuildMenu.entries(state, player_id, tab)
	if index_of(selected()) < 0 and not entries.is_empty():
		picked[tab] = entries[0].structure_id


## The piece picked in the open tab (&"" = none).
func selected() -> StringName:
	return picked.get(tab, &"")


func index_of(id: StringName) -> int:
	for i: int in entries.size():
		if entries[i].structure_id == id:
			return i
	return -1


func entry_of(id: StringName) -> BuildMenu.Entry:
	var index: int = index_of(id)
	return null if index < 0 else entries[index]


## Picks piece `id`, opening its tab. The caller refreshes when the tab changed. Returns
## whether it is a piece of the menu.
func select(id: StringName) -> bool:
	var def: StructureDef = ContentDB.structure(id)
	if def == null or def.category.is_empty():
		return false
	tab = def.category
	picked[tab] = id
	return true


func open_tab(which: StringName) -> void:
	if which in tabs():
		tab = which


## The next tab (`by` 1) or the one before (-1), round and round.
func step_tab(by: int) -> void:
	var all: Array[StringName] = tabs()
	if not all.is_empty():
		tab = all[posmod(all.find(tab) + by, all.size())]


## Moves the pick by `dir` in the grid. Left and right run on into the next row; up and down
## stay in their column and stop at the last piece.
func move(dir: Vector2i) -> void:
	if entries.is_empty():
		return
	var index: int = maxi(index_of(selected()), 0)
	var next: int = index + dir.x + dir.y * COLUMNS
	if dir.y > 0 and next >= entries.size():
		@warning_ignore("integer_division")
		var last_row: int = (entries.size() - 1) / COLUMNS
		@warning_ignore("integer_division")
		next = entries.size() - 1 if index / COLUMNS < last_row else index
	elif dir.y < 0 and next < 0:
		next = index
	picked[tab] = entries[clampi(next, 0, entries.size() - 1)].structure_id


## The piece `by` steps after `id` in its tab, round and round (build mode).
static func neighbour(id: StringName, by: int) -> StringName:
	var def: StructureDef = ContentDB.structure(id)
	if def == null:
		return id
	var pieces: Array[StructureDef] = BuildMenu.pieces(def.category)
	for i: int in pieces.size():
		if pieces[i].id == id:
			return pieces[posmod(i + by, pieces.size())].id
	return id


## The grid: {id, icon, owned, affordable} per piece. Plain data, so the panel can compare
## it with what it shows.
func cells() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: BuildMenu.Entry in entries:
		out.append({"id": entry.structure_id, "icon": ItemInfo.icon_of(entry.item_id), "owned": entry.owned,
				"affordable": entry.is_affordable})
	return out


## The picked piece: {id, name, about, costs: [{icon, name, have, need, missing}], notes:
## [{text, warn}]}; {} when nothing is picked.
func details(state: GameState, player_id: int) -> Dictionary:
	var entry: BuildMenu.Entry = entry_of(selected())
	if entry == null or state == null or not state.players.has(player_id):
		return {}
	return {
		"id": entry.structure_id,
		"name": BuildTexts.name_of(entry.structure_id),
		"about": BuildTexts.about(entry.structure_id),
		"costs": costs_of(entry, state.players[player_id].inventory),
		"notes": notes_of(entry),
	}


static func costs_of(entry: BuildMenu.Entry, inventory: Inventory) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item_id: StringName in entry.cost:
		var need: int = entry.cost[item_id]
		var have: int = inventory.count_of(item_id)
		var item: ItemDef = ContentDB.item(item_id)
		out.append({"icon": ItemInfo.icon_of(item_id), "name": String(item_id) if item == null else item.display_name,
				"have": have, "need": need, "missing": have < need})
	return out


## What there is to know besides the price: how much what keeps monsters out can take,
## finished pieces he carries, how many the price makes, and the station.
static func notes_of(entry: BuildMenu.Entry) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var def: StructureDef = ContentDB.structure(entry.structure_id)
	if def != null and def.category in STRONG_TABS:
		out.append({"text": "Strength %d" % def.max_hp, "warn": false})
	if entry.owned > 0:
		out.append({"text": "%d ready to place" % entry.owned, "warn": false})
	elif entry.makes > 1:
		out.append({"text": "Makes %d" % entry.makes, "warn": false})
	if not entry.is_station_near and entry.owned == 0:
		out.append({"text": BuildTexts.station_text(entry.station), "warn": true})
	if entry.reason == "recipe locked":
		out.append({"text": BuildTexts.reason_text(entry.reason), "warn": true})
	return out


## How many of piece `entry` the player can still place: the finished ones and what his
## materials make (nothing without the station).
static func pieces_left(entry: BuildMenu.Entry, inventory: Inventory) -> int:
	if entry.cost.is_empty() or not entry.is_station_near or entry.reason in ["no recipe", "recipe locked"]:
		return entry.owned
	var times: int = 1 << 30
	for item_id: StringName in entry.cost:
		@warning_ignore("integer_division")
		times = mini(times, inventory.count_of(item_id) / maxi(entry.cost[item_id], 1))
	return entry.owned + times * maxi(entry.makes, 1)

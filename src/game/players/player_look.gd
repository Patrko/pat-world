class_name PlayerLook
extends RefCounted
## Which tunic colour each player wears in a co-op world (task 27b), so that everybody is
## the same colour on every screen. Pure: only depends on the ids of the players in the
## world (absent players, who keep their id, take no colour).
##
## Colours: blue (the single player sheet), red, green, purple. Player `id` gets colour
## (id - 1) % 4, or the next free one (wrapping) when a lower present id has it already.

## Colour index -> character sheet (assets/placeholder/chars/) and map marker
## (map_markers.json; also the dot in the player lists).
const SHEETS: Array[StringName] = [&"player", &"player_red", &"player_green", &"player_purple"]
const MARKERS: Array[StringName] = [&"friend_blue", &"friend_red", &"friend_green", &"friend_purple"]
const COLOR_COUNT: int = 4


## Colour index of every id in `present_ids` (any order).
static func color_indices(present_ids: Array[int]) -> Dictionary[int, int]:
	var ids: Array[int] = present_ids.duplicate()
	ids.sort()
	var out: Dictionary[int, int] = {}
	var taken: Array[int] = []
	for id: int in ids:
		if out.has(id):
			continue
		var index: int = posmod(id - 1, COLOR_COUNT)
		for i: int in COLOR_COUNT:
			var candidate: int = (index + i) % COLOR_COUNT
			if not taken.has(candidate):
				index = candidate
				break
		taken.append(index)
		out[id] = index
	return out


## Colour index of player `id` among the players in `state` (0 when it is not there).
static func color_index(state: GameState, id: int) -> int:
	return color_indices(ids_in(state)).get(id, 0)


## The ids of the players in `state`.
static func ids_in(state: GameState) -> Array[int]:
	var ids: Array[int] = []
	if state != null:
		ids.assign(state.players.keys())
	return ids


static func sheet(index: int) -> StringName:
	return SHEETS[posmod(index, COLOR_COUNT)]


static func marker(index: int) -> StringName:
	return MARKERS[posmod(index, COLOR_COUNT)]

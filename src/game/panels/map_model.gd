class_name MapModel
extends RefCounted
## Pure helpers behind the world map panel (task 19a, SPEC 4.11, 4.14: M). Static and
## node-free: reads the generated WorldMap and the player's state, never changes it.
##
## ground_image(): the terrain of the generated island, a texel per tile, and color_image(): the
## art palette's colour of each terrain (TERRAIN_COLORS), both for map_ground.gdshader. Once per
## map. The dragon's arena gets a natural outline (ArenaShore). Woods and hills: MapGlyphs.
##
## markers(), in draw order (the player on top):
## - each boss lair, once the player has reached it: a reach quest objective for it is
##   done (its quest completed, or its progress at 1) or its boss is already defeated.
##   (Deliberately not while the "find the lair" quest is only active: finding it is
##   the quest; the Hermit's directions point the way.)
## - every found NPC (PlayerState.found_npcs): the wandering trader at its feet while
##   it is on the map (never otherwise), then the dwelling NPCs at the centre of their
##   dwellings;
## - home: the player's spawn point, "Bed" once it moved there by sleeping, else "Start";
## - co-op (task 27b): the other players in the world at their feet, as a dot in their tunic
##   colour (PlayerLook), by name;
## - the player at its feet, as an arrow in its facing direction;
## - SPEC 11.10 (MapExtras): the teleporters below everything; the player's horses,
##   companion and treasures over the homes; the places players point at (`board`) right
##   below the player.
## Marker tiles are map tiles; keys are UiAssets.map_marker() keys. The marker of something that
## moves also has its exact place in tiles, `at`; so does a place players point at.
##
## layout() places the markers. Those with `at` are always exactly there, whatever they cover: a
## marker that made room for them would hop around while they walk. The others stand still, so
## they make room for each other once: in reverse draw order (home, the dwelling NPCs, the
## lairs), one that would overlap one already placed (less than 1 px apart) moves one cell + 1 px
## aside, to the first free spot of NUDGES (right, left, down, up, then the diagonals), kept
## inside the map; with no free spot it stays (drawn under).

const KIND_PLAYER: StringName = &"player"
const KIND_FRIEND: StringName = &"friend"
const KIND_HOME: StringName = &"home"
const KIND_NPC: StringName = &"npc"
const KIND_LAIR: StringName = &"lair"
const LABEL_PLAYER: String = "You"
const LABEL_BED: String = "Bed"
const LABEL_START: String = "Start"
const LABEL_LAIR: String = "Troll lair"
## Lair id (also its marker key) -> label.
const LAIR_LABELS: Dictionary[StringName, String] = {
	WorldGen.LAIR_TROLL: LABEL_LAIR,
	WorldGen.LAIR_ICE_CAVE: "Ice cave",
	WorldGen.LAIR_DRAGON_NEST: "Dragon nest",
}

## Terrain id -> colour (SPEC 9.1, the colours the terrain tiles are filled with):
## WATER_DEEP, WATER (shallow), SAND, GRASS, FOREST, DIRT, ROCK (rocky ground), tilled
## soil DIRT_LO (dry) and UMBER (wet), snow (SPEC 10.2).
const TERRAIN_COLORS: Dictionary[int, Color] = {
	Terrain.WATER_DEEP: Color("1d58b8"),
	Terrain.WATER_SHALLOW: Color("2a82e0"),
	Terrain.SAND: Color("f7d98a"),
	Terrain.GRASS: Color("58b848"),
	Terrain.FOREST: Color("3d9a4a"),
	Terrain.DIRT: Color("d08848"),
	Terrain.ROCKY: Color("7d88a0"),
	Terrain.TILLED_DRY: Color("9a5a30"),
	Terrain.TILLED_WET: Color("5a2e1a"),
	Terrain.SNOW: Color("e4f0ff"),
	Terrain.ASH: Color("6a6069"),
	Terrain.BASALT: Color("4a4652"),
	Terrain.LAVA: Color("f0501e"),
}
## Terrain id -> colour of the lower edge of ground that lies higher than its neighbours.
const EDGE_COLORS: Dictionary[int, Color] = {
	Terrain.FOREST: Color("28703a"),
	Terrain.ROCKY: Color("5e6a86"),
	Terrain.SNOW: Color("b8d0f0"),
	Terrain.BASALT: Color("2c2a33"),
}
## How much darker other ground gets where it ends at the water.
const SHORE_SHADE: float = 0.22
## Width of color_image(): terrain ids the map can show.
const COLORS: int = 16
## Where layout() tries an overlapping marker, in cells (times cell + 1 px), in order.
const NUDGES: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
]


## The terrain of `map` as the map shows it, a texel per tile with its id in red.
static func ground_image(map: WorldMap) -> Image:
	return Image.create_from_data(map.width, map.height, false, Image.FORMAT_R8, ArenaShore.terrain_of(map))


## A texel per terrain id: its colour above, below it the colour of its lower edge, transparent
## when that is only for the shore.
static func color_image() -> Image:
	var out: Image = Image.create_empty(COLORS, 2, false, Image.FORMAT_RGBA8)
	for terrain: int in TERRAIN_COLORS:
		var color: Color = TERRAIN_COLORS[terrain]
		out.set_pixel(terrain, 0, color)
		out.set_pixel(terrain, 1, EDGE_COLORS.get(terrain, Color(color.darkened(SHORE_SHADE), 0.0)))
	return out


## [{kind: KIND_*, key: StringName (marker icon), tile: Vector2i, label: String, and `at`: Vector2 for what moves}] for
## `player_id`, in draw order (class comment); empty for an unknown player or no map.
static func markers(state: GameState, player_id: int, board: PingBoard = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var player: PlayerState = state.players.get(player_id, null)
	var map: WorldMap = state.world.map
	if player == null or map == null:
		return out
	out.append_array(MapExtras.teleporters(state))
	for lair_id: StringName in map.lairs:
		if lair_known(state, player, lair_id):
			out.append(_marker(KIND_LAIR, lair_id, rect_tile(map.lairs[lair_id]),
					LAIR_LABELS.get(lair_id, String(lair_id).capitalize())))
	var at_home: Array[Dictionary] = []
	for npc_id: StringName in ContentDB.npc_ids():
		if not player.found_npcs.has(npc_id):
			continue
		var def: NpcDef = ContentDB.npc(npc_id)
		var home: Rect2i = map.dwellings.get(def.home_dwelling, Rect2i()) if not def.is_visitor() else Rect2i()
		if home.has_area():
			at_home.append(_marker(KIND_NPC, npc_id, rect_tile(home), def.display_name))
			continue
		var entity: EntityState = Npcs.entity_of(state, npc_id)
		if entity != null:
			out.append(moving(KIND_NPC, npc_id, entity.position, def.display_name))
	out.append_array(at_home)
	out.append(_marker(KIND_HOME, &"home", feet_tile(player.spawn_point), home_label(state, player)))
	out.append_array(MapExtras.belongings(state, player))
	var colors: Dictionary[int, int] = PlayerLook.color_indices(PlayerLook.ids_in(state))
	var ids: Array[int] = PlayerLook.ids_in(state)
	ids.sort()
	for id: int in ids:
		if id != player_id:
			out.append(moving(KIND_FRIEND, PlayerLook.marker(colors[id]), state.players[id].position,
					PlayerNames.shown(state.players[id].name)))
	out.append_array(MapExtras.pings(state, board))
	out.append(moving(KIND_PLAYER, player_key(player.facing), player.position, LABEL_PLAYER))
	return out


## True when the player has reached lair `lair_id` (class comment).
static func lair_known(state: GameState, player: PlayerState, lair_id: StringName) -> bool:
	var boss: EnemyDef = LairBoss.boss_def(lair_id)
	if boss != null and state.world.is_boss_defeated(boss.id):
		return true
	for quest_id: StringName in ContentDB.quest_ids():
		var def: QuestDef = ContentDB.quest(quest_id)
		for i: int in def.objectives.size():
			var objective: Dictionary = def.objectives[i]
			if QuestDef.objective_type(objective) != QuestDef.OBJ_REACH \
					or QuestDef.objective_target(objective) != lair_id:
				continue
			if player.quests.completed.has(quest_id):
				return true
			var progress: PackedInt32Array = Quests.progress_of(player, quest_id)
			if i < progress.size() and progress[i] >= 1:
				return true
	return false


## "Bed" when the spawn point moved away from the map's spawn tile (slept in a bed),
## else "Start".
static func home_label(state: GameState, player: PlayerState) -> String:
	var map: WorldMap = state.world.map
	if map != null and feet_tile(player.spawn_point) != map.spawn_tile:
		return LABEL_BED
	return LABEL_START


## Marker key of the player arrow for `facing`.
static func player_key(facing: Vector2i) -> StringName:
	match facing:
		Vector2i.LEFT:
			return &"player_left"
		Vector2i.RIGHT:
			return &"player_right"
		Vector2i.UP:
			return &"player_up"
	return &"player_down"


## Legend rows for `marker_list`: [{key, label}], the player first, then the other players
## (one row each, also when two have the same name), home, the NPCs
## (in ContentDB order, whatever their draw order) and the lairs; one row per label. A
## marked place, the companion, the horse and the treasure stand below home, teleporters
## before the lairs.
static func legend(marker_list: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Dictionary[String, bool] = {}
	var npc_rank: Dictionary[StringName, int] = {}
	for npc_id: StringName in ContentDB.npc_ids():
		npc_rank[npc_id] = npc_rank.size()
	for kind: StringName in [KIND_PLAYER, KIND_FRIEND, KIND_HOME, MapExtras.KIND_PING, MapExtras.KIND_PET,
			MapExtras.KIND_HORSE, MapExtras.KIND_TREASURE, KIND_NPC, MapExtras.KIND_TELEPORTER, KIND_LAIR]:
		var rows: Array[Dictionary] = []
		for m: Dictionary in marker_list:
			if m["kind"] == kind:
				rows.append(m)
		if kind == KIND_NPC:
			rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return npc_rank.get(a["key"], npc_rank.size()) < npc_rank.get(b["key"], npc_rank.size()))
		for m: Dictionary in rows:
			var label: String = m["label"]
			if kind != KIND_FRIEND:
				if seen.has(label):
					continue
				seen[label] = true
			var entry: Dictionary = {"key": m["key"], "label": label}
			if m.has("color"):
				entry["color"] = m["color"]
			out.append(entry)
	return out


## Tile under the feet centre of a body at `position`.
static func feet_tile(position: Vector2) -> Vector2i:
	return WorldMap.world_to_tile(Interaction.feet_center(position))


## Centre tile of a footprint.
static func rect_tile(rect: Rect2i) -> Vector2i:
	return rect.position + rect.size / 2


## Where `marker` belongs, in tiles.
static func place_of(marker: Dictionary) -> Vector2:
	return marker["at"] if marker.has("at") else Vector2(marker["tile"] as Vector2i) + Vector2(0.5, 0.5)


## The marker of a body that stands at `position`.
static func moving(kind: StringName, key: StringName, position: Vector2, label: String) -> Dictionary:
	var out: Dictionary = _marker(kind, key, feet_tile(position), label)
	out["at"] = Interaction.feet_center(position) / float(WorldMap.TILE_SIZE)
	return out


## Top-left pixel of a `cell` px marker centred on the map pixel `middle` of a map of `map_size`
## px, kept inside the map.
static func marker_position(middle: Vector2i, cell: int, map_size: Vector2i) -> Vector2i:
	return _clamp_marker(middle - Vector2i.ONE * floori(cell / 2.0), cell, map_size)


## Top-left map pixel of each marker of `marker_list` (same order), `cell` px markers on a map of
## `map_size` px with `zoom` px per tile (class comment).
static func layout(marker_list: Array[Dictionary], cell: int, zoom: int, map_size: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.resize(marker_list.size())
	var placed: Array[Rect2i] = []
	for i: int in range(marker_list.size() - 1, -1, -1):
		var base: Vector2i = marker_position(Vector2i((place_of(marker_list[i]) * zoom).floor()), cell, map_size)
		out[i] = base
		if marker_list[i].has("at"):
			continue
		if _overlaps(Rect2i(base, Vector2i(cell, cell)), placed):
			for nudge: Vector2i in NUDGES:
				var moved: Vector2i = _clamp_marker(base + nudge * (cell + 1), cell, map_size)
				if not _overlaps(Rect2i(moved, Vector2i(cell, cell)), placed):
					out[i] = moved
					break
		placed.append(Rect2i(out[i], Vector2i(cell, cell)))
	return out


## True when `rect` overlaps one of `placed` or comes closer than 1 px to it.
static func _overlaps(rect: Rect2i, placed: Array[Rect2i]) -> bool:
	for other: Rect2i in placed:
		if rect.grow(1).intersects(other):
			return true
	return false


static func _clamp_marker(top_left: Vector2i, cell: int, map_size: Vector2i) -> Vector2i:
	return Vector2i(clampi(top_left.x, 0, maxi(map_size.x - cell, 0)), clampi(top_left.y, 0, maxi(map_size.y - cell, 0)))


static func _marker(kind: StringName, key: StringName, tile: Vector2i, label: String) -> Dictionary:
	return {"kind": kind, "key": key, "tile": tile, "label": label}

class_name MapExtras
extends RefCounted
## What the map screen marks besides people, homes and lairs (SPEC 11.10): the X of every
## treasure map the player carries, its own companion and horses, the teleporters, and the
## places players point at (PingBoard). Static and pure; MapModel puts them together.

const KIND_TREASURE: StringName = &"treasure"
const KIND_PET: StringName = &"pet"
const KIND_HORSE: StringName = &"horse"
const KIND_TELEPORTER: StringName = &"teleporter"
const KIND_PING: StringName = &"ping"
const LABEL_TREASURE: String = "Treasure"
const LABEL_TELEPORTER: String = "Teleporter"
const LABEL_PING: String = "Marked place"
const OWN_FORMAT: String = "Your %s"


static func teleporters(state: GameState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for tile: Vector2i in state.world.working_structures(StructureDef.WORK_TELEPORTER):
		out.append(_marker(KIND_TELEPORTER, &"teleporter", tile, LABEL_TELEPORTER))
	return out


## The horses, the companion and the treasures of `player`.
static func belongings(state: GameState, player: PlayerState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pets: Array[Dictionary] = []
	for animal: EntityState in Animals.all(state):
		var def: AnimalDef = Animals.def_of(animal)
		if def == null or Animals.owner_of(animal) != player.id or not Animals.is_tamed(animal):
			continue
		if def.companion:
			pets.append(MapModel.moving(KIND_PET, &"pet", animal.position, OWN_FORMAT % def.display_name.to_lower()))
		elif def.rideable:
			out.append(MapModel.moving(KIND_HORSE, &"horse", animal.position, OWN_FORMAT % def.display_name.to_lower()))
	out.append_array(pets)
	for tile: Vector2i in Treasure.marks(player):
		out.append(_marker(KIND_TREASURE, &"treasure", tile, LABEL_TREASURE))
	return out


## The markers of `board`, each with the `color` index of its player.
static func pings(state: GameState, board: PingBoard) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if board == null:
		return out
	for ping: Dictionary in board.pings:
		var marker: Dictionary = _marker(KIND_PING, PingArt.KEY, ping["tile"], LABEL_PING)
		marker["at"] = Vector2(ping["tile"] as Vector2i) + Vector2(0.5, 0.5)
		marker["color"] = PlayerLook.color_index(state, ping["player_id"])
		out.append(marker)
	return out


static func _marker(kind: StringName, key: StringName, tile: Vector2i, label: String) -> Dictionary:
	return {"kind": kind, "key": key, "tile": tile, "label": label}

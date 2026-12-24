class_name QuestDef
extends Resource
## One quest (SPEC 4.11, 6). Instances are data: data/quests/<id>.tres, loaded and
## validated by ContentDB. Rules live in Quests and QuestSystem.
##
## `objectives` is a list of {"type": StringName, "target": StringName, "count": int,
## plus for reach: "tile": Vector2i (when target is empty) and "radius": int}:
##   gather  target item: items of that kind gained by gathering or harvesting
##           (items_gained with source "gather"/"harvest"; not crafting, trading,
##           pickups or rewards) while the quest is active
##   kill    target enemy def: kills of that kind by the player (a lair boss that is
##           already dead counts as killed)
##   build   target structure: structures of that kind the player places
##   deliver target item: held in the inventory (progress follows the inventory);
##           taken away when the quest is turned in
##   reach   target dwelling or lair id (REACH_PLACES), or "tile": the player comes
##           within "radius" tiles (default REACH_RADIUS_TILES) of it; count 1
##   catch   target item: fish of that kind the player catches (`fish_caught`)
##   cook    target item: items of that kind the player makes at a crafting station
##   tame    target animal: animals of that kind the player tames (`animal_tamed`)

const OBJ_GATHER: StringName = &"gather"
const OBJ_KILL: StringName = &"kill"
const OBJ_BUILD: StringName = &"build"
const OBJ_DELIVER: StringName = &"deliver"
const OBJ_REACH: StringName = &"reach"
const OBJ_CATCH: StringName = &"catch"
const OBJ_COOK: StringName = &"cook"
const OBJ_TAME: StringName = &"tame"
const OBJECTIVE_TYPES: Array[StringName] = [OBJ_GATHER, OBJ_KILL, OBJ_BUILD, OBJ_DELIVER, OBJ_REACH,
		OBJ_CATCH, OBJ_COOK, OBJ_TAME]
## Reach targets besides a tile: WorldGen.DWELLING_NPCS and WorldGen.LAIR_IDS. "lair" is
## the troll's.
const REACH_LAIR: StringName = &"lair"
const REACH_ICE_CAVE: StringName = &"ice_cave"
const REACH_DRAGON_NEST: StringName = &"dragon_nest"
const REACH_PLACES: Array[StringName] = [&"hermit", &"smith", &"farmer", &"ranger", REACH_LAIR, REACH_ICE_CAVE,
		&"alchemist", &"fisher", REACH_DRAGON_NEST]
const REACH_RADIUS_TILES: int = 3

## Unique id; also the file name (data/quests/<id>.tres).
@export var id: StringName = &""
## NpcDef id of the NPC that offers it and takes it back.
@export var giver: StringName = &""
@export var title: String = ""
@export var description: String = ""
## Quest ids that must be done before this one is offered.
@export var prerequisites: Array[StringName] = []
@export var objectives: Array[Dictionary] = []
@export var reward_xp: int = 0
## Item id -> count given on turn-in (overflow lands on the ground).
@export var reward_items: Dictionary[StringName, int] = {}
## Recipe ids unlocked for the player on turn-in.
@export var reward_recipes: Array[StringName] = []
## Node ids in the giver's dialogue: the offer, the "how is it going" answer and the
## thanks after the turn-in (for the quest log and content checks).
@export var offer_node: StringName = &""
@export var progress_node: StringName = &""
@export var complete_node: StringName = &""


static func objective_type(objective: Dictionary) -> StringName:
	return SerialUtil.to_string_name(objective.get("type"))


static func objective_target(objective: Dictionary) -> StringName:
	return SerialUtil.to_string_name(objective.get("target"))


## Count needed (reach: always 1).
static func objective_count(objective: Dictionary) -> int:
	if objective_type(objective) == OBJ_REACH:
		return 1
	return maxi(SerialUtil.to_int(objective.get("count"), 1), 1)


static func objective_tile(objective: Dictionary) -> Vector2i:
	var value: Variant = objective.get("tile")
	return value if value is Vector2i else Vector2i.ZERO


static func objective_radius(objective: Dictionary) -> int:
	return maxi(SerialUtil.to_int(objective.get("radius"), REACH_RADIUS_TILES), 0)


## Problems with the values of `o`, objective `index` of a quest or job.
static func check_objective(o: Dictionary, index: int) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var type: StringName = objective_type(o)
	if not OBJECTIVE_TYPES.has(type):
		out.append("objective %d: unknown type \"%s\"" % [index, type])
	elif type == OBJ_REACH:
		var target: StringName = objective_target(o)
		if target.is_empty() and not o.get("tile") is Vector2i:
			out.append("objective %d: reach needs a target place or a tile" % index)
		elif not target.is_empty() and not REACH_PLACES.has(target):
			out.append("objective %d: unknown reach place \"%s\"" % [index, target])
	else:
		if objective_target(o).is_empty():
			out.append("objective %d: target is empty" % index)
		if SerialUtil.to_int(o.get("count"), 0) < 1:
			out.append("objective %d: count < 1" % index)
	return out


## Problems with this definition's values (empty when valid). Giver, prerequisite,
## target, reward and node ids are checked by ContentDB.
func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if id.is_empty():
		out.append("id is empty")
	if giver.is_empty():
		out.append("giver is empty")
	if title.is_empty():
		out.append("title is empty")
	if description.is_empty():
		out.append("description is empty")
	if prerequisites.has(id):
		out.append("lists itself as a prerequisite")
	if objectives.is_empty():
		out.append("no objectives")
	for i: int in objectives.size():
		out.append_array(check_objective(objectives[i], i))
	if reward_xp < 0:
		out.append("reward_xp %d < 0" % reward_xp)
	for item_id: StringName in reward_items:
		if reward_items[item_id] < 1:
			out.append("reward item \"%s\" count < 1" % item_id)
	for key: String in ["offer_node", "progress_node", "complete_node"]:
		if StringName(get(key)).is_empty():
			out.append("%s is empty" % key)
	return out

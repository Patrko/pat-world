class_name JobDef
extends Resource
## One small daily job of an NPC (SPEC 11.8). Instances are data: data/jobs/<id>.tres,
## loaded and validated by ContentDB. Rules live in Jobs.

## Unique id; also the file name (data/jobs/<id>.tres).
@export var id: StringName = &""
## NpcDef id of the NPC that offers it.
@export var giver: StringName = &""
@export var title: String = ""
## What the NPC says when it offers the job, when asked about it, and as its thanks.
@export var text: String = ""
@export var progress_text: String = ""
@export var done_text: String = ""
## What to do, in the format of a QuestDef objective; every type but reach.
@export var objective: Dictionary = {}
@export var reward_coins: int = 0
@export var reward_xp: int = 0
## Item id -> count (overflow lands on the ground).
@export var reward_items: Dictionary[StringName, int] = {}
## Friendship points.
@export var friendship: int = 6
## Only offered in worlds whose map has this place (QuestDef.REACH_PLACES); &"" = always.
@export var place: StringName = &""


## Problems with this definition's values (empty when valid). Ids are checked by ContentDB.
func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for key: String in ["id", "giver", "title", "text", "progress_text", "done_text"]:
		if str(get(key)).is_empty():
			out.append("%s is empty" % key)
	out.append_array(QuestDef.check_objective(objective, 0))
	if QuestDef.objective_type(objective) == QuestDef.OBJ_REACH:
		out.append("a job cannot be a reach objective")
	if reward_coins < 1:
		out.append("reward_coins %d < 1" % reward_coins)
	if reward_xp < 0:
		out.append("reward_xp %d < 0" % reward_xp)
	if friendship < 0 or friendship > Friendship.POINTS_PER_HEART:
		out.append("friendship %d outside 0..%d" % [friendship, Friendship.POINTS_PER_HEART])
	for item_id: StringName in reward_items:
		if reward_items[item_id] < 1:
			out.append("reward item \"%s\" count < 1" % item_id)
	if not place.is_empty() and not QuestDef.REACH_PLACES.has(place):
		out.append("unknown place \"%s\"" % place)
	return out

class_name BarkDef
extends Resource
## The short remarks of one NPC (SPEC 11.8). Instances are data: data/barks/<npc>.tres,
## loaded and validated by ContentDB. Rules live in Barks.
##
## `lines` is a list of {"id": StringName (unique in this list), "text": String,
## "conditions": [condition, ...] (DialogueDef format; optional: always fits)}.

## Longest text: it has to fit a small bubble.
const MAX_TEXT_LENGTH: int = 72

## NpcDef id of the NPC that says them; also the file name.
@export var id: StringName = &""
@export var lines: Array[Dictionary] = []


static func line_id(line: Dictionary) -> StringName:
	return SerialUtil.to_string_name(line.get("id"))


## The line with id `bark_id`, or an empty Dictionary.
func line(bark_id: StringName) -> Dictionary:
	for entry: Dictionary in lines:
		if line_id(entry) == bark_id:
			return entry
	return {}


## Ids the conditions name, like DialogueDef.references().
func references() -> Dictionary:
	var entries: Array[Dictionary] = []
	for entry: Dictionary in lines:
		entries.append_array(DialogueDef.conditions_of(entry))
	return DialogueDef.collect_references(entries)


## Problems with this definition's values (empty when valid). The ids the conditions name
## are checked by ContentDB.
func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if id.is_empty():
		out.append("id is empty")
	if lines.is_empty():
		out.append("no lines")
	var seen: Dictionary[StringName, bool] = {}
	for i: int in lines.size():
		var where: String = "line \"%s\"" % line_id(lines[i])
		if line_id(lines[i]).is_empty():
			out.append("line %d: id is empty" % i)
		elif seen.has(line_id(lines[i])):
			out.append("%s: duplicate id" % where)
		seen[line_id(lines[i])] = true
		var text: String = DialogueDef.text_of(lines[i])
		if text.is_empty() or text.length() > MAX_TEXT_LENGTH:
			out.append("%s: text is empty or longer than %d" % [where, MAX_TEXT_LENGTH])
		for cond: Dictionary in DialogueDef.conditions_of(lines[i]):
			out.append_array(DialogueDef.check_condition(cond, where))
	return out

class_name ArtWarmup
extends Node
## Loads the pictures of every creature and every effect in the first seconds of a game, a
## little in each frame, so the first forest troll or the first explosion does not stop the
## picture for a moment. Everything goes into the caches that AnimatedCharacter and FxSheet
## have anyway. Frees itself when all is loaded.

## At most this long per frame, but always one picture.
const BUDGET_USEC: int = 2000

var _sheets: Array[StringName] = sheet_ids()
var _effects: Array[StringName] = FxSheet.table_ids()


func _process(_delta: float) -> void:
	var start: int = Time.get_ticks_usec()
	while load_next():
		if Time.get_ticks_usec() - start >= BUDGET_USEC:
			return
	queue_free()


## Loads one picture that is still to come. False when there is none left.
func load_next() -> bool:
	if not _sheets.is_empty():
		AnimatedCharacter.load_sheet(_sheets.pop_back())
		return true
	if not _effects.is_empty():
		FxSheet.of(_effects.pop_back())
		return true
	return false


## Every sheet in the folder of the characters: a picture with its description.
static func sheet_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for file: String in ResourceLoader.list_directory(AnimatedCharacter.CHARS_DIR):
		if file.get_extension() == "json":
			out.append(StringName(file.get_basename()))
	return out

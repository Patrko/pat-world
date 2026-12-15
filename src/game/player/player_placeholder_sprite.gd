class_name PlayerPlaceholderSprite
extends Sprite2D
## Temporary player visual (task 6b): frame 0 of the facing row of the player sheet,
## drawn so the feet (the sidecar's anchor) stand on the node origin. Task 8b replaces
## this node with the animation component; nothing else depends on it.
##
## Anchor convention (same as WorldView's resource nodes): the anchor pixel row is the
## last row above the ground point, so the sprite's offset is -(anchor + (0, 1)).

const SHEET_PNG: String = "res://assets/placeholder/chars/player.png"
const SHEET_JSON: String = "res://assets/placeholder/chars/player.json"
const FAINTED_ALPHA: float = 0.5
const _ROW_DIRECTIONS: Dictionary[String, Vector2i] = {
	"down": Vector2i.DOWN,
	"left": Vector2i.LEFT,
	"right": Vector2i.RIGHT,
	"up": Vector2i.UP,
}

var _cell: Vector2i = Vector2i(16, 24)
## Facing -> sheet row.
var _rows: Dictionary[Vector2i, int] = {Vector2i.DOWN: 0, Vector2i.LEFT: 1, Vector2i.RIGHT: 2, Vector2i.UP: 3}
var _facing: Vector2i = Vector2i.ZERO


func _init() -> void:
	centered = false
	region_enabled = true
	texture = load(SHEET_PNG) as Texture2D
	var anchor: Vector2i = Vector2i(8, 23)
	var json: JSON = load(SHEET_JSON) as JSON
	if json == null or not json.data is Dictionary:
		push_error("PlayerPlaceholderSprite: cannot read %s" % SHEET_JSON)
	else:
		var data: Dictionary = json.data
		var cell: Array = data.get("cell", [])
		if cell.size() == 2:
			_cell = Vector2i(int(cell[0]), int(cell[1]))
		var anchor_data: Array = data.get("anchor", [])
		if anchor_data.size() == 2:
			anchor = Vector2i(int(anchor_data[0]), int(anchor_data[1]))
		var rows: Array = data.get("rows", [])
		for i: int in rows.size():
			var row_name: String = str(rows[i])
			if _ROW_DIRECTIONS.has(row_name):
				_rows[_ROW_DIRECTIONS[row_name]] = i
	offset = Vector2(-anchor.x, -anchor.y - 1)
	set_facing(Vector2i.DOWN)


## Shows the row for `facing` (Vector2i.UP / DOWN / LEFT / RIGHT).
func set_facing(facing: Vector2i) -> void:
	if facing == _facing or not _rows.has(facing):
		return
	_facing = facing
	region_rect = Rect2(0, _rows[facing] * _cell.y, _cell.x, _cell.y)


func set_fainted(fainted: bool) -> void:
	modulate.a = FAINTED_ALPHA if fainted else 1.0

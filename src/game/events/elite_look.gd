class_name EliteLook
extends Node2D
## What marks one elite enemy (SPEC 11.7): the moving ring of its power behind the body, the
## tinted (for a giant bigger) sprite and its name over the health bar. A child of the
## EnemyView, so it goes with it. View only.

## Pixels between the name's foot and the health bar.
const NAME_GAP: float = 2.0
const NAME_ROOM: float = 10.0

static var _unshaded: CanvasItemMaterial = null

var power: StringName = &""
var view: EnemyView = null
var tag: NameTag = null
## The place of the name where it belongs, seen from the feet (NameLayout moves it).
var name_box: Rect2 = Rect2()
var _sheet: FxSheet = null
var _sprite: Sprite2D = null
var _time: float = 0.0


## Dresses `p_view`, which shows `entity`.
func setup(p_view: EnemyView, entity: EntityState) -> void:
	name = "EliteLook"
	view = p_view
	power = Elites.power_of(entity)
	var body: AnimatedCharacter = view.visual
	body.set_body_scale(EliteLooks.drawn_scale(power))
	body.set_look(EliteLooks.material(power, body.cell_size()))
	view.shadow.set_size(DropShadow.enemy_size(entity.radius, Enemies.is_flying(entity)))
	view.hp_bar.set_values(entity.hp, Enemies.max_hp(entity), view.was_hit, body.art_height())
	_sheet = FxSheet.of(EliteLooks.ring(power, float(body.art_rect().size.x)))
	_sprite = Sprite2D.new()
	_sprite.name = "Ring"
	_sheet.apply_to(_sprite)
	if _unshaded == null:
		_unshaded = CanvasItemMaterial.new()
		_unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_sprite.material = _unshaded
	add_child(_sprite)
	# Each has its own beat.
	_time = float(entity.id % 7) * 0.13
	view.add_child(self)
	view.move_child(self, body.get_index())
	tag = NameTag.new(Elites.title(entity), EliteLooks.name_color(power))
	tag.position = Vector2(0, EnemyHpBar.offset_for(body.art_height()).y - NAME_GAP)
	view.add_child(tag)
	name_box = Rect2(tag.position + tag.box.position, tag.box.size)
	view.name_room = NAME_ROOM


## Shows the name with its box's top-left corner at `corner` (world).
func show_name(corner: Vector2) -> void:
	tag.visible = true
	tag.position = corner - view.position - tag.box.position


## The ring shines in the dark: `color` instead of the night tint.
func set_shine(color: Color) -> void:
	modulate = color


func _process(delta: float) -> void:
	_time += delta
	if view.is_dying():
		visible = false
		tag.visible = false
		return
	var frame: int = _sheet.frame_at(_time)
	if _sprite.frame != frame:
		_sprite.frame = frame

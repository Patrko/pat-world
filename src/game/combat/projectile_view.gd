class_name ProjectileView
extends InterpolatedBody
## One projectile entity (arrow, goblin spear): its fx strip (assets/placeholder/fx/
## <def_id>.png, 8 direction frames, frame i = i * 45 degrees clockwise from east) on
## the frame nearest its flight direction (pixel art is never rotated freely), drawn
## LIFT_PX above its true position (it flies at about waist height of the 16 px
## sprites; hits are tested at the true position). Motion: InterpolatedBody between the
## ticks. A projectile fired this tick slides from where it was fired (position -
## velocity) over the first tick. finish() lets it reach its last position (hit, wall,
## range), then it frees itself. ProjectilesView manages it. View only.

const FALLBACK_FX: StringName = &"arrow"
const DIRECTIONS: int = 8
## Drawn this many px above the true position.
const LIFT_PX: int = 5

var entity_id: int = 0
var sprite: Sprite2D = null
## The look of a bomb, boomerang, staff shot, bolt or star; null = an arrow or ball.
var look: ThrownLook = null
var _end_tick: int = -1


func _init() -> void:
	name = "Projectile"
	sprite = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.centered = true
	sprite.offset = Vector2(0, -LIFT_PX)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(sprite)


## Frame (0..frames-1) of a strip whose frame i points i * 360/frames degrees clockwise
## from east, nearest to `velocity` (screen y down); 0 for zero velocity.
static func direction_frame(velocity: Vector2, frames: int = DIRECTIONS) -> int:
	if velocity == Vector2.ZERO or not velocity.is_finite() or frames <= 0:
		return 0
	return posmod(roundi(velocity.angle() / (TAU / float(frames))), frames)


## Shows `entity` at tick `tick`; `fired_now` = it was fired in this tick (slides in
## from its start point).
func setup(entity: EntityState, tick: int, fired_now: bool) -> void:
	entity_id = entity.id
	name = "Projectile%d" % entity.id
	if look != null:
		_place_first(entity, tick, fired_now)
		return
	var id: StringName = entity.def_id
	if not ResourceLoader.exists("%s%s.png" % [FxStrip.FX_DIR, id]) and UiAssets.has_item_icon(id):
		# A cannon ball: round, so its icon will do for every direction.
		sprite.texture = UiAssets.item_icon(id)
		sprite.hframes = 1
		_place_first(entity, tick, fired_now)
		return
	if FxStrip.texture_of(id) == null:
		id = FALLBACK_FX
	sprite.texture = FxStrip.texture_of(id)
	sprite.hframes = maxi(FxStrip.frame_count(id), 1)
	sprite.frame = direction_frame(entity.velocity, sprite.hframes)
	_place_first(entity, tick, fired_now)


func _place_first(entity: EntityState, tick: int, fired_now: bool) -> void:
	if fired_now:
		snap(entity.position - entity.velocity)
	push_position(entity.position, tick)


func push_state(entity: EntityState, tick: int) -> void:
	push_position(entity.position, tick)
	if look != null:
		look.push(entity)
		return
	sprite.frame = direction_frame(entity.velocity, sprite.hframes)


## The projectile ended at `at` in tick `tick`: it flies there, then disappears.
func finish(at: Vector2, tick: int) -> void:
	push_position(at, tick)
	_end_tick = tick


func is_finished() -> bool:
	return _end_tick >= 0


func _process(delta: float) -> void:
	super(delta)
	if _end_tick >= 0 and render_tick() >= float(_end_tick):
		queue_free()

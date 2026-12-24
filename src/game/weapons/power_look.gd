class_name PowerLook
extends Node2D
## What potions, skills and the new weapons change on a player's body: PlayerView has one and
## calls update() every frame. Reads the state, so it is right after loading or a resync and
## the same for every player of a co-op world:
## - giant (Buffs.tramples): the sprite and shadow at exactly 2x around the feet; growing and
##   shrinking bounces through SIZES (not on a horse: a rider keeps his size);
## - invisible: only a pale outline (power_look.gdshader), nearly no shadow;
## - strength: glowing hands; fire-proof: a band of fire light runs up the body;
## - a sure critical hit (shadow step): violet outline and a glint until it is used;
## - whirlwind: the body turns through its four sides inside a ring of blades;
## - the hook's pull: the body stretched along the way, in whole pixels;
## - the weapon in the hand for a moment while it is used (the sheets have no weapons), and the
##   star sword's hits so far (combo_hits) as small stars at the blade.
## View only.

const SHADER: Shader = preload("res://src/game/weapons/power_look.gdshader")
const GIANT_SCALE: float = 2.0
const GROW_SIZES: Array[float] = [1.25, 1.75, 2.375, 1.875, 2.125, 2.0]
const SHRINK_SIZES: Array[float] = [1.625, 1.25, 0.875, 1.0]
const SIZE_SECONDS: float = 0.055
## Whole-pixel stretch of the 16x24 cell along a pull: sideways 20x22, upright 14x28.
const STRETCH_SIDE: Vector2 = Vector2(20.0 / 16.0, 22.0 / 24.0)
const STRETCH_UP: Vector2 = Vector2(14.0 / 16.0, 28.0 / 24.0)
const HIDDEN_SHADOW: float = 0.3
const WHIRL_FACINGS: Array[Vector2i] = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT]
const WHIRL_TURN_SECONDS: float = 0.06
const WEAPON_SECONDS: float = 0.24
const COMBO_SECONDS: float = 1.4
const SHIMMER_SECONDS: float = 1.7
## The state only changes with its ticks: how often the buffs are read again.
const READ_SECONDS: float = 0.05
const CRIT_COLOR: Color = Color("a050ff") # STAR
const HAND_CORE: Color = Color("fff2be")
const HAND_RIM: Color = Color("ff4d4d") # RED
const HAND_WARM: Color = Color("ff8a1f") # ORANGE
## Middle of the hands per facing, px from the feet at 1x.
const HANDS: Dictionary[Vector2i, Array] = {
	Vector2i.DOWN: [Vector2(-7, -6), Vector2(6, -6)], Vector2i.UP: [Vector2(-7, -6), Vector2(6, -6)],
	Vector2i.LEFT: [Vector2(-1, -5)], Vector2i.RIGHT: [Vector2(0, -5)],
}
## Weapon pictures that point up instead of up and right.
const UPRIGHT: Array[StringName] = [ItemDef.STYLE_BOLT]
## Thrown from the hand: nothing is left in it.
const EMPTY_HANDED: Array[StringName] = [&"", ItemDef.STYLE_BOMB, ItemDef.STYLE_BOOMERANG, ItemDef.STYLE_GRAPPLE]

var view: PlayerView = null
var is_giant: bool = false
var is_hidden_look: bool = false
var is_strong: bool = false
var is_fire_proof: bool = false
var is_fast: bool = false
var is_whirling: bool = false
var has_sure_crit: bool = false
var combo: int = 0
## Feet put down so far (PlayerView counts; WeaponFx makes the heavy ones of a giant).
var steps: int = 0

var _material: ShaderMaterial = null
var _weapon: Sprite2D = null
var _blade: Sprite2D = null
var _known: bool = false
var _buff_ids: Array = []
var _read_left: float = 0.0
var _tramples: bool = false
var _hits_harder: bool = false
## What the shader has now: [hidden, row of the shimmer, strength of the violet edge].
var _shown: Array = []
var _size_time: float = 99.0
var _time: float = 0.0
var _whirl_time: float = 0.0
var _weapon_left: float = 0.0
var _weapon_turn: int = 0
var _is_slam: bool = false
var _combo_left: float = 0.0
var _aim: Vector2 = Vector2.RIGHT
var _pull_left: float = 0.0
var _pull_scale: Vector2 = Vector2.ONE
var _drew: bool = false
var _drawn: Array = []


func _init(p_view: PlayerView) -> void:
	name = "PowerLook"
	view = p_view
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var light: CanvasItemMaterial = CanvasItemMaterial.new()
	light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = light
	_weapon = Sprite2D.new()
	_weapon.name = "Weapon"
	_weapon.visible = false
	_weapon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## Puts the parts into the view; call when the view's own children are there.
func attach() -> void:
	view.add_child(_weapon)
	view.add_child(self)


## How big the body is drawn now (1 or GIANT_SCALE, in between while it changes).
func size_now() -> float:
	var sizes: Array[float] = GROW_SIZES if is_giant else SHRINK_SIZES
	return sizes[clampi(int(_size_time / SIZE_SECONDS), 0, sizes.size() - 1)]


## One frame with the player's state (null = none).
func update(delta: float, player: PlayerState) -> void:
	_time += delta
	_size_time += delta
	_read_left -= delta
	if _read_left <= 0.0 or player == null or player.buffs.size() != _buff_ids.size():
		_read_left = READ_SECONDS
		_read_buffs(player)
	var giant: bool = _tramples and not view.ride.is_riding()
	if giant != is_giant or not _known:
		is_giant = giant
		_size_time = 0.0 if _known else 99.0
	_known = player != null
	is_strong = _hits_harder and not is_giant
	has_sure_crit = player != null and player.sure_crit_ticks > 0
	_update_combo(delta, player.combo_hits if player != null else 0)
	_update_body(delta)
	_update_whirl(delta, player != null and not player.fainted and SkillSystem.is_whirling(player))
	_update_weapon(delta)
	var draws: bool = is_strong or has_sure_crit or _combo_left > 0.0
	if not draws and not _drew:
		return
	_drew = draws
	# The combo and the glint show over a big enemy too; the glowing hands do not.
	z_index = 1 if (_combo_left > 0.0 or has_sure_crit) and not is_strong else 0
	# Drawn again only when a picture of it changes.
	var now: Array = [draws, int(_time * 7.0) % 4 if is_strong else -1, int(_time * 10.0) % 8 if has_sure_crit else -1,
			combo if _combo_left > 0.0 else -1, _combo_left > COMBO_SECONDS - 0.15, view.visual.get_facing(), _aim, is_whirling, is_giant,
			is_hidden_look]
	if now != _drawn:
		_drawn = now
		queue_redraw()


## Which effects show depends only on which buffs there are: looked up when those change.
func _read_buffs(player: PlayerState) -> void:
	var ids: Array = player.buffs.keys() if player != null else []
	if ids == _buff_ids:
		return
	_buff_ids = ids
	var any: bool = not ids.is_empty()
	_tramples = any and Buffs.tramples(player)
	_hits_harder = any and Buffs.damage_factor(player) > 1.0
	is_hidden_look = any and Stealth.is_invisible(player)
	is_fire_proof = any and Buffs.is_fire_proof(player)
	is_fast = any and Buffs.speed_factor(player) > 1.0


## The player attacks with `item` along `aim`.
func show_weapon(item: ItemDef, aim: Vector2) -> void:
	if aim != Vector2.ZERO:
		_aim = aim.normalized()
	if item == null or EMPTY_HANDED.has(item.attack_style):
		_weapon_left = 0.0
		return
	_weapon.texture = UiAssets.item_icon(item.icon)
	_weapon_left = WEAPON_SECONDS
	_is_slam = item.attack_style == ItemDef.STYLE_SLAM
	_weapon_turn = turn_for(_aim, UPRIGHT.has(item.attack_style))
	if _is_slam:
		_weapon_turn = 2 if _aim.x < 0.0 else 1


## Quarter turns (clockwise) of a weapon picture that points up and right (`upright`: up), so
## that it points about along `aim`.
static func turn_for(aim: Vector2, upright: bool) -> int:
	if upright:
		return posmod(roundi((aim.angle() + PI * 0.5) / (PI * 0.5)), 4)
	if aim.y <= 0.1:
		return 0 if aim.x >= 0.0 else 3
	return 1 if aim.x >= 0.0 else 2


## The hook pulls the body along `way` for `seconds`.
func pull(way: Vector2, seconds: float) -> void:
	_pull_left = seconds
	_pull_scale = STRETCH_SIDE if absf(way.x) >= absf(way.y) else STRETCH_UP


## Tip of the weapon in the hand, px from the feet.
func blade_tip() -> Vector2:
	return (Vector2(0, -8) + _aim * 15.0) * size_now()


func _update_body(delta: float) -> void:
	var now: float = size_now()
	_pull_left -= delta
	var stretch: Vector2 = _pull_scale if _pull_left > 0.0 else Vector2.ONE
	view.visual.scale = stretch * now
	if not view.ride.is_riding():
		view.shadow.scale = Vector2.ONE * now
	else:
		view.shadow.scale = Vector2.ONE
	var needs_shader: bool = is_hidden_look or is_fire_proof or has_sure_crit
	if not needs_shader:
		view.visual.set_look(null)
		return
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	var row: float = -1.0
	if is_fire_proof:
		row = 34.0 - floorf(fmod(_time, SHIMMER_SECONDS) / SHIMMER_SECONDS * 60.0)
	var pulse: float = 0.6 + 0.3 * float(int(_time * 6.0) % 2)
	if AccessOptions.reduce_flashing:
		pulse = 0.7
	var shown: Array = [1.0 if is_hidden_look else 0.0, row, pulse if has_sure_crit else 0.0]
	if shown != _shown:
		_shown = shown
		_material.set_shader_parameter(&"hidden", shown[0])
		_material.set_shader_parameter(&"shimmer_row", shown[1])
		_material.set_shader_parameter(&"edge_glow", Color(CRIT_COLOR, shown[2] as float))
	view.visual.set_look(_material)
	if is_hidden_look:
		view.shadow.follow_alpha(view.visual.modulate.a * HIDDEN_SHADOW)


func _update_combo(delta: float, hits: int) -> void:
	_combo_left -= delta
	if hits != combo:
		_combo_left = COMBO_SECONDS if hits > 0 else 0.0
		combo = hits


func _update_whirl(delta: float, whirling: bool) -> void:
	if whirling and _blade == null:
		_make_blade()
	is_whirling = whirling
	if _blade != null:
		_blade.visible = whirling
	if not whirling:
		_whirl_time = 0.0
		return
	_whirl_time += delta
	view.visual.set_facing(WHIRL_FACINGS[int(_whirl_time / WHIRL_TURN_SECONDS) % 4])
	var sheet: FxSheet = FxSheet.of(&"whirlwind")
	_blade.region_rect = sheet.region(int(_whirl_time * sheet.fps) % sheet.frames)
	_blade.position = Vector2(0, -7) if is_giant else Vector2.ZERO


func _make_blade() -> void:
	var sheet: FxSheet = FxSheet.of(&"whirlwind")
	_blade = Sprite2D.new()
	_blade.name = "Blades"
	_blade.texture = sheet.texture
	_blade.region_enabled = true
	_blade.region_rect = sheet.region(0)
	_blade.centered = false
	_blade.offset = -Vector2(sheet.anchor) - Vector2(0, 3)
	_blade.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_blade.material = material
	_blade.z_index = 1
	view.add_child(_blade)


func _update_weapon(delta: float) -> void:
	_weapon_left -= delta
	var shows: bool = _weapon_left > 0.0 and not is_whirling
	if shows != _weapon.visible:
		_weapon.visible = shows
	if not shows:
		return
	var age: float = WEAPON_SECONDS - _weapon_left
	var turn: int = _weapon_turn
	var reach: float = 10.0
	if _is_slam and age < 0.05:
		turn = 3 if _aim.x < 0.0 else 0
	elif age > WEAPON_SECONDS * 0.6:
		reach = 8.0
	_weapon.rotation = float(turn) * PI * 0.5
	_weapon.scale = Vector2.ONE * (GIANT_SCALE if is_giant else 1.0)
	var way: Vector2 = _aim if not _is_slam else Vector2(signf(_aim.x) if absf(_aim.x) > 0.1 else 1.0, 0.2 if age >= 0.05 else -0.9)
	_weapon.position = ((Vector2(0, -8) + way * reach) * _weapon.scale.x).round()
	_weapon.modulate.a = 0.35 if is_hidden_look else 1.0
	# Behind the body when it points away from us.
	var behind: bool = way.y < -0.5
	if behind != (_weapon.get_index() < view.visual.get_index()):
		view.move_child(_weapon, view.visual.get_index() if behind else get_index())


func _draw() -> void:
	var big: float = GIANT_SCALE if is_giant else 1.0
	if is_strong and not is_hidden_look and not is_whirling:
		_draw_hands(big)
	if has_sure_crit:
		var phase: int = int(_time * 10.0) % 8
		if phase < 4:
			_draw_star(Vector2(6, -19) * big, [1, 3, 2, 1][phase], Color("ffc8ff"), Color.WHITE)
	if _combo_left > 0.0:
		_draw_combo()


func _draw_hands(big: float) -> void:
	var hands: Array = HANDS[view.visual.get_facing()]
	var phase: int = int(_time * 7.0) % 4
	for i: int in hands.size():
		var at: Vector2 = (hands[i] as Vector2) * big
		var swell: bool = (phase + i * 2) % 4 < 2
		var arm: float = 2.0 if swell else 1.0
		draw_rect(Rect2(at - Vector2(arm, 0), Vector2(arm * 2.0 + 1.0, 1)), Color(HAND_RIM, 0.8))
		draw_rect(Rect2(at - Vector2(0, arm), Vector2(1, arm * 2.0 + 1.0)), Color(HAND_RIM, 0.8))
		draw_rect(Rect2(at - Vector2.ONE, Vector2(3, 3)), Color(HAND_WARM, 0.85))
		draw_rect(Rect2(at, Vector2.ONE), HAND_CORE)
		# A spark rises from the fist.
		draw_rect(Rect2(at + Vector2(1.0 - float((phase + i) % 3), -2.0 - float(phase)), Vector2.ONE), HAND_RIM if phase > 1 else HAND_WARM)


## A four-pointed star with arms of `arm` px.
func _draw_star(at: Vector2, arm: int, color: Color, core: Color) -> void:
	var p: Vector2 = at.round()
	draw_rect(Rect2(p - Vector2(arm, 0), Vector2(arm * 2 + 1, 1)), color)
	draw_rect(Rect2(p - Vector2(0, arm), Vector2(1, arm * 2 + 1)), color)
	if arm > 1:
		draw_rect(Rect2(p - Vector2.ONE, Vector2(3, 3)), color)
	draw_rect(Rect2(p, Vector2.ONE), core)


## The hits so far as stars, the missing ones as dark dots, over the blade.
func _draw_combo() -> void:
	var tip: Vector2 = blade_tip().round() + Vector2(0, -7)
	for i: int in 3:
		var at: Vector2 = tip + Vector2((i - 1) * 7, 0)
		var is_new: bool = i == combo - 1 and _combo_left > COMBO_SECONDS - 0.15
		draw_rect(Rect2(at - Vector2(2, 1), Vector2(5, 3)), Color("1a1230"))
		draw_rect(Rect2(at - Vector2(1, 2), Vector2(3, 5)), Color("1a1230"))
		if i < combo:
			_draw_star(at, 2 if is_new else 1, Color("ffc8ff"), Color.WHITE)
		else:
			draw_rect(Rect2(at, Vector2.ONE), Color("5a2ca0"))

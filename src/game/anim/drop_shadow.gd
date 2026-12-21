class_name DropShadow
extends Sprite2D
## Ground shadow under a moving thing (SPEC 9.2): a solid pixel ellipse of INK at 35 %
## alpha (no blur, no outline), drawn by the views, not baked into the art. One texture
## per size, built once and shared (texture_for()), so shadows batch and cost one quad.
##
## Put it as the FIRST child of the view whose origin is the feet / sort point
## (PlayerView, EnemyView, NpcView), next to (not inside) the moving `Visual`: it is drawn
## under the sprite and y-sorts with its owner (the owner's subtree draws at the owner's
## sort point, children in tree order), and the sprite's hurt flash (a material on the
## sprite), tint, bob, death rise and attack offsets (the Visual's position) leave it
## alone. Owners copy their visual's opacity with follow_alpha() so the shadow fades with
## death, faint and trader fades. Ground items hang it under the icon sprite with
## show_behind_parent (create_behind()), placed by the sprite's position, not its offset,
## so it stays on the ground while the icon bobs and hops.
##
## Placement: the ellipse is centred on the node origin in whole pixels: rows
## -height/2 .. height/2 - 1 and columns -width/2 .. width/2 - 1 (widths are even: the
## art is centred on the boundary between the two middle columns, x = 0).

## Palette INK (#1a1230) at 35 % alpha.
const COLOR: Color = Color(0.10196, 0.07059, 0.18824, 0.35)
## Player, NPCs and humanoid enemies.
const CHARACTER_SIZE: Vector2i = Vector2i(12, 4)
## Ground items (under a 16x16 icon).
const ITEM_SIZE: Vector2i = Vector2i(8, 2)
## Where an item's shadow sits below the icon's centre (the entity position), px: on
## the ground line of the icons, whose art ends 4-7 px below their centre.
const ITEM_OFFSET_Y: int = 7
## Width limits of enemy shadows, px.
const MIN_WIDTH: int = 6
const MAX_WIDTH: int = 32
## Flying shadows: this fraction of the walking shadow's width, MIN_HEIGHT high.
const FLY_WIDTH_SCALE: float = 0.6
const MIN_HEIGHT: int = 2
const MAX_HEIGHT: int = 6

static var _textures: Dictionary[Vector2i, ImageTexture] = {}

var size: Vector2i = Vector2i.ZERO


## A shadow of `p_size` centred on (0, `centre_y`) of its parent.
static func create(p_size: Vector2i, centre_y: int = 0) -> DropShadow:
	var shadow: DropShadow = DropShadow.new()
	shadow.name = &"Shadow"
	shadow.set_size(p_size)
	shadow.position = Vector2(0, centre_y)
	return shadow


## A shadow drawn behind its parent sprite (ground item icons).
static func create_behind(p_size: Vector2i, centre_y: int = 0) -> DropShadow:
	var shadow: DropShadow = create(p_size, centre_y)
	shadow.show_behind_parent = true
	return shadow


func _init() -> void:
	centered = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## Uses the shared texture of `p_size` (whole pixels, centred on the origin).
func set_size(p_size: Vector2i) -> void:
	size = Vector2i(maxi(p_size.x, 1), maxi(p_size.y, 1))
	texture = texture_for(size)
	offset = Vector2(top_left(size))


## Opacity factor (the owner's visual opacity, 0..1); the 35 % is in the texture.
func follow_alpha(alpha: float) -> void:
	modulate.a = clampf(alpha, 0.0, 1.0)


## Top-left pixel of a `p_size` shadow relative to its centre point.
static func top_left(p_size: Vector2i) -> Vector2i:
	return Vector2i(-(p_size.x >> 1), -(p_size.y >> 1))


## Size of an enemy's shadow from EnemyDef.body_radius_px: even width ~1.5 r + 5
## (slime / goblin r5: 12, wolf r6: 14, troll r12: 24), height 2 + width / 6 (4, 4, 6);
## `flying`: FLY_WIDTH_SCALE of that width, MIN_HEIGHT high (cave bat: 8x2).
static func enemy_size(radius_px: float, flying: bool) -> Vector2i:
	var width: int = clampi(2 * roundi(0.75 * radius_px + 2.5), MIN_WIDTH, MAX_WIDTH)
	@warning_ignore("integer_division")
	var height: int = clampi(2 + width / 6, MIN_HEIGHT, MAX_HEIGHT)
	if flying:
		width = maxi(2 * roundi(float(width) * FLY_WIDTH_SCALE * 0.5), MIN_WIDTH)
		height = MIN_HEIGHT
	return Vector2i(width, height)


## Filled pixel ellipse of `p_size`: per row (top to bottom), the run of opaque pixels
## [start, end) in texture columns. A pixel is inside when its centre is inside the
## ellipse inscribed in the box, so rows are symmetric (top/bottom, left/right).
static func rows(p_size: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var rx: float = float(p_size.x) * 0.5
	var ry: float = float(p_size.y) * 0.5
	for y: int in p_size.y:
		var dy: float = (float(y) + 0.5 - ry) / ry
		var half: float = rx * sqrt(maxf(1.0 - dy * dy, 0.0))
		# Pixel centres x + 0.5 within rx +- half.
		var start: int = ceili(rx - half - 0.5)
		var end: int = floori(rx + half - 0.5) + 1
		out.append(Vector2i(clampi(start, 0, p_size.x), clampi(end, 0, p_size.x)))
	return out


static func make_image(p_size: Vector2i) -> Image:
	var image: Image = Image.create_empty(p_size.x, p_size.y, false, Image.FORMAT_RGBA8)
	var y: int = 0
	for run: Vector2i in rows(p_size):
		for x: int in range(run.x, run.y):
			image.set_pixel(x, y, COLOR)
		y += 1
	return image


## The shared texture of `p_size` (built on first use).
static func texture_for(p_size: Vector2i) -> Texture2D:
	var tex: ImageTexture = _textures.get(p_size, null)
	if tex == null:
		tex = ImageTexture.create_from_image(make_image(p_size))
		_textures[p_size] = tex
	return tex

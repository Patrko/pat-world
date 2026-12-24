class_name PingArt
extends RefCounted
## The pin of a marked place in the colour of the player who marked it (PlayerLook's colour
## index): the map marker `ping` with its two yellows changed. Cached. Static only.

const KEY: StringName = &"ping"
## The yellows of the marker picture, light and dark.
const BASE: Array[Color] = [Color("ffd23f"), Color("ffa62b")]
## Light and dark per player colour: blue, red, green, purple (the friend markers' colours).
const COLORS: Array[Array] = [
	[Color("5aa8ff"), Color("2f7de0")],
	[Color("ff4d4d"), Color("c02a3a")],
	[Color("96e650"), Color("4aa83a")],
	[Color("b083f0"), Color("8a5ad0")],
]
## Where the pin's tip is in the picture.
const TIP: Vector2i = Vector2i(5, 10)

static var _pins: Dictionary[int, Texture2D] = {}


static func color(index: int) -> Color:
	return COLORS[posmod(index, COLORS.size())][0]


static func pin(index: int) -> Texture2D:
	var i: int = posmod(index, COLORS.size())
	if _pins.has(i):
		return _pins[i]
	var icon: AtlasTexture = UiAssets.map_marker(KEY)
	if icon == null:
		return null
	var image: Image = icon.get_image()
	if image == null:
		return icon
	image = image.duplicate() as Image
	image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	for y: int in image.get_height():
		for x: int in image.get_width():
			for tone: int in BASE.size():
				if image.get_pixel(x, y).to_html(true) == BASE[tone].to_html(true):
					image.set_pixel(x, y, COLORS[i][tone])
	_pins[i] = ImageTexture.create_from_image(image)
	return _pins[i]

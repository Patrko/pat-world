extends TestCase
## The program icon (SPEC 9.3): icon.ico holds every size Windows asks for, and the exported
## game and its window use it.

const SIZES: Array[int] = [16, 24, 32, 48, 64, 128, 256]


func test_ico_has_every_size() -> void:
	var path: String = str(ProjectSettings.get_setting("application/config/windows_native_icon"))
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if not assert_true(bytes.size() > 6, path):
		return
	assert_eq(bytes.decode_u16(2), 1, "an icon")
	assert_eq(bytes.decode_u16(4), SIZES.size())
	for i: int in SIZES.size():
		var at: int = 6 + 16 * i
		var from: int = bytes.decode_u32(at + 12)
		var image: Image = Image.new()
		assert_eq(image.load_png_from_buffer(bytes.slice(from, from + bytes.decode_u32(at + 8))), OK)
		assert_eq(image.get_size(), Vector2i.ONE * SIZES[i])
		assert_eq(bytes[at], SIZES[i] % 256, "the size in the list")
		assert_true(image.get_pixel(SIZES[i] / 2, SIZES[i] / 2).a == 1.0 and image.get_pixel(0, 0).a < 0.5, "a tile with cut corners")


func test_exported_game_uses_it() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	assert_eq(str(cfg.get_value("preset.0.options", "application/icon")), str(ProjectSettings.get_setting("application/config/windows_native_icon")))
	assert_eq(str(cfg.get_value("preset.0.options", "application/file_version")), str(ProjectSettings.get_setting("application/config/version")) + ".0")
	assert_true(ResourceLoader.exists(str(ProjectSettings.get_setting("application/config/icon"))))

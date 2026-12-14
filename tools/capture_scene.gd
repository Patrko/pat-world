extends SceneTree
## Captures one rendered frame of a scene as a PNG at the viewport size (480x270) plus
## a 3x nearest-neighbour copy for review.
##
## Usage (from the project root; needs a real window, so do NOT pass --headless: the
## headless dummy renderer cannot capture, and a window flashes open briefly):
##   tools/godot.sh --path . -s tools/capture_scene.gd -- --scene=res://src/game/ui/ui_gallery.tscn --out=docs/screenshots/task4_ui_gallery.png
##
## Writes <out> and <out minus .png>_3x.png. A relative --out path is relative to the
## project folder. GUI input is disabled so the mouse cannot change hover states.
## Exit code 1 on bad arguments, a scene that fails to load, or a failed save.

const UPSCALE: int = 3
const SETTLE_FRAMES: int = 2


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene_path: String = ""
	var out_path: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--scene="):
			scene_path = arg.trim_prefix("--scene=")
		elif arg.begins_with("--out="):
			out_path = arg.trim_prefix("--out=")
		else:
			printerr("Unknown argument: %s (supported: --scene=<res://...tscn> --out=<path.png>)" % arg)
			quit(1)
			return
	if scene_path.is_empty() or out_path.is_empty() or not out_path.ends_with(".png"):
		printerr("Both --scene=<res://...tscn> and --out=<path.png> are required")
		quit(1)
		return
	if not out_path.is_absolute_path():
		out_path = "res://" + out_path
	var packed: PackedScene = load(scene_path) as PackedScene
	if packed == null:
		printerr("Cannot load scene %s" % scene_path)
		quit(1)
		return
	root.gui_disable_input = true
	root.add_child(packed.instantiate())
	for i: int in range(SETTLE_FRAMES):
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var big: Image = img.duplicate() as Image
	big.resize(img.get_width() * UPSCALE, img.get_height() * UPSCALE, Image.INTERPOLATE_NEAREST)
	var big_path: String = out_path.trim_suffix(".png") + "_%dx.png" % UPSCALE
	for pair: Array in [[img, out_path], [big, big_path]]:
		var image: Image = pair[0]
		var path: String = pair[1]
		var err: Error = image.save_png(ProjectSettings.globalize_path(path))
		if err != OK:
			printerr("Cannot save %s (%s)" % [path, error_string(err)])
			quit(1)
			return
		print("Saved %s (%d x %d)" % [path, image.get_width(), image.get_height()])
	quit(0)

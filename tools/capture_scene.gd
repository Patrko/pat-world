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
##
## Optional, for animated scenes:
##   --delay=<s>     wait this many seconds of scene time before the (first) capture
##   --frames=<n>    capture n frames instead of one, saved as <out minus .png>_<i>.png
##                   (+ _<i>_3x.png), i = 0..n-1
##   --interval=<s>  scene time between captured frames (default 0.1)
## Frames are kept in memory and saved at the end, so saving does not stall the scene.
## For exact spacing add the engine flag --fixed-fps 60 (before -s): every frame then
## advances exactly 1/60 s of scene time whatever the real frame rate.

const UPSCALE: int = 3
const SETTLE_FRAMES: int = 2


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene_path: String = ""
	var out_path: String = ""
	var delay: float = 0.0
	var frames: int = 1
	var interval: float = 0.1
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--scene="):
			scene_path = arg.trim_prefix("--scene=")
		elif arg.begins_with("--out="):
			out_path = arg.trim_prefix("--out=")
		elif arg.begins_with("--delay=") and arg.trim_prefix("--delay=").is_valid_float():
			delay = maxf(arg.trim_prefix("--delay=").to_float(), 0.0)
		elif arg.begins_with("--frames=") and arg.trim_prefix("--frames=").is_valid_int():
			frames = maxi(arg.trim_prefix("--frames=").to_int(), 1)
		elif arg.begins_with("--interval=") and arg.trim_prefix("--interval=").is_valid_float():
			interval = maxf(arg.trim_prefix("--interval=").to_float(), 0.0)
		else:
			printerr("Unknown argument: %s (supported: --scene=<res://...tscn> --out=<path.png> "
					% arg + "[--delay=<s>] [--frames=<n>] [--interval=<s>])")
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
	if delay > 0.0:
		await create_timer(delay).timeout
	var shots: Array[Image] = []
	for i: int in range(frames):
		if i > 0 and interval > 0.0:
			await create_timer(interval).timeout
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
	var base: String = out_path.trim_suffix(".png")
	for i: int in range(shots.size()):
		var stem: String = base if frames == 1 else "%s_%d" % [base, i]
		if not _save_pair(shots[i], stem):
			quit(1)
			return
	quit(0)


## Saves `img` as <stem>.png and a UPSCALE nearest-neighbour copy as <stem>_<n>x.png.
func _save_pair(img: Image, stem: String) -> bool:
	var big: Image = img.duplicate() as Image
	big.resize(img.get_width() * UPSCALE, img.get_height() * UPSCALE, Image.INTERPOLATE_NEAREST)
	for pair: Array in [[img, stem + ".png"], [big, stem + "_%dx.png" % UPSCALE]]:
		var image: Image = pair[0]
		var path: String = pair[1]
		var err: Error = image.save_png(ProjectSettings.globalize_path(path))
		if err != OK:
			printerr("Cannot save %s (%s)" % [path, error_string(err)])
			return false
		print("Saved %s (%d x %d)" % [path, image.get_width(), image.get_height()])
	return true

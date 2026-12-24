extends "res://tools/art/art_module.gd"
## All effects of version 2.0 (docs/SPEC.md 11.6, 11.7) in one go, so that fx/fx.json lists
## every strip with cell, frames, anchor, loop and fps.

const PARTS: Array[GDScript] = [
	preload("res://tools/art/fx_fire.gd"),
	preload("res://tools/art/fx_weather.gd"),
	preload("res://tools/art/fx_weapons.gd"),
	preload("res://tools/art/fx_status.gd"),
]


func build() -> void:
	var table: Dictionary = {}
	for script: GDScript in PARTS:
		var part: RefCounted = script.new(pal)
		part.call("build")
		files.append_array(part.get("files") as Array[ArtFile])
		errors.append_array(part.get("errors") as Array[String])
		table.merge(part.get("table") as Dictionary)
	# Drawn by dragon.gd next to the body it belongs to.
	table["dragon_shadow"] = {"image": "fx/dragon_shadow.png", "cell": [48, 32], "frames": 6, "anchor": [24, 16], "loop": false, "fps": 0.0,
			"frame_names": ["small_a", "small_b", "middle_a", "middle_b", "large_a", "large_b"]}
	add_json("fx/fx.json", {"fx": table},
			"numbers of the effect strips of version 2.0: cell and anchor in px, frames, fps (0 = the frame is a direction or a choice, not an animation), loop, frame_names, directions, radius (px the art covers)")

extends SceneTree
## Starts CoopShadow (which needs the autoloads, and a main script is compiled before them).
## Options: see coop_shadow.gd.
##
##   tools/godot.sh --headless --path . -s tests/net/run_shadow.gd -- --world=village --seed=7 --days=2


func _initialize() -> void:
	var shadow: GDScript = load("res://tests/net/coop_shadow.gd")
	root.add_child.call_deferred(shadow.new())

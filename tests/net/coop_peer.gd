extends SceneTree
## Starts CoopPeerNode (which needs the autoloads, and a main script is compiled before them).


func _initialize() -> void:
	var peer: GDScript = load("res://tests/net/coop_peer_node.gd")
	root.add_child.call_deferred(peer.new())

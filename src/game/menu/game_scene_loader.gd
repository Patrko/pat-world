class_name GameSceneLoader
extends RefCounted
## Loads the game scene (main.tscn: some 80 scripts and all pictures of the world, about a
## second) in the background while the main menu is open, so entering a world does not wait for
## it. Static only.
##
## After loading scripts on a thread, Godot 4.7 warns of some 30 leaked instances when the game
## closes: empty RefCounted objects of its own, once per run.

const PATH: String = "res://main.tscn"

static var _requested: bool = false


## Starts loading; does nothing while a load nobody has fetched is running or done.
static func request() -> void:
	if not _requested:
		_requested = ResourceLoader.load_threaded_request(PATH) == OK


## The scene; waits for the rest of it when it is not complete yet, and loads it now when
## nobody asked before.
static func scene() -> PackedScene:
	if not _requested:
		return load(PATH) as PackedScene
	_requested = false
	return ResourceLoader.load_threaded_get(PATH) as PackedScene


## Lets go of a load nobody has fetched, when the menu goes away: the game must not close in the
## middle of it (the scripts that are not read yet would be reported as errors). Waits for the
## rest of it, less than a second.
static func finish() -> void:
	if _requested:
		scene()

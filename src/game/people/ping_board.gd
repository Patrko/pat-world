class_name PingBoard
extends RefCounted
## The places players point at right now (SPEC 11.10): every player's newest one, for
## SECONDS. Pure: PeopleOverlay feeds it the event `pinged` and the time; PingOverlay and the
## map screen show it.

const SECONDS: float = 5.0

## [{player_id, tile: Vector2i, left: float}], the oldest first.
var pings: Array[Dictionary] = []


func add(player_id: int, tile: Vector2i) -> void:
	_remove(player_id)
	pings.append({"player_id": player_id, "tile": tile, "left": SECONDS})


func advance(delta: float) -> void:
	for i: int in range(pings.size() - 1, -1, -1):
		pings[i]["left"] = float(pings[i]["left"]) - delta
		if float(pings[i]["left"]) <= 0.0:
			pings.remove_at(i)


func clear() -> void:
	pings.clear()


func _remove(player_id: int) -> void:
	for i: int in range(pings.size() - 1, -1, -1):
		if pings[i]["player_id"] == player_id:
			pings.remove_at(i)

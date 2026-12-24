class_name RemotePlayersView
extends Node2D
## Draws the other players of a co-op world (task 27b): one RemotePlayerView per player in
## GameState.players except `player_id` (the local one, which PlayerView draws). Views come
## and go with the players, compared once per tick; players away from the world have none.
## Add it to WorldView.entities_root: it is y-sort enabled, so the players sort with each
## other, the NPCs and the world. In single player it stays empty.
##
## It also keeps the tunic colours (PlayerLook) of all players right, the local player's
## (`own_view`) too, and lifts name labels that would lie on top of each other
## (label_lifts()).
##
## Call update_views() once per frame after GameServer stepped. View only.

## Player `player_id` put a foot down at `feet` (as drawn), for the footstep sounds.
signal stepped(player_id: int, feet: Vector2)

## Height of a line of names, and the free pixels between two labels.
const LABEL_HEIGHT_PX: int = 11
const LABEL_GAP_PX: int = 2

## The local player: not drawn here.
var player_id: int = GameServer.local_player_id
var own_view: PlayerView = null

var _views: Dictionary[int, RemotePlayerView] = {}
var _synced_tick: int = -1
## Colours of the ids they were made for.
var _color_ids: Array[int] = []
## The names carry the colour-blind shapes.
var _shapes: bool = false


func _init() -> void:
	name = "RemotePlayers"
	y_sort_enabled = true


## Everything of one frame for `state`: views for its players, positions, labels.
func update_views(state: GameState) -> void:
	if state == null:
		return
	sync(state)
	for id: int in _views:
		_views[id].update_view()
	_lift_labels()


## Compares the views with the players of `state` (once per tick).
func sync(state: GameState) -> void:
	if state.tick == _synced_tick:
		return
	var ticks: int = 1 if _synced_tick < 0 else state.tick - _synced_tick
	_synced_tick = state.tick
	for id: int in _views.keys():
		if not state.players.has(id) or id == player_id:
			_views[id].queue_free()
			_views.erase(id)
	for id: int in state.players:
		if id == player_id:
			continue
		var view: RemotePlayerView = _views.get(id, null)
		if view == null:
			view = RemotePlayerView.new(id)
			view.stepped.connect(_on_stepped.bind(id))
			_views[id] = view
			add_child(view)
		view.push_state(state.players[id], ticks)
	_color(state)


## The state is another object now (a resync): the next frame reads it again, also when its
## tick is the same.
func resync() -> void:
	_synced_tick = -1


func count() -> int:
	return _views.size()


## The view of player `id`; null for the local player and for one who is not here.
func view_of(id: int) -> RemotePlayerView:
	return _views.get(id, null)


## Lifts (px) for `rects`, name labels in the order they should keep their place (lowest
## first): each one that touches an earlier one goes up until it is free. Pure.
static func label_lifts(rects: Array[Rect2i]) -> Array[int]:
	var placed: Array[Rect2i] = []
	var lifts: Array[int] = []
	for rect: Rect2i in rects:
		var free: Rect2i = rect
		var moved: bool = true
		while moved:
			moved = false
			for other: Rect2i in placed:
				if free.grow(LABEL_GAP_PX - 1).intersects(other):
					free.position.y = other.position.y - free.size.y - LABEL_GAP_PX + 1
					moved = true
		placed.append(free)
		lifts.append(rect.position.y - free.position.y)
	return lifts


func _color(state: GameState) -> void:
	var ids: Array[int] = PlayerLook.ids_in(state)
	if ids == _color_ids and _shapes == AccessOptions.colour_blind_markers:
		return
	_color_ids = ids
	_shapes = AccessOptions.colour_blind_markers
	var colors: Dictionary[int, int] = PlayerLook.color_indices(ids)
	for id: int in _views:
		_views[id].set_sheet(PlayerLook.sheet(colors.get(id, 0)))
		_views[id].label.badge = UiAssets.map_marker(PlayerLook.marker(colors.get(id, 0))) if _shapes else null
	if own_view != null and colors.has(player_id):
		own_view.set_sheet(PlayerLook.sheet(colors[player_id]))


## The label of the player standing lowest on the screen stays, the ones behind go up.
func _lift_labels() -> void:
	if _views.size() < 2:
		for id: int in _views:
			_views[id].label_lift = 0
		return
	var shown: Array[RemotePlayerView] = []
	for id: int in _views:
		if _views[id].label.visible:
			shown.append(_views[id])
	shown.sort_custom(func(a: RemotePlayerView, b: RemotePlayerView) -> bool:
		return a.position.y > b.position.y if a.position.y != b.position.y else a.player_id < b.player_id)
	var rects: Array[Rect2i] = []
	for view: RemotePlayerView in shown:
		var width: int = view.label.width() + 2
		var baseline: Vector2 = view.position + view.label.position + Vector2(0, view.label_lift)
		@warning_ignore("integer_division")
		rects.append(Rect2i(int(baseline.x) - width / 2, int(baseline.y) - LABEL_HEIGHT_PX + 3, width, LABEL_HEIGHT_PX))
	var lifts: Array[int] = label_lifts(rects)
	for i: int in shown.size():
		if shown[i].label_lift != lifts[i]:
			shown[i].label.position.y += float(shown[i].label_lift - lifts[i])
			shown[i].label_lift = lifts[i]


func _on_stepped(feet: Vector2, id: int) -> void:
	stepped.emit(id, feet)

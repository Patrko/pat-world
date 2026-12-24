class_name PeopleBubbles
extends CanvasLayer
## The remarks and emotes of the NPCs (SPEC 11.8) over the world and below the HUD's
## windows, at the size of the interface whatever the camera's zoom is. View only: it listens
## to GameServer (npc_bark for the local player; npc_emote for it or everybody) and places
## the bubbles every frame, after the camera moved (BubbleLayout).
##
## One bubble per NPC: a new one replaces the old one, and a remark waits until the emote is
## over. No remark from an NPC the player talks to. While its bubble shows, an NPC's name
## label is off (NpcView.speaking).

const LAYER: int = 4
## After the HUD (10), whose places it keeps clear of.
const PROCESS_PRIORITY: int = 11

var player_id: int = GameServer.local_player_id
var npcs_view: NpcsView = null
## Rects on the screen that bubbles keep clear of (null = none).
var hud: Hud = null
var hints: HintView = null

var _speech: Dictionary[int, SpeechBubble] = {}
var _emotes: Dictionary[int, EmoteBubble] = {}


func _init() -> void:
	name = "PeopleBubbles"
	layer = LAYER
	process_priority = PROCESS_PRIORITY


func _ready() -> void:
	GameServer.npc_bark.connect(on_bark)
	GameServer.npc_emote.connect(on_emote)


func _exit_tree() -> void:
	if GameServer.npc_bark.is_connected(on_bark):
		GameServer.npc_bark.disconnect(on_bark)
		GameServer.npc_emote.disconnect(on_emote)


func _process(delta: float) -> void:
	if npcs_view == null:
		return
	var taken: Array[Rect2i] = []
	if hud != null:
		taken = hud.covered_rects()
	if hints != null and hints.covered_rect().has_area():
		taken.append(hints.covered_rect())
	update_bubbles(delta, Vector2i(get_viewport().get_visible_rect().size), taken, get_viewport().get_canvas_transform())


func on_bark(for_player: int, npc: int, npc_id: StringName, bark_id: StringName) -> void:
	if for_player == player_id:
		say(npc, Barks.text_of(npc_id, bark_id))


func on_emote(for_player: int, npc: int, emote: StringName) -> void:
	if for_player != 0 and for_player != player_id:
		return
	_drop(_emotes, npc)
	var bubble: EmoteBubble = EmoteBubble.new(npc, emote)
	_emotes[npc] = bubble
	add_child(bubble)


## NPC entity `npc` says `text`.
func say(npc: int, text: String) -> void:
	_drop(_speech, npc)
	if text.is_empty():
		return
	var bubble: SpeechBubble = SpeechBubble.new(npc, text)
	_speech[npc] = bubble
	add_child(bubble)


func speech_of(npc: int) -> SpeechBubble:
	return _speech.get(npc, null)


func emote_of(npc: int) -> EmoteBubble:
	return _emotes.get(npc, null)


func clear() -> void:
	for npc: int in _speech.keys():
		_drop(_speech, npc)
	for npc: int in _emotes.keys():
		_drop(_emotes, npc)


## One frame: counts the time down and places what is left on a screen of `screen` px, clear
## of `taken`. `to_screen`: from the world to the screen.
func update_bubbles(delta: float, screen: Vector2i, taken: Array[Rect2i], to_screen: Transform2D) -> void:
	for npc: int in _emotes.keys():
		var emote: EmoteBubble = _emotes[npc]
		var view: NpcView = npcs_view.view_of(npc)
		if not emote.advance(delta) or view == null:
			_drop(_emotes, npc)
			continue
		var anchor: Vector2i = _anchor(view, to_screen)
		var rect: Rect2i = BubbleLayout.place(anchor, EmoteBubble.BOX, screen, taken, emote.last)
		emote.visible = false
		if rect.has_area():
			emote.show_at(rect, anchor)
			taken.append(Rect2i(rect.position, EmoteBubble.SIZE))
	for npc: int in _speech.keys():
		var speech: SpeechBubble = _speech[npc]
		var view: NpcView = npcs_view.view_of(npc)
		if view == null or view.in_dialogue():
			_drop(_speech, npc)
			continue
		if _emotes.has(npc):
			speech.visible = false
			continue
		if not speech.advance(delta):
			_drop(_speech, npc)
			continue
		var anchor: Vector2i = _anchor(view, to_screen)
		var rect: Rect2i = BubbleLayout.place(anchor, speech.box_size(), screen, taken, speech.last)
		speech.visible = false
		if rect.has_area():
			speech.show_at(rect, anchor)
			taken.append(rect.grow_side(SIDE_BOTTOM, BubbleLayout.TAIL))
	for id: int in npcs_view.view_ids():
		npcs_view.view_of(id).speaking = _speech.has(id) or _emotes.has(id)


static func _anchor(view: NpcView, to_screen: Transform2D) -> Vector2i:
	return Vector2i((to_screen * (view.global_position + view.speech_anchor())).round())


## Frees the bubble of `npc` in `bubbles`.
static func _drop(bubbles: Dictionary, npc: int) -> void:
	if bubbles.has(npc):
		(bubbles[npc] as Node).queue_free()
		bubbles.erase(npc)

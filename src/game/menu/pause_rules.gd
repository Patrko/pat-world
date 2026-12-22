class_name PauseRules
extends RefCounted
## What Esc (`pause`) does in the game (task 21). Static and pure; PauseMenu applies it.
##
## - not paused, a panel open (inventory, chest, dialogue...): CLOSE_PANEL (PanelManager's
##   own rule, PanelRules: the panel closes, a dialogue ends);
## - not paused, nothing open: PAUSE (the pause menu opens, the simulation stops);
## - paused, on the pause screen: RESUME;
## - paused, in a sub-screen (settings) or answering a question: BACK to the pause
##   screen (the game stays paused).

const CLOSE_PANEL: StringName = &"close_panel"
const PAUSE: StringName = &"pause"
const RESUME: StringName = &"resume"
const BACK: StringName = &"back"


## The Esc action for the situation (class comment).
static func escape_action(paused: bool, panel_open: bool, in_sub_screen: bool) -> StringName:
	if paused:
		return BACK if in_sub_screen else RESUME
	return CLOSE_PANEL if panel_open else PAUSE


## Text of the quit buttons for a game with / without a save slot; a co-op client leaves
## a friend's world (`role`: GameServer.role).
static func quit_to_menu_text(has_slot: bool, role: StringName = GameServer.ROLE_OFFLINE) -> String:
	if role == GameServer.ROLE_CLIENT:
		return "Leave game"
	return "Save and quit to menu" if has_slot else "Quit to menu"


## The world of a co-op client is saved by its host.
static func can_save(role: StringName) -> bool:
	return role != GameServer.ROLE_CLIENT


## Text of the co-op item: the world is not open yet, or the players in it.
static func friends_text(role: StringName) -> String:
	return "Open to friends" if role == GameServer.ROLE_OFFLINE else "Friends"

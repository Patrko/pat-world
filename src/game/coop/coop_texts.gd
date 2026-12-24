class_name CoopTexts
extends RefCounted
## Every text co-op play shows for a code or a number (task 27b): why joining failed or a
## connection ended (NetProtocol.REASON_*), the progress of joining, and the lines in the
## world ("Ann joined", "2/3 in bed"). Static and pure. A reason without its own text gets
## a harmless one, so a code from another version of the game never shows raw.

const REASON_TEXTS: Dictionary[StringName, String] = {
	NetProtocol.REASON_VERSION: "The host has a different version of the game.",
	NetProtocol.REASON_CONTENT: "Your game files differ from the host's.",
	NetProtocol.REASON_FULL: "That world is full.",
	NetProtocol.REASON_NAME: "Pick a name with 1 to 16 letters.",
	NetProtocol.REASON_ALREADY: "You are already in that world.",
	NetProtocol.REASON_CLOSED: "The host closed the world.",
	NetProtocol.REASON_TIMEOUT: "The host took too long to answer.",
	NetProtocol.REASON_KICKED: "The host removed you from the world.",
	NetProtocol.REASON_LOST: "The connection was lost.",
	NetProtocol.REASON_BAD_DATA: "The connection broke. Try again.",
	NetProtocol.REASON_ADDRESS: "That does not look like a code or an address.",
	NetProtocol.REASON_UNREACHABLE: "Nobody answered. Is the world open?",
	NetProtocol.REASON_SLOW: "The connection was too slow.",
	NetProtocol.REASON_OFFLINE: "No internet. Check your connection and try again.",
	NetProtocol.REASON_NO_CODE: "No world has that code. Is it right, and is the world still open?",
}
## Nobody answered, for the two kinds of address the host's game shows (LanAddresses): a home
## address typed in another house looks right but can never answer.
const UNREACHABLE_SAME_NETWORK: String = "Nobody answered. That only works on the same Wi-Fi. Ask for the friend code."
const UNREACHABLE_TAILSCALE: String = "Nobody answered. Is the world open, and Tailscale on for you both?"
const REASON_DEFAULT: String = "The connection was lost."
## Why GameServer.host_open() did not open the world.
const OPEN_ERRORS: Dictionary[StringName, String] = {
	&"bad_name": "Pick a name with 1 to 16 letters.",
	&"port_in_use": "The world could not be opened. Is another one open?",
}
const OPEN_ERROR_DEFAULT: String = "The world could not be opened."

## Why there is no friend code (GameServer.friend_code_status()).
const CODE_PROBLEMS: Dictionary[StringName, String] = {
	TunnelProcess.OFFLINE: "Could not make a code: no internet. It will try again.",
	TunnelProcess.BUSY: "Could not make a code: too many people want one. It will try again.",
	TunnelProgram.BLOCKED: "Your antivirus stops the program that makes the code (cloudflared). Allow it and try again.",
	TunnelProgram.DAMAGED: "The part of the game that makes codes is broken. Download the game again.",
	TunnelProgram.MISSING: "This copy of the game cannot make codes. Friends can only join on the same Wi-Fi.",
}
const CODE_PROBLEM_DEFAULT: String = "Could not make a code. It will try again."
const CODE_MAKING: String = "Making your code... %d:%02d\nThis can take a few minutes. Play on!"
const CODE_READY_NEWS: String = "Your friend code is ready"
const CODE_CHANGED_NEWS: String = "Your friend code is a new one"
const CODE_FAILED_NEWS: String = "Could not make a friend code"
const CONNECTING: String = "Connecting..."
const LOADING: String = "Loading the world..."
## Share of the loading progress the download takes; building the world is the rest.
const DOWNLOAD_SHARE: float = 0.8


## Text for a join_failed or connection_lost reason.
static func reason_text(reason: StringName) -> String:
	return REASON_TEXTS.get(reason, REASON_DEFAULT)


## Text for a failed try to join `address`, as typed (may have ":port").
static func join_failed_text(reason: StringName, address: String) -> String:
	if reason == NetProtocol.REASON_UNREACHABLE:
		var host: String = NetClient.split_address(address)[0]
		match LanAddresses.label_of(host):
			LanAddresses.SAME_NETWORK:
				return UNREACHABLE_SAME_NETWORK
			LanAddresses.TAILSCALE:
				return UNREACHABLE_TAILSCALE
	return reason_text(reason)


## Text for a host_open() answer; "" when it worked.
static func open_error_text(reason: StringName) -> String:
	return "" if reason.is_empty() else String(OPEN_ERRORS.get(reason, OPEN_ERROR_DEFAULT))


## "Connecting..." or "Loading the world... 45%" for GameServer.joining. The two loading
## stages count as one: downloading up to DOWNLOAD_SHARE, then building the world.
static func joining_text(stage: StringName, progress: float) -> String:
	var done: float = clampf(progress, 0.0, 1.0) if is_finite(progress) else 0.0
	match stage:
		&"downloading":
			return "%s %d%%" % [LOADING, floori(done * DOWNLOAD_SHARE * 100.0)]
		&"loading":
			return "%s %d%%" % [LOADING, floori((DOWNLOAD_SHARE + done * (1.0 - DOWNLOAD_SHARE)) * 100.0)]
	return CONNECTING


static func code_making_text(seconds: float) -> String:
	var whole: int = maxi(int(seconds), 0)
	return CODE_MAKING % [whole / 60, whole % 60]


static func code_problem_text(problem: StringName) -> String:
	return CODE_PROBLEMS.get(problem, CODE_PROBLEM_DEFAULT)


## False when trying again changes nothing in this copy of the game.
static func can_retry_code(problem: StringName) -> bool:
	return problem != TunnelProgram.MISSING and problem != TunnelProgram.DAMAGED


## A joining friend's, the own, or a playing friend's place in the player list. `ping_ms` < 0 =
## not known (a client only knows its own).
static func player_note(entry: Dictionary, ping_known: bool) -> String:
	if entry.get("local", false):
		return "you"
	if entry.get("stage", &"playing") == &"joining":
		return "joining"
	return "%d ms" % maxi(int(entry.get("ping_ms", 0)), 0) if ping_known else ""


static func joined_line(player_name: String) -> String:
	return "%s joined" % PlayerNames.shown(player_name)


static func left_line(player_name: String) -> String:
	return "%s left" % PlayerNames.shown(player_name)


## "2/3 in bed"; "" when nobody waits.
static func sleep_line(sleeping: int, needed: int) -> String:
	return "%d/%d in bed" % [sleeping, needed] if sleeping > 0 and needed > 0 else ""


const GET_UP_HINT: String = "Move to get up"

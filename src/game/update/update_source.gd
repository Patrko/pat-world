class_name UpdateSource
extends RefCounted
## Where updates come from, and which addresses may be used (SPEC 11.2): the newest release
## of one GitHub repository, its one file, HTTPS only, and a redirect only to a host that
## GitHub owns. Pure.
##
## Everything here is a constant on purpose: a setting, a file, an engine feature or the
## command line cannot send the game to another place. Tests put a subclass into
## UpdateService.source; it lives in tests/, which is not in the exported game.

const REPOSITORY: String = "Patrko/pat-world"
const ASSET_NAME: String = "PatWorld.exe"
const API_HOST: String = "https://api.github.com"
const SITE_HOST: String = "https://github.com"
## Hosts a download may be sent on to: this one, and every host under these.
const GITHUB_HOST: String = "github.com"
const GITHUB_HOST_ENDINGS: Array[String] = [".github.com", ".githubusercontent.com"]
const HTTPS: String = "https://"
const MIN_SIZE: int = 20 * 1024 * 1024
const MAX_SIZE: int = 600 * 1024 * 1024
const MAX_URL_LENGTH: int = 4096


## The API request for the newest release (no drafts, no pre-releases).
func latest_release_url() -> String:
	return "%s/repos/%s/releases/latest" % [API_HOST, REPOSITORY]


## The only address the file of release `tag` may have.
func asset_url(tag: String) -> String:
	return "%s/%s/releases/download/%s/%s" % [SITE_HOST, REPOSITORY, tag, ASSET_NAME]


## The page a player can download the game from by hand.
func page_url() -> String:
	return "%s/%s/releases/latest" % [SITE_HOST, REPOSITORY]


## Smallest and largest believable size of the game in bytes.
func min_size() -> int:
	return MIN_SIZE


func max_size() -> int:
	return MAX_SIZE


## True when a download may be sent on to `url`.
func allows_redirect(url: String) -> bool:
	var host: String = https_host(url)
	if host == GITHUB_HOST:
		return true
	for ending: String in GITHUB_HOST_ENDINGS:
		if host.ends_with(ending) and host.length() > ending.length():
			return true
	return false


## The host of an HTTPS address, in lower case; "" for anything else, also for one with a
## user name, a port, or characters an address cannot have (so no two readers of the same
## address can see different hosts in it).
static func https_host(url: String) -> String:
	if url.length() > MAX_URL_LENGTH or not url.to_lower().begins_with(HTTPS):
		return ""
	for i: int in url.length():
		var code: int = url.unicode_at(i)
		if code <= 0x20 or code >= 0x7f or code == 0x5c:
			return ""
	var rest: String = url.substr(HTTPS.length())
	var slash: int = rest.find("/")
	if slash <= 0:
		return ""
	var host: String = rest.left(slash).to_lower()
	for i: int in host.length():
		var c: String = host[i]
		if not ((c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "-" or c == "."):
			return ""
	return "" if host.begins_with(".") or host.contains("..") else host

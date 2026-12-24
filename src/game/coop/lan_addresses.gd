class_name LanAddresses
extends RefCounted
## The addresses of this computer that a friend on the same Wi-Fi can type instead of a friend
## code (task 27b), picked from
## IP.get_local_addresses(). Pure and static: only sorts and labels a given list; nothing
## is ever looked up or sent.
##
## Kept: IPv4 of a Tailscale network (100.64.0.0/10, "Tailscale") and of a private network
## (10/8, 172.16/12, 192.168/16, "Same Wi-Fi": it never works from another house). Everything else (loopback, link-local,
## IPv6, public addresses) is left out. In the given order, Tailscale last, without doubles, at
## most MAX_SHOWN.

const MAX_SHOWN: int = 2
const TAILSCALE: String = "Tailscale"
const SAME_NETWORK: String = "Same Wi-Fi"


## [{label, address}] for `addresses`; `port` is added (":24600") unless it is the default.
static func pick(addresses: PackedStringArray, port: int) -> Array[Dictionary]:
	var tailscale: Array[Dictionary] = []
	var same: Array[Dictionary] = []
	var seen: Dictionary[String, bool] = {}
	for address: String in addresses:
		var label: String = label_of(address)
		if label.is_empty() or seen.has(address):
			continue
		seen[address] = true
		var row: Dictionary = {"label": label, "address": with_port(address, port)}
		if label == TAILSCALE:
			tailscale.append(row)
		else:
			same.append(row)
	same.append_array(tailscale)
	return same.slice(0, MAX_SHOWN)


## The label of an address, or "" when it is not shown.
static func label_of(address: String) -> String:
	var parts: PackedInt32Array = _octets(address)
	if parts.is_empty():
		return ""
	if parts[0] == 100 and parts[1] >= 64 and parts[1] <= 127:
		return TAILSCALE
	if parts[0] == 10 or (parts[0] == 172 and parts[1] >= 16 and parts[1] <= 31) \
			or (parts[0] == 192 and parts[1] == 168):
		return SAME_NETWORK
	return ""


static func with_port(address: String, port: int) -> String:
	return address if port == NetProtocol.DEFAULT_PORT else "%s:%d" % [address, port]


## The four numbers of a plain IPv4 address; empty for anything else.
static func _octets(address: String) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var parts: PackedStringArray = address.split(".")
	if parts.size() != 4:
		return out
	for part: String in parts:
		if part.is_empty() or part.length() > 3:
			return PackedInt32Array()
		for i: int in part.length():
			if part[i] < "0" or part[i] > "9":
				return PackedInt32Array()
		var value: int = part.to_int()
		if value > 255:
			return PackedInt32Array()
		out.append(value)
	return out

class_name NetIdentity
extends RefCounted
## The private player token of this computer (SPEC 10.3): 16 random bytes that a host uses to
## give a returning friend their character back. Made on first use and kept in a small file;
## it is a secret like a password: never logged, never shown, only sent to the host in the
## greeting. A host keeps only key_of(token).

const TOKEN_BYTES: int = 16
const DEFAULT_PATH: String = "user://player_token.bin"


## The token in the file at `path`; a missing or damaged file gets a new one. Empty when
## the file cannot be written (the player then could not come back to the character).
static func load_token(path: String = DEFAULT_PATH) -> PackedByteArray:
	if FileAccess.file_exists(path):
		var saved: PackedByteArray = FileAccess.get_file_as_bytes(path)
		if is_valid(saved):
			return saved
	var token: PackedByteArray = Crypto.new().generate_random_bytes(TOKEN_BYTES)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null or not is_valid(token):
		return PackedByteArray()
	file.store_buffer(token)
	file.close()
	return token


static func is_valid(token: PackedByteArray) -> bool:
	if token.size() != TOKEN_BYTES:
		return false
	for b: int in token:
		if b != 0:
			return true
	return false


## What the host remembers of a token (SaveInfo.player_keys): its SHA-256 in hex.
static func key_of(token: PackedByteArray) -> String:
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update("pat-world-player".to_utf8_buffer())
	context.update(token)
	return context.finish().hex_encode()

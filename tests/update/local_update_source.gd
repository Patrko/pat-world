class_name LocalUpdateSource
extends UpdateSource
## Test only: the releases of a ReleaseServer on this computer instead of GitHub. In tests/,
## which is not part of the exported game.

var base: String = ""


func _init(port: int) -> void:
	base = "http://127.0.0.1:%d" % port


func latest_release_url() -> String:
	return base + "/latest"


func asset_url(tag: String) -> String:
	return "%s/download/%s/%s" % [base, tag, ASSET_NAME]


func page_url() -> String:
	return base + "/page"


func min_size() -> int:
	return 1024


func allows_redirect(url: String) -> bool:
	return url.begins_with(base + "/")

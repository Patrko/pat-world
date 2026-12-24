extends TestCase
## Versions, addresses and the answer of the release API (SPEC 11.2): VersionCompare,
## UpdateSource, ReleaseInfo.

const DIGEST: String = "719a9feba7ca4d8d570a23568a0b3ef6971680450611257ec933619a1cd51278"

var _source: UpdateSource = UpdateSource.new()


## The fields of a real answer that matter, for version 2.1.0.
static func _answer() -> Dictionary:
	return {
		"tag_name": "v2.1.0", "draft": false, "prerelease": false, "name": "Pat World 2.1.0",
		"body": "## New\n* **Fishing** in every lake\n",
		"assets": [{
			"name": "PatWorld.exe", "state": "uploaded", "size": 113819384,
			"digest": "sha256:" + DIGEST,
			"browser_download_url": "https://github.com/Patrko/pat-world/releases/download/v2.1.0/PatWorld.exe",
		}],
	}


func _parse(data: Dictionary) -> ReleaseInfo:
	return ReleaseInfo.parse(JSON.stringify(data), _source)


func _problem_with(field: String, value: Variant) -> StringName:
	var data: Dictionary = _answer()
	data[field] = value
	return _parse(data).problem


func _problem_with_file(field: String, value: Variant) -> StringName:
	var data: Dictionary = _answer()
	data["assets"][0][field] = value
	return _parse(data).problem


func test_versions_are_compared_as_numbers() -> void:
	for pair: Array in [["1.10", "1.9"], ["1.10.0", "1.9.9"], ["2.0.0", "1.99.99"], ["2.0.1", "2.0"], ["10.0.0", "9.0.0"],
			["2.0.0.1", "2.0.0"]]:
		assert_true(VersionCompare.is_newer(str(pair[0]), str(pair[1])), "%s > %s" % pair)
		assert_false(VersionCompare.is_newer(str(pair[1]), str(pair[0])), "%s < %s" % pair)
		assert_eq(VersionCompare.compare(str(pair[1]), str(pair[0])), -1)
	assert_eq(VersionCompare.compare("2.0", "2.0.0"), 0, "a missing part is 0")
	assert_false(VersionCompare.is_newer("2.0.0", "2.0.0"))


func test_what_is_not_a_version_is_never_newer() -> void:
	for text: String in ["", "v2.0.0", "2.", ".2", "2..0", "2.0.0-beta", "2.0.0 ", " 2", "+2.0.0", "-1.0.0", "02.0.0",
			"2.00.0", "2.0.0.0.0", "12345.0.0", "2,0,0", "two", "2.0.x", "\u0662.0.0", "9999999999999999999999"]:
		assert_false(VersionCompare.is_version(text), "'%s'" % text)
		assert_false(VersionCompare.is_newer(text, "0.0.1"), "'%s'" % text)
		assert_false(VersionCompare.is_newer("99.0.0", text), "'%s'" % text)
	assert_true(VersionCompare.is_release_version("2.0.0"))
	assert_false(VersionCompare.is_release_version("2.0"), "a release has three numbers")
	assert_true(VersionCompare.is_release_version(str(ProjectSettings.get_setting("application/config/version"))),
			"the game's own version can be compared")


func test_a_right_answer() -> void:
	var info: ReleaseInfo = _parse(_answer())
	assert_true(info.is_valid(), String(info.problem))
	assert_eq([info.version, info.tag, info.size, info.digest], ["2.1.0", "v2.1.0", 113819384, DIGEST])
	assert_eq(info.url, "https://github.com/Patrko/pat-world/releases/download/v2.1.0/PatWorld.exe")
	assert_eq(info.notes, "New\n- Fishing in every lake")
	var data: Dictionary = _answer()
	data["assets"][0]["digest"] = "sha256:" + DIGEST.to_upper()
	assert_eq(_parse(data).digest, DIGEST, "a digest in capitals is the same digest")
	data["body"] = null
	assert_true(_parse(data).is_valid(), "no notes is fine")
	data["assets"].push_front({"name": "notes.txt", "size": 3})
	assert_true(_parse(data).is_valid(), "other files do not matter")


func test_what_is_not_an_answer() -> void:
	for text: String in ["", "null", "[]", "7", "\"x\"", "{", "<html></html>", "{\"message\": \"Not Found\"}"]:
		assert_false(ReleaseInfo.parse(text, _source).is_valid(), text)
	assert_eq(ReleaseInfo.parse(" ".repeat(ReleaseInfo.MAX_JSON_LENGTH + 1), _source).problem, ReleaseInfo.NOT_JSON)


func test_only_a_release_that_is_out() -> void:
	assert_eq(_problem_with("draft", true), ReleaseInfo.NOT_OUT)
	assert_eq(_problem_with("prerelease", true), ReleaseInfo.NOT_OUT)


func test_the_tag() -> void:
	for tag: Variant in ["2.1.0", "v2.1", "v2.1.0.1", "V2.1.0", "v2.1.0-rc1", "v 2.1.0", "v2.1.0\n", "v../2.1.0", "", null, 2.1]:
		assert_eq(_problem_with("tag_name", tag), ReleaseInfo.BAD_TAG, str(tag))


func test_exactly_one_file_with_the_exact_name() -> void:
	for file_name: Variant in ["patworld.exe", "PatWorld.exe.zip", "PatWorld", "PatWorld (1).exe", "", null, 1]:
		assert_eq(_problem_with_file("name", file_name), ReleaseInfo.NO_FILE, str(file_name))
	assert_eq(_problem_with_file("state", "starter"), ReleaseInfo.NO_FILE, "still uploading")
	for assets: Variant in [[], null, {}, "x", [null], ["PatWorld.exe"]]:
		assert_eq(_problem_with("assets", assets), ReleaseInfo.NO_FILE, str(assets))
	var data: Dictionary = _answer()
	data["assets"].append(data["assets"][0])
	assert_eq(_parse(data).problem, ReleaseInfo.NO_FILE, "two of them")


func test_the_size() -> void:
	const MB: int = 1024 * 1024
	for good: int in [20 * MB, 600 * MB]:
		assert_eq(_problem_with_file("size", good), &"", str(good))
	for bad: Variant in [20 * MB - 1, 600 * MB + 1, 0, -5, 113819384.5, 1e300, "113819384", null, true]:
		assert_eq(_problem_with_file("size", bad), ReleaseInfo.BAD_SIZE, str(bad))


func test_the_digest() -> void:
	for bad: Variant in ["", DIGEST, "sha256:", "sha256:" + DIGEST.left(63), "sha256:" + DIGEST + "0", "sha512:" + DIGEST,
			"sha256:" + "g".repeat(64), "SHA256:" + DIGEST, null, 5]:
		assert_eq(_problem_with_file("digest", bad), ReleaseInfo.BAD_DIGEST, str(bad))


func test_the_file_must_be_at_its_exact_address() -> void:
	for bad: Variant in [
			"http://github.com/Patrko/pat-world/releases/download/v2.1.0/PatWorld.exe",
			"https://github.com/Patrko/pat-world/releases/download/v2.0.0/PatWorld.exe",
			"https://github.com/Patrko/pat-world2/releases/download/v2.1.0/PatWorld.exe",
			"https://github.com/other/pat-world/releases/download/v2.1.0/PatWorld.exe",
			"https://github.com.example.org/Patrko/pat-world/releases/download/v2.1.0/PatWorld.exe",
			"https://github.com@example.org/Patrko/pat-world/releases/download/v2.1.0/PatWorld.exe",
			"https://github.com/Patrko/pat-world/releases/download/v2.1.0/../v2.1.0/PatWorld.exe",
			"https://github.com/Patrko/pat-world/releases/download/v2.1.0/PatWorld.exe?x=1",
			"file:///C:/PatWorld.exe", "", null, 3]:
		assert_eq(_problem_with_file("browser_download_url", bad), ReleaseInfo.BAD_URL, str(bad))


func test_the_real_addresses() -> void:
	assert_eq(_source.latest_release_url(), "https://api.github.com/repos/Patrko/pat-world/releases/latest")
	assert_eq(_source.page_url(), "https://github.com/Patrko/pat-world/releases/latest")


func test_redirects_only_to_github() -> void:
	for good: String in ["https://github.com/Patrko/x", "https://release-assets.githubusercontent.com/a/b?sig=1%2F2&x=y",
			"https://objects.githubusercontent.com/a", "HTTPS://Objects.GitHubUserContent.com/a"]:
		assert_true(_source.allows_redirect(good), good)
	for bad: String in ["", "/relative/path", "//github.com/x", "http://github.com/x", "ftp://github.com/x",
			"https://github.com", "https://example.org/x", "https://githubusercontent.com/x",
			"https://evilgithub.com/x", "https://evilgithubusercontent.com/x", "https://.githubusercontent.com/x",
			"https://github.com.example.org/x", "https://github.com@example.org/x", "https://example.org\\@github.com/x",
			"https://github.com:8443/x", "https://127.0.0.1/x", "http://127.0.0.1/x", "https://[::1]/x",
			"https://github.io/x", "https://patrko.github.io/x", "https://example.org#.github.com/x",
			"https://example.org?.github.com/x", "https://github.com/a b", "https://github.com/a\r\nHost: x",
			"https://a..githubusercontent.com/x", "https://github.com/" + "a".repeat(5000)]:
		assert_false(_source.allows_redirect(bad), bad.left(60))

extends TestCase
## FriendCode: what players paste and type.

const CODE: String = "green-apple-river-seven"


func test_every_way_to_send_a_code() -> void:
	for text: String in [CODE, "Green-Apple-River-Seven", "green apple river seven", "  green   apple\triver\nseven ",
			"https://green-apple-river-seven.trycloudflare.com", "https://green-apple-river-seven.trycloudflare.com/",
			"wss://GREEN-apple-river-seven.TryCloudflare.com/?x=1", "green-apple-river-seven.trycloudflare.com",
			"hey join me: green-apple-river-seven", "Join me! green-apple-river-seven :)", "code: green apple river seven",
			"\"green-apple-river-seven\"", "green-apple-river-seven.", "(green-apple-river-seven)",
			"green\u2011apple\u2013river\u2014seven", "green\u00a0apple river seven",
			"come: https://green-apple-river-seven.trycloudflare.com and hurry up"]:
		assert_eq(FriendCode.parse(text), CODE, text)
	assert_eq(FriendCode.parse("a-b-c"), "a-b-c")
	assert_eq(FriendCode.host_name(CODE), "green-apple-river-seven.trycloudflare.com")


func test_what_is_not_a_code() -> void:
	for text: String in ["", " ", "192.168.0.7", "192.168.0.7:24565", "fe80::1", "[fe80::1]:4000", "example.org", "my-pc", "my-pc.local",
			"localhost", "two words", "one", "a-very-long-name.example.org", "a-b-c:4000", "https://evil-site-with-words.example.com/",
			"https://api.trycloudflare.com/tunnel", "one-two-three four-five-six", "x".repeat(5000)]:
		assert_eq(FriendCode.parse(text), "", text.left(60))


func test_a_code_never_leads_anywhere_else() -> void:
	for text: String in ["evil.com/green-apple-river.trycloudflare.com", "green-apple-river.trycloudflare.com.evil.com",
			"https://green-apple-river.trycloudflare.com@evil.com/", "green-apple-river.trycloudflare.com:99",
			"https://evil.com\\@green-apple-river.trycloudflare.com"]:
		var code: String = FriendCode.parse(text)
		assert_true(code.is_empty() or code == "green-apple-river", "%s -> %s" % [text, code])
	for bad: String in ["a.b", "a/b", "a b", "a@b", "a:b", "A-B", "\u00e4-b-c", "-a", "a-", "x".repeat(64), "", "api", "www", "a\r\nb"]:
		assert_eq([FriendCode.is_code(bad), FriendCode.host_name(bad)], [false, ""], bad)

extends Node

const Update := preload("res://scripts/AndroidUpdate.gd")
var entries := 0


func _ready() -> void:
	var local: int = ProjectSettings.get_setting("application/config/apk_version_code")
	var data := {"versionCode": local + 2, "versionName": "Beta", "apk": "DP-test.apk"}
	var body := JSON.stringify(data).to_utf8_buffer()
	assert(Update.parse_release(body, local).url == "https://hjxpj.win/downloads/DP-test.apk?build=%d" % (local + 2))
	assert(not Update.parse_release(body, local).required)
	assert(Update.parse_release(body, local + 2).current)
	assert(Update.parse_release(body, local + 3).current)
	for invalid in ["{}", "null", "<html>", "[]"]:
		assert(Update.parse_release(invalid.to_utf8_buffer(), local).is_empty())
	for code in ["99", 300.5, null, true, -1, local + 3]:
		data.minVersionCode = code
		assert(Update.parse_release(JSON.stringify(data).to_utf8_buffer(), local).is_empty())
	data.minVersionCode = local + 1
	body = JSON.stringify(data).to_utf8_buffer()
	assert(Update.parse_release(body, local).required)
	assert(not Update.parse_release(body, local + 1).required)
	for apk in ["https://example.org/a.apk", "DP-../a.apk", "DP-foo.zip", null]:
		data.apk = apk
		assert(Update.parse_release(JSON.stringify(data).to_utf8_buffer(), local).is_empty())

	var update := Update.new()
	add_child(update)
	update.allowed.connect(func(): entries += 1)
	update._on_response(HTTPRequest.RESULT_SUCCESS, 200, [], body)
	assert(update._download.visible and not update._skip.visible and update._retry.visible)
	update.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	update._continue_if_optional()
	assert(entries == 0)
	update._on_response(HTTPRequest.RESULT_TIMEOUT, 200, [], body)
	update._on_response(HTTPRequest.RESULT_SUCCESS, 404, [], body)
	update._on_response(HTTPRequest.RESULT_SUCCESS, 200, [], "{}".to_utf8_buffer())
	update._continue_if_optional()
	assert(entries == 0 and update._retry.visible and not update._skip.visible)
	data.apk = "DP-test.apk"
	data.minVersionCode = local
	update._on_response(HTTPRequest.RESULT_SUCCESS, 200, [], JSON.stringify(data).to_utf8_buffer())
	assert(entries == 0 and update._skip.visible)
	update._continue_if_optional()
	assert(entries == 1)
	data.versionCode = local
	update._on_response(HTTPRequest.RESULT_SUCCESS, 200, [], JSON.stringify(data).to_utf8_buffer())
	assert(entries == 2)
	print("ANDROID UPDATE PASS")
	get_tree().quit()

extends VBoxContainer

signal allowed
signal checking
signal decision_needed

const SITE := "https://hjxpj.win"
const Style := preload("res://scripts/ui/Lounge.gd")
var _request := HTTPRequest.new()
var _title := Style.label("", 26, Style.GOLD)
var _notice := Style.label("", 16, Style.IVORY)
var _download := Style.action("下载更新", _open_download, true)
var _skip := Style.action("稍后", _continue_if_optional)
var _retry := Style.action("重新检查", check)
var _release := {}


static func _valid_code(value: Variant) -> bool:
	return typeof(value) in [TYPE_FLOAT, TYPE_INT] and value >= 0 and value <= 2100000000 and value == floor(value)


static func parse_release(body: PackedByteArray, installed: int) -> Dictionary:
	var json := JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	var code = data.get("versionCode")
	var minimum = data.get("minVersionCode", 0)
	if not _valid_code(code) or code == 0 or not _valid_code(minimum) or minimum > code:
		return {}
	if installed >= code:
		return {"current": true}
	var title = data.get("versionName")
	var apk = data.get("apk")
	if not title is String or title.strip_edges().is_empty() or title.length() > 40:
		return {}
	if not apk is String or apk.length() > 100 or not apk.is_valid_filename() or not apk.begins_with("DP-") or not apk.ends_with(".apk"):
		return {}
	return {
		"name": title, "required": installed < minimum,
		"url": "%s/downloads/%s?build=%d" % [SITE, apk.uri_encode(), int(code)]
	}


func _ready() -> void:
	custom_minimum_size.x = 354
	add_theme_constant_override("separation", 16)
	for label in [_title, _notice]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(label)
	add_child(_download)
	add_child(_skip)
	add_child(_retry)
	add_child(Style.button("退出游戏", "", get_tree().quit, 16, Style.MUTED))
	_request.timeout = 6.0
	_request.body_size_limit = 8192
	_request.max_redirects = 0
	_request.request_completed.connect(_on_response)
	add_child(_request)


func check() -> void:
	checking.emit()
	_release = {}
	_title.text = "检查更新…"
	_notice.text = ""
	_download.hide()
	_skip.hide()
	_retry.hide()
	if _request.request(SITE + "/android.json", ["Cache-Control: no-cache"]) != OK:
		_failed()


func _on_response(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_release = {}
	if result == HTTPRequest.RESULT_SUCCESS and status == 200:
		_release = parse_release(body, ProjectSettings.get_setting("application/config/apk_version_code"))
	if _release.is_empty():
		_failed()
	elif _release.get("current", false):
		allowed.emit()
	else:
		decision_needed.emit()
		_download.show()
		_skip.visible = not _release.required
		_retry.visible = _release.required
		_title.text = "请更新后继续" if _release.required else "新版本"
		_notice.text = "%s" % _release.name


func _failed() -> void:
	decision_needed.emit()
	_title.text = "检查更新失败"
	_notice.text = ""
	_download.hide()
	_skip.hide()
	_retry.show()


func _continue_if_optional() -> void:
	if _release.get("required", true) == false:
		allowed.emit()


func _open_download() -> void:
	if OS.shell_open(_release.url) != OK:
		_notice.text = "无法打开浏览器，请访问 hjxpj.win 下载。"

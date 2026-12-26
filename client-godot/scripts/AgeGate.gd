extends Control

const Style := preload("res://scripts/ui/Lounge.gd")
var birth := LineEdit.new()
var notice := Style.label("", 14, Style.GOLD)
var submit := Style.action("确认年龄 · Weiter", _verify, true)

const MAIN := "res://scenes/Main.tscn"
var _updates_checked := false
var _art := preload("res://scripts/ui/LaunchArt.gd").new()
var _form := VBoxContainer.new()
var _panel := CenterContainer.new()
var _progress := Style.label("", 15, Style.GOLD)
var _switch := Style.button("切换账号", "swap", NetworkClient.cancel_login_restore)
var _retry := Style.action("重新加载", _enter_game, true)

# Only signed-out players need to enter a date. Never persist it.
static func status(value: String, today: Dictionary) -> String:
	if value.length() != 8 or not value.is_valid_int() or value.left(1) in ["+", "-"]:
		return "invalid"
	var y := int(value.left(4))
	var m := int(value.substr(4, 2))
	var d := int(value.right(2))
	var days := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	if y % 4 == 0 and (y % 100 != 0 or y % 400 == 0):
		days[1] = 29
	if y < 1900 or m < 1 or m > 12 or d < 1 or d > days[m-1]:
		return "invalid"
	var now := int(today.year) * 10000 + int(today.month) * 100 + int(today.day)
	if int(value) > now:
		return "invalid"
	return "adult" if int(value) <= now - 180000 else "minor"


func _ready() -> void:
	var base := ColorRect.new()
	base.color = _art.BASE
	base.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(base)
	add_child(_art)
	_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_art.add_child(_progress)
	_progress.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	_progress.anchor_top = 0.8
	_progress.anchor_bottom = 0.8
	_progress.offset_top = 0
	_progress.offset_bottom = 30
	_art.add_child(_switch)
	_switch.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	_switch.anchor_top = 0.85
	_switch.anchor_bottom = 0.85
	_switch.offset_top = 0
	_switch.offset_bottom = 48
	_switch.hide()
	var version := Style.label("V  " + str(ProjectSettings.get_setting("application/config/version")), 12, Style.MUTED)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_art.add_child(version)
	version.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	version.offset_top = -76
	version.offset_bottom = -46
	var frame := preload("res://scripts/ui/KeyboardFrame.gd").new()
	frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	frame.extra_below = 115
	frame.item_rect_changed.connect(func(): _art.position.y = frame.position.y)
	add_child(frame)
	frame.add_child(_panel)
	frame.add_theme_constant_override("margin_top", roundi(size.y * 0.36))
	resized.connect(func(): frame.add_theme_constant_override("margin_top", roundi(size.y * 0.36)))
	_form.custom_minimum_size.x = 354
	_form.add_theme_constant_override("separation", 10)
	_panel.add_child(_form)
	_retry.hide()
	_retry.custom_minimum_size.x = 300
	_panel.add_child(_retry)
	for item in [Style.label("18+", 28, Style.GOLD), Style.label("出生日期 · Geburtsdatum", 17)]:
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_form.add_child(item)
	Style.input(birth)
	birth.placeholder_text = "YYYYMMDD"
	birth.alignment = HORIZONTAL_ALIGNMENT_CENTER
	birth.custom_minimum_size.y = 54
	birth.max_length = 8
	birth.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	birth.text_submitted.connect(func(_value: String): _verify())
	_form.add_child(birth)
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.text = "不保存出生日期 · Keine Speicherung"
	_form.add_child(notice)
	_form.add_child(submit)
	_form.add_child(Style.button("隐私政策 · Datenschutz", "", func(): OS.shell_open("https://hjxpj.win/privacy/"), 15, Style.MUTED))

	_panel.hide()
	_start.call_deferred()


func _busy(message: String) -> void:
	_panel.hide()
	_art.fold(false)
	_art.busy = true
	_progress.text = message


func _present() -> void:
	_art.busy = false
	_progress.text = ""
	_art.fold(true)
	_panel.show()
	_panel.modulate.a = 0
	create_tween().tween_property(_panel, "modulate:a", 1.0, 0.28).set_delay(0.18)


func _start() -> void:
	if NetworkClient.account.is_empty() and not NetworkClient.has_saved_login():
		await get_tree().create_timer(0.68).timeout
		_present()
	else:
		_form.hide()
		_after_update(_restore_login if NetworkClient.account.is_empty() else _enter_game)


func _restore_login() -> void:
	_busy("登录中…")
	_switch.show()
	var retry := func(_reason: String): _progress.text = "重连中…"
	NetworkClient.disconnected_from_server.connect(retry)
	NetworkClient.connect_to(AppSettings.server_url)
	# Both cancellation and an expired session end restoration without an account.
	if NetworkClient.is_restoring_login():
		await NetworkClient.restoring_login
	NetworkClient.disconnected_from_server.disconnect(retry)
	_switch.hide()
	if NetworkClient.account.is_empty():
		_form.show()
		_present()
	else:
		_enter_game()


func _verify() -> void:
	if submit.disabled:
		return
	var result := status(birth.text, Time.get_date_dict_from_system())
	birth.clear()
	birth.release_focus()
	DisplayServer.virtual_keyboard_hide()
	if result == "invalid":
		notice.text = "日期无效 · Ungültiges Datum"
		return
	submit.disabled = true
	birth.editable = false
	if result == "minor":
		notice.text = "仅限成人 · Ab 18 Jahren"
		return
	_after_update(_enter_game)


func _after_update(next: Callable) -> void:
	if not _updates_checked and OS.has_feature("android") and OS.has_feature("direct_apk"):
		_form.hide()
		var updates := preload("res://scripts/AndroidUpdate.gd").new()
		_panel.add_child(updates)
		updates.checking.connect(func(): _busy("检查更新…"))
		updates.decision_needed.connect(_present)
		updates.check()
		await updates.allowed
		updates.queue_free()
		_updates_checked = true
	next.call()


func _enter_game() -> void:
	_form.hide()
	_retry.hide()
	_busy("加载中…")
	var loading := ResourceLoader.load_threaded_request(MAIN) == OK
	while _art.elapsed < 1.15 or _art.compact > 0.01:
		await get_tree().process_frame
	if loading:
		while ResourceLoader.load_threaded_get_status(MAIN) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		var scene := ResourceLoader.load_threaded_get(MAIN) as PackedScene
		var root := get_tree().root
		if scene and get_tree().change_scene_to_packed(scene) == OK:
			_art.uncover(root)
			return
	_art.busy = false
	_progress.text = "加载失败"
	_retry.show()
	_panel.show()
	_panel.modulate.a = 1

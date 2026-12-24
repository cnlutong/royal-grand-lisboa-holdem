extends Control

const Style := preload("res://scripts/ui/Lounge.gd")
var birth := LineEdit.new()
var notice := Style.label("", 14, Style.GOLD)
var submit := Style.action("确认年龄 · Weiter", _verify, true)

var _updates_checked := false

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
	var bg := ColorRect.new()
	bg.color = UiTheme.BG_DARK
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	var frame := preload("res://scripts/ui/KeyboardFrame.gd").new()
	frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	frame.extra_below = 115
	add_child(frame)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	frame.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 354
	box.add_theme_constant_override("separation", 16)
	center.add_child(box)
	for item in [Style.label("♠   18+", 48, Style.GOLD), Style.label("仅限年满 18 周岁者", 26), Style.label("Nur für Erwachsene ab 18 Jahren", 17), Style.label("出生日期 · Geburtsdatum", 16, Style.MUTED)]:
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(item)
	Style.input(birth)
	birth.placeholder_text = "YYYYMMDD  ·  年月日"
	birth.alignment = HORIZONTAL_ALIGNMENT_CENTER
	birth.custom_minimum_size.y = 54
	birth.max_length = 8
	birth.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	birth.text_submitted.connect(func(_value: String): _verify())
	box.add_child(birth)
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.text = "仅在本机核对，不保存出生日期。\nLokale Prüfung ohne Speicherung."
	box.add_child(notice)
	box.add_child(submit)
	box.add_child(Style.button("隐私政策 · Datenschutz", "", func(): OS.shell_open("https://hjxpj.win/privacy/"), 15, Style.MUTED))

	if not NetworkClient.account.is_empty():
		box.hide()
		_after_update.call_deferred(_enter_game)
	elif NetworkClient.has_saved_login():
		box.hide()
		_after_update.call_deferred(_restore_login)


func _restore_login() -> void:
	var form := birth.get_parent()
	var waiting := VBoxContainer.new()
	waiting.add_theme_constant_override("separation", 20)
	form.get_parent().add_child(waiting)
	var progress := Style.label("正在恢复登录…", 16, Style.GOLD)
	progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	waiting.add_child(progress)
	waiting.add_child(Style.action("切换账号", NetworkClient.cancel_login_restore))
	var retry := func(_reason: String): progress.text = "暂时无法连接，正在重试…"
	NetworkClient.disconnected_from_server.connect(retry)
	NetworkClient.connect_to(AppSettings.server_url)
	# Both cancellation and an expired session end restoration without an account.
	if NetworkClient.is_restoring_login():
		await NetworkClient.restoring_login
	NetworkClient.disconnected_from_server.disconnect(retry)
	waiting.queue_free()
	if NetworkClient.account.is_empty():
		form.show()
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
		notice.text = "请输入有效日期，格式为年、月、日。\nBitte Datum als JJJJMMTT eingeben."
		return
	submit.disabled = true
	birth.editable = false
	if result == "minor":
		notice.text = "未满 18 周岁，无法进入游戏。\nKein Zugang unter 18 Jahren."
		return
	_after_update(_enter_game)


func _after_update(next: Callable) -> void:
	if not _updates_checked and OS.has_feature("android") and OS.has_feature("direct_apk"):
		var form := birth.get_parent()
		form.hide()
		var updates := preload("res://scripts/AndroidUpdate.gd").new()
		form.get_parent().add_child(updates)
		updates.check()
		await updates.allowed
		updates.queue_free()
		_updates_checked = true
	next.call()


func _enter_game() -> void:
	get_tree().change_scene_to_file("res://scenes/Main.tscn")

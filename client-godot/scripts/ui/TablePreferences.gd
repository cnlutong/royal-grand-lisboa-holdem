extends VBoxContainer
## Per account, next creation only. Never rewrite a joined table or a saved plan.
const Style := preload("res://scripts/ui/Lounge.gd")
const FEATURES := {"fast":"fastPaceV1", "character":"characterStyleV1"}
var _owner := AppSettings.session_owner
var _choices := {}
var _notice := Style.label("",13,Style.MUTED)
var _error := false


static func _path(owner: String) -> String:
	return "user://table_defaults_%s.cfg" % owner.sha256_text()


static func read(owner: String) -> Dictionary:
	var cfg := ConfigFile.new()
	var result := {}
	if owner.is_empty() or cfg.load(_path(owner)) != OK: return result
	for key in FEATURES:
		if not cfg.has_section_key("defaults",key): continue
		var value = cfg.get_value("defaults",key)
		if value is bool: result[key] = value
	return result


static func apply(owner: String, plan: Dictionary) -> void:
	var prefs := read(owner)
	# Until a preference is set, preserve the existing last-used selection.
	if plan.has("paceMode") and prefs.has("fast"):
		plan.paceMode = "fast" if prefs.fast and NetworkClient.supports(FEATURES.fast) else "normal"
	if prefs.get("character",false) and NetworkClient.supports(FEATURES.character):
		plan.style = "character"
	elif prefs.has("character") and plan.style == "character":
		plan.style = "random"


func _init(show_heading := true) -> void:
	name = "TablePreferences"
	add_theme_constant_override("separation",3)
	var heading := Style.label("开桌偏好",14,Style.GOLD)
	heading.custom_minimum_size.y = 36
	heading.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	heading.visible = show_heading
	add_child(heading)
	var prefs := read(_owner)
	for key in FEATURES:
		var fast: bool = key == "fast"
		var title := "极速模式" if fast else "七人角色牌风"
		var button := Style.switch_row(self,title,prefs.get(key,false))
		button.disabled = _owner.is_empty()
		_choices[key] = button
		button.toggled.connect(_save.bind(key))
		var hint := Style.label("跳过演出，行动更快。原声和思考时间不变。" if fast else "每位角色都有自己的打法，难度可另选。",13,Style.MUTED)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(hint)
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.custom_minimum_size.y = 34
	_notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_notice)
	NetworkClient.capabilities_changed.connect(_refresh)
	_refresh()


func _save(on: bool, key: String) -> void:
	var prefs := read(_owner)
	var cfg := ConfigFile.new()
	for id in prefs: cfg.set_value("defaults",id,prefs[id])
	cfg.set_value("defaults",key,on)
	_error = _owner.is_empty() or _owner != AppSettings.session_owner or cfg.save(_path(_owner)) != OK
	if _error: _choices[key].set_pressed_no_signal(not on)
	_refresh()


func _refresh() -> void:
	var missing := PackedStringArray()
	for key in _choices:
		var button: Button = _choices[key]
		button.accessibility_name = button.text + ("，已开启" if button.button_pressed else "，已关闭")
		if button.button_pressed and not NetworkClient.supports(FEATURES[key]):
			missing.append(button.text)
	_notice.text = "快速开始和建房时默认选用，本桌不变。"
	if not missing.is_empty():
		_notice.text = "已保存。当前服务器暂不支持" + "、".join(missing) + "。"
	if _owner.is_empty(): _notice.text = "登录后可保存开桌偏好。"
	if _error: _notice.text = "未能保存，请重新打开设置后重试。"
	_notice.add_theme_color_override("font_color",Style.MUTED if missing.is_empty() and not _error else Style.GOLD)

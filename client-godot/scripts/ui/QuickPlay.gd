extends VBoxContainer

const Defaults := preload("res://scripts/ui/TablePreferences.gd")
const Style := preload("res://scripts/ui/Lounge.gd")
const Page := preload("res://scripts/ui/CinemaPage.gd")
const Pace := preload("res://scripts/ui/PaceChoice.gd")
const SIZES := [2, 4, 6, 9]
const TITLES := ["2 人", "4 人", "6 人", "9 人"]
const DEFAULT := {"seats": 4, "level": "normal", "style": "random", "paceMode": "normal"}

var selection := DEFAULT.duplicate()
var saved: Array[Dictionary] = []
var _path: String
var _choices := {}
var _pace: Pace
var _busy := false
var _saved_list := VBoxContainer.new()
var _save := Style.button("", "", _toggle_saved)
var _hint := Style.help_text()
var _start := Style.action("开始练习", Callable(), true, "play")


func setup(page: Page, account_key: String, launch: Callable) -> void:
	_path = "user://quick_play_%s.cfg" % account_key.sha256_text()
	_load_plans()
	Defaults.apply(account_key,selection)
	page.prepare_form()
	page.body.add_child(self)
	add_theme_constant_override("separation", 10)
	add_child(Style.label("牌桌人数", 14, Style.GOLD))
	_choices.seats = Style.form_options(self, "", TITLES, SIZES.find(selection.seats),
		func(i): _change("seats", SIZES[i]))
	add_child(Style.label("牌桌节奏",14,Style.GOLD))
	_pace = Pace.new(selection.paceMode)
	_pace.row.get_child(0).hide()
	add_child(_pace)
	_pace.selected.connect(func(mode): _change("paceMode",mode))
	NetworkClient.capabilities_changed.connect(_refresh)
	_bot_options("level", "对手难度", Characters.BOT_LEVELS)
	add_child(Style.label("对手牌风", 14, Style.GOLD))
	var styles := preload("res://scripts/ui/BotStyleChoice.gd").new(self,selection.style)
	_choices.style = styles
	styles.selected.connect(func(id): _change("style",id))
	_save.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_save.add_theme_font_size_override("font_size",14)
	_save.custom_minimum_size = Vector2(80,44)
	page.header.add_child(_save)
	_save.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT,PRESET_MODE_MINSIZE)
	add_child(_saved_list)
	page.footer.add_child(_hint)
	page.footer.add_child(_start)
	_start.pressed.connect(func():
		if _busy or _start.disabled: return
		_busy = true
		page.back.disabled = true
		_save.disabled = true
		page.scroll.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		_start.disabled = true
		_start.get_meta("caption").text = "正在开局…"
		await launch.call(payload())
		if is_instance_valid(page):
			page.scroll.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
			page.back.disabled = false
			_save.disabled = false
			_busy = false
			_refresh())
	_refresh()


func _bot_options(key: String, title: String, options: Array) -> void:
	add_child(Style.label(title, 14, Style.GOLD))
	var names := options.map(func(item): return item.label)
	_choices[key] = Style.form_options(self, "", names, _index(options, selection[key]),
		func(i): _change(key, options[i].id))


func _index(options: Array, id: Variant) -> int:
	return options.find_custom(func(item): return item.id == id)


func _normalize(plan: Variant) -> Dictionary:
	if not plan is Dictionary: return {}
	var item: Dictionary = plan.duplicate()
	if not item.has("paceMode"): item.paceMode = "normal"
	if item.size() == 4 and item.get("seats") in SIZES and item.paceMode in Pace.MODES \
		and _index(Characters.BOT_LEVELS, item.get("level")) >= 0 \
		and _index(Characters.BOT_STYLES, item.get("style")) >= 0:
		return item
	return {}


func _load_plans() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(_path) != OK:
		return
	var last := _normalize(cfg.get_value("quick", "last", {}))
	if not last.is_empty():
		selection = last.duplicate()
	var plans = cfg.get_value("quick", "saved", [])
	if plans is Array:
		for plan in plans:
			var item := _normalize(plan)
			if not item.is_empty() and not saved.has(item):
				saved.append(item)


func _persist() -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("quick", "last", selection)
	cfg.set_value("quick", "saved", saved)
	return cfg.save(_path) == OK


func _change(key: String, value: Variant) -> void:
	selection[key] = value
	_refresh(_persist())


func _select(plan: Dictionary) -> void:
	selection = plan.duplicate()
	_pace.choose(selection.paceMode)
	_choices.seats.get_child(SIZES.find(plan.seats)).button_pressed = true
	_choices.level.get_child(_index(Characters.BOT_LEVELS, plan.level)).button_pressed = true
	_choices.style.choose(plan.style)
	_refresh(_persist())


func _toggle_saved() -> void:
	var previous := saved.duplicate()
	if saved.has(selection):
		saved.erase(selection)
	else:
		saved.push_front(selection.duplicate())
	var ok := _persist()
	if not ok:
		saved = previous
	_refresh(ok)


func _title(plan: Dictionary) -> String:
	return "%s · %s · %s · %s" % [Pace.title(plan.paceMode), TITLES[SIZES.find(plan.seats)],
		Characters.bot_level_label(plan.level), Characters.bot_style_label(plan.style)]


func _refresh(stored := true) -> void:
	_save.text = "移除方案" if saved.has(selection) else "保存方案"
	var blocked: bool = selection.paceMode == "fast" and not NetworkClient.supports("fastPaceV1")
	var unsupported: bool = selection.style == "character" and not NetworkClient.supports("characterStyleV1")
	_start.disabled = blocked or unsupported or _busy
	_start.modulate.a = .5 if _start.disabled else 1.0
	_hint.text = "%s · 2,000 筹码 · 盲注 10/20 · 不扣刀乐" % Pace.title(selection.paceMode)
	if unsupported or blocked: _hint.text = "请更换不可用的选项"
	_hint.modulate = Color.WHITE
	if not stored:
		_hint.text = "保存失败，请检查存储空间"
		_hint.modulate = Color("#ff8078")
	_start.accessibility_name = "开始练习 · " + _title(selection)
	_start.get_meta("caption").text = "开始练习" if not _busy else "正在开局…"
	for child in _saved_list.get_children():
		_saved_list.remove_child(child)
		child.queue_free()
	if saved.is_empty():
		return
	_saved_list.add_child(Style.label("我的方案", 14, Style.GOLD))
	for plan in saved:
		var active := plan == selection
		var button := Style.button(_title(plan), "", _select.bind(plan), 16,
			Style.GOLD if active else Style.IVORY)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_stylebox_override("normal", UiTheme.make_panel(
			Style.SELECTED if active else Style.SURFACE, Style.GOLD if active else Style.OPTION_EDGE, 5, 1, 0, 0))
		_saved_list.add_child(button)


func payload() -> Dictionary:
	return {
		"playerName": AppSettings.player_name,
		"avatarId": AppSettings.avatar_id,
		"characterId": AppSettings.character_id,
		"config": {
			"maxPlayers": selection.seats,
			"initialChips": 2000,
			"smallBlind": 10,
			"bigBlind": 20,
			"ante": 0,
			"turnSeconds": 30,
			"paceMode": selection.paceMode,
			"nextHandSeconds": 3 if selection.paceMode == "fast" else 5,
		},
		"bots": selection.seats - 1,
		"botLevel": selection.level,
		"botStyle": selection.style,
	}

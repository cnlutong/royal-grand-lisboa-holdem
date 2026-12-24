extends VBoxContainer

const Style := preload("res://scripts/ui/Lounge.gd")
const Page := preload("res://scripts/ui/CinemaPage.gd")
const SIZES := [2, 4, 6, 9]
const TITLES := ["1V1", "4 人局", "6 人局", "9 人局"]
const DEFAULT := {"seats": 4, "level": "normal", "style": "random"}

var selection := DEFAULT.duplicate()
var saved: Array[Dictionary] = []
var _path: String
var _choices := {}
var _saved_list := VBoxContainer.new()
var _save := Style.button("", "", _toggle_saved)
var _hint := Style.label("", 14, Style.MUTED)
var _start := Style.action("一键开始", Callable(), true, "play")


func setup(page: Page, account_key: String, launch: Callable) -> void:
	_path = "user://quick_play_%s.cfg" % account_key.sha256_text()
	_load_plans()
	page.body.add_child(self)
	add_theme_constant_override("separation", 10)
	add_child(Style.label("选择人数", 14, Style.GOLD))
	_choices.seats = Style.options(self, "", TITLES, SIZES.find(selection.seats),
		func(i): _change("seats", SIZES[i]))
	_bot_options("level", "人机难度", Characters.BOT_LEVELS)
	_bot_options("style", "人机类型", Characters.BOT_STYLES)
	add_child(_save)
	add_child(_saved_list)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.footer.add_child(_hint)
	page.footer.add_child(_start)
	_start.pressed.connect(func():
		page.back.disabled = true
		page.scroll.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		_start.disabled = true
		_start.get_meta("caption").text = "正在开局…"
		await launch.call(payload())
		if is_instance_valid(page):
			page.scroll.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
			page.back.disabled = false
			_start.disabled = false
			_refresh())
	_refresh()


func _bot_options(key: String, title: String, options: Array) -> void:
	add_child(Style.label(title, 14, Style.GOLD))
	var names := options.map(func(item): return item.label)
	_choices[key] = Style.options(self, "", names, _index(options, selection[key]),
		func(i): _change(key, options[i].id))


func _index(options: Array, id: Variant) -> int:
	return options.find_custom(func(item): return item.id == id)


func _valid(plan: Variant) -> bool:
	return plan is Dictionary and plan.size() == 3 and plan.get("seats") in SIZES \
		and _index(Characters.BOT_LEVELS, plan.get("level")) >= 0 \
		and _index(Characters.BOT_STYLES, plan.get("style")) >= 0


func _load_plans() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(_path) != OK:
		return
	var last = cfg.get_value("quick", "last", {})
	if _valid(last):
		selection = last.duplicate()
	var plans = cfg.get_value("quick", "saved", [])
	if plans is Array:
		for plan in plans:
			if _valid(plan) and not saved.has(plan):
				saved.append(plan)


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
	_choices.seats.get_child(SIZES.find(plan.seats)).button_pressed = true
	_choices.level.get_child(_index(Characters.BOT_LEVELS, plan.level)).button_pressed = true
	_choices.style.get_child(_index(Characters.BOT_STYLES, plan.style)).button_pressed = true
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
	return "%s · %s · %s" % [TITLES[SIZES.find(plan.seats)],
		Characters.bot_level_label(plan.level), Characters.bot_style_label(plan.style)]


func _refresh(stored := true) -> void:
	_save.text = "从我的方案移除" if saved.has(selection) else "保存为快速开始方案"
	_hint.text = "你和 %d 名人机 · 2,000 筹码 · 盲注 10/20\n练习不影响刀乐余额" % (selection.seats - 1)
	_hint.modulate = Color.WHITE
	if not stored:
		_hint.text = "本机保存失败，请检查存储空间后重试"
		_hint.modulate = Color("#ff8078")
	_start.accessibility_name = "一键开始 · " + _title(selection)
	_start.get_meta("caption").text = _start.accessibility_name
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
		button.add_theme_stylebox_override("normal", UiTheme.make_panel(
			Style.SELECTED if active else Style.SURFACE, Style.GOLD if active else Style.LINE, 5, 1, 0, 0))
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
			"nextHandSeconds": 5,
		},
		"bots": selection.seats - 1,
		"botLevel": selection.level,
		"botStyle": selection.style,
	}

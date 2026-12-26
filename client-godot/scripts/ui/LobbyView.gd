class_name LobbyView
extends Control

const AccountPages := preload("res://scripts/ui/AccountPages.gd")
const SettingsPages := preload("res://scripts/ui/SettingsPages.gd")
const Navigation := preload("res://scripts/ui/BottomNavigation.gd")
const Defaults := preload("res://scripts/ui/TablePreferences.gd")
const Style := preload("res://scripts/ui/Lounge.gd")
const Forms := preload("res://scripts/ui/RoomForms.gd")
signal entered_room(animate: bool)
signal back_to_home_requested
signal toast_requested(msg: String, is_error: bool)

var before_create: Callable
var _pad: MarginContainer
var _name_edit: LineEdit
var _avatar_badge: AvatarBadge
var _options: HBoxContainer
var _art := preload("res://scripts/ui/CinemaArt.gd").new()
var _stage := preload("res://scripts/ui/CinemaStage.gd").new(_art)
var _swipe_origin := Vector2.ZERO
var _swipe_peak := 0.0
var _nameplate := VBoxContainer.new()
var _count := Style.label("",14,Style.MUTED)
var _save: Button
var _saving := false
var _hero_title_lbl: Label
var _hero_name_lbl: Label
var _action_badge_lbl: Label
var _hero_dragging: bool = false
var _fighter_tiles: Array[Button] = []

var _sheet: BottomSheet

# Create room presets
var _selected_char: int = 0
var _selected_avatar: Variant = 0
var _cfg_chips: int = 2000
var _cfg_blind_idx: int = 1
var _cfg_ante: int = 0
var _cfg_seats: int = 6
var _cfg_bots: int = 3
var _cfg_timer: int = 30
var _cfg_interval := 5
var _cfg_pace := "normal"
var _interval_manual := false
var _cfg_bot_level: String = "normal"
var _cfg_bot_style: String = "random"
var _style_owner := ""

const CHIPS_OPTS := [1000, 2000, 5000, 10000]
const BLIND_OPTS := [
	{"sb": 5, "bb": 10},
	{"sb": 10, "bb": 20},
	{"sb": 25, "bb": 50},
	{"sb": 50, "bb": 100},
]
const ANTE_OPTS := [0, 5, 10, 20]
const SEAT_OPTS := [2, 6, 8, 9]
const INTERVAL_OPTS := [3, 5, 8, 10, 15]
const TIMER_OPTS := [0, 20, 30, 45, 60]
const BOT_OPTS := [0, 1, 2, 3, 5, 8]


func bind_sheet(sheet: BottomSheet) -> void:
	_sheet = sheet


var _safe_left: int = 14
var _safe_right: int = 14


func apply_safe_insets(top_pad: int, bottom_pad: int, left_pad: int, right_pad: int) -> void:
	_safe_left = maxi(Style.EDGE, left_pad + 12)
	_safe_right = maxi(Style.EDGE, right_pad + 12)
	if _pad == null:
		return
	_pad.add_theme_constant_override("margin_top", maxi(23, top_pad + 6))
	_pad.add_theme_constant_override("margin_bottom", Navigation.content_margin(bottom_pad))
	_update_side_padding()


func _update_side_padding() -> void:
	if _pad == null:
		return
	var w := size.x if size.x > 60.0 else get_viewport_rect().size.x
	var min_side := maxi(_safe_left, _safe_right)
	var side := UiTheme.centered_side_pad(w, min_side, 520.0)
	_pad.add_theme_constant_override("margin_left", maxi(_safe_left, side))
	_pad.add_theme_constant_override("margin_right", maxi(_safe_right, side))


func open_create_room_sheet() -> void:
	_selected_char = AppSettings.character_id
	_selected_avatar = AppSettings.avatar_id
	if _style_owner != AppSettings.session_owner:
		_style_owner = AppSettings.session_owner
		_cfg_bot_style = "random"
	var plan := {"paceMode":"normal","style":_cfg_bot_style}
	Defaults.apply(AppSettings.session_owner,plan)
	_cfg_pace = plan.paceMode
	_cfg_bot_style = plan.style
	_interval_manual = false
	_cfg_interval = 3 if _cfg_pace == "fast" else 5
	Forms.create(_sheet.open_page("创建房间",0),self)


func open_join_room_sheet() -> void:
	_selected_char = AppSettings.character_id
	_selected_avatar = AppSettings.avatar_id
	Forms.join(_sheet.open_page("加入房间",1),self)


func open_server_config_sheet(return_to := Callable()) -> void:
	SettingsPages.server(_sheet,return_to)


func sync_name() -> void:
	_name_edit.text = AppSettings.player_name


func on_entered_lobby() -> void:
	Style.Motion.reveal(_pad,18)
	_hero_dragging = false
	_nameplate.position.x = 0
	sync_name()
	_selected_char = AppSettings.character_id
	_selected_avatar = AppSettings.avatar_id
	if _avatar_badge:
		_avatar_badge.set_avatar(_selected_avatar, 44.0, false)
	_select_fighter(_selected_char, false)
	_stage.introduce()
	_refresh_connection_ui()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_selected_char = AppSettings.character_id
	_selected_avatar = AppSettings.avatar_id
	_build_ui()
	_connect_signals()
	resized.connect(_update_side_padding)
	_update_side_padding()
	_select_fighter(_selected_char, false)
	_refresh_connection_ui()

	if not AppSettings.server_url.is_empty() and not NetworkClient.is_ws_connected():
		NetworkClient.connect_to(AppSettings.server_url)


func _connect_signals() -> void:
	NetworkClient.connected_to_server.connect(_refresh_connection_ui)
	NetworkClient.disconnected_from_server.connect(func(_r: String): _refresh_connection_ui())
	NetworkClient.lan_server_discovered.connect(_on_lan_discovered)
	GameState.room_left.connect(_refresh_connection_ui)


func _build_ui() -> void:
	add_child(_art)
	var frame := preload("res://scripts/ui/KeyboardFrame.gd").new()
	# Leave the save button reachable below the nickname.
	frame.extra_below = 78.0
	_pad = frame
	_pad.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_pad)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation",16)
	_pad.add_child(page)
	var header := HBoxContainer.new()
	page.add_child(header)
	header.add_child(Style.button("角色馆","back",go_back,19,Style.IVORY))
	_count.size_flags_horizontal = SIZE_EXPAND_FILL
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(_count)
	page.add_child(_stage)
	_stage.gui_input.connect(_on_stage_gui_input)
	var info := _nameplate
	info.mouse_filter = MOUSE_FILTER_IGNORE
	info.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	info.offset_top = -86
	info.add_theme_constant_override("separation",0)
	_stage.add_child(info)
	_hero_title_lbl = Style.label("",16,Style.GOLD)
	_hero_name_lbl = Style.label("",52,Style.IVORY,UiTheme.font_brush())
	info.add_child(_hero_title_lbl)
	info.add_child(_hero_name_lbl)
	_action_badge_lbl = Style.label("",13,Style.GOLD)
	_action_badge_lbl.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_action_badge_lbl.offset_left = -290
	_action_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stage.add_child(_action_badge_lbl)
	_options = Style.options(page,"",["人物介绍","图鉴","神态","演出","台词"],2,func(i):
		match i:
			0: _open_biography()
			1: _on_cycle_stance()
			2: _on_cycle_expression()
			3: _on_cycle_performance()
			4: _audition()
	)
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation",6)
	page.add_child(tiles)
	for fighter in Characters.FIGHTERS:
		var id := int(fighter.id)
		var b := Button.new()
		Style.Motion.bind_press(b,b)
		b.mouse_filter = MOUSE_FILTER_PASS
		b.accessibility_name = fighter.name
		b.custom_minimum_size = Vector2(0,76)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.pressed.connect(_select_fighter.bind(id,true))
		tiles.add_child(b)
		var image := TextureRect.new()
		image.texture = _art.portrait(id)
		image.mouse_filter = MOUSE_FILTER_IGNORE
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		image.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		image.set_offsets_preset(PRESET_FULL_RECT,PRESET_MODE_MINSIZE,2)
		b.add_child(image)
		var caption := Style.label(fighter.name,12,Style.IVORY)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
		caption.offset_top = -22
		caption.mouse_filter = MOUSE_FILTER_IGNORE
		caption.add_theme_stylebox_override("normal",UiTheme.make_panel(Color("#06110fcb"),Color.TRANSPARENT,2,0,0,0))
		b.add_child(caption)
		_fighter_tiles.append(b)
	_stage.timer.timeout.connect(func(): _action_badge_lbl.text = "")
	var profile := HBoxContainer.new()
	profile.add_theme_constant_override("separation",10)
	page.add_child(profile)
	var avatar := Style.button("","",_open_avatar_sheet)
	avatar.accessibility_name = "合成头像"
	_avatar_badge = AvatarBadge.new(_selected_avatar,44)
	avatar.add_child(_avatar_badge)
	profile.add_child(avatar)
	_name_edit = LineEdit.new()
	_name_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	_name_edit.max_length = 16
	_name_edit.placeholder_text = "输入昵称"
	_name_edit.expand_to_text_length = false
	Style.input(_name_edit)
	_name_edit.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	profile.add_child(_name_edit)
	_name_edit.accessibility_name = "编辑昵称"
	var edit := Style.button("合成头像","swap",_open_avatar_sheet,14,Style.MUTED)
	edit.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	profile.add_child(edit)
	_save = Style.action("保存形象",_commit,true)
	page.add_child(_save)


func _commit() -> void:
	if _saving:
		return
	_saving = true
	_pad.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_refresh_connection_ui()
	_save.get_meta("caption").text = "保存中…"
	var saved := await _save_changes()
	_saving = false
	_pad.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_refresh_connection_ui()
	_save.get_meta("caption").text = "保存形象"
	if saved and visible:
		back_to_home_requested.emit()


func _on_stage_gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and _hero_dragging:
		var travel: Vector2 = ev.position - _swipe_origin
		_swipe_peak = maxf(_swipe_peak,travel.length())
		if not Style.Motion.reduced():
			_nameplate.position.x = clampf(travel.x*.38,-20,32) if absf(travel.x) > absf(travel.y) else 0
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_swipe_peak = 0
			_swipe_origin = ev.position
			if _nameplate.has_meta(&"reveal_motion"):
				_nameplate.get_meta(&"reveal_motion").kill()
				_nameplate.modulate.a = 1
			_hero_dragging = true
		else:
			var delta_pos: Vector2 = ev.position - _swipe_origin
			var dx := delta_pos.x
			Style.Motion.channel(_nameplate,&"reveal_motion").tween_property(_nameplate,"position:x",0.0,.18)
			if _hero_dragging and absf(dx) > maxf(42,absf(delta_pos.y)):
				var step := 1 if dx < 0 else -1
				_select_fighter(wrapi(_selected_char + step,0,Characters.FIGHTERS.size()),true,step)
			elif _hero_dragging and maxf(_swipe_peak,delta_pos.length()) < 10:
				if CinemaCast.target == _stage:
					CinemaCast.dismiss_preview()
					_action_badge_lbl.text = ""
				else:
					_stage.select(_selected_char,true)
					_stage.introduce()
			_hero_dragging = false


func go_back() -> void:
	if _saving:
		return
	if CinemaCast.target == _stage or not _stage.timer.is_stopped():
		CinemaCast.dismiss_preview()
		_stage.timer.stop()
		AudioManager.stop_all_voices()
		_action_badge_lbl.text = ""
	else:
		back_to_home_requested.emit()


func _select_fighter(fid: int, play_fx: bool, direction := 0) -> void:
	if play_fx:
		var forward := direction > 0 if direction else fid > _selected_char
		Style.Motion.reveal(_nameplate,22 if forward else -18)
	_selected_char = fid
	_stage.select(fid,true)
	if play_fx: _stage.introduce()
	var fighter := Characters.get_fighter(fid)
	_hero_title_lbl.text = fighter.title
	_hero_name_lbl.text = fighter.name
	_action_badge_lbl.text = ""
	_count.text = "%02d　/　%02d" % [fid+1,_fighter_tiles.size()]
	for i in _fighter_tiles.size():
		var b := _fighter_tiles[i]
		b.modulate = Color.WHITE if i == fid else Color(.72,.72,.72)
		var border := Style.GOLD if i == fid else Color.TRANSPARENT
		for state in ["normal","hover","pressed","focus"]:
			b.add_theme_stylebox_override(state,UiTheme.make_panel(Color.TRANSPARENT,border,5,2,0,0))

	if play_fx:
		AudioManager.play_sfx("click")



func _open_biography() -> void:
	_stage.rest()
	AudioManager.stop_all_voices()
	_action_badge_lbl.text = ""
	var fighter := Characters.get_fighter(_selected_char)
	var body := _sheet.open_sheet("人物介绍", 410)
	body.add_child(Style.label("%s　·　%s" % [fighter.name, fighter.title], 24, Style.IVORY, UiTheme.font_cn()))
	body.add_child(Style.label(fighter.profile, 14, Style.MUTED))
	var lead := Style.label(fighter.tagline, 19, Style.GOLD, UiTheme.font_cn())
	lead.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(lead)
	for paragraph in fighter.story:
		var line := Style.label(paragraph, 16)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_theme_constant_override("line_spacing", 5)
		body.add_child(line)


func _audition() -> void:
	if not CinemaCast.has_actor(_selected_char): return
	_stage.rest()
	var bank: Dictionary = CinemaCast.cast[str(_selected_char)].voices
	var cue: String = CinemaCast.preview_bags.pick("voice"+str(_selected_char),bank.keys())
	var seconds := AudioManager.play_voice(_selected_char,cue)
	_action_badge_lbl.text = AudioManager.current_voice_text if seconds>0 else "请开启角色语音"
	_stage.timer.start(maxf(seconds,1.5))

func _on_cycle_stance() -> void:
	if CinemaCast.has_actor(_selected_char):
		var actor: Dictionary = CinemaCast.cast[str(_selected_char)]
		var key: String = CinemaCast.preview_bags.pick("art"+str(_selected_char),actor.art.keys())
		_stage.still(key)
		_action_badge_lbl.text = actor.art[key]
		return

func _on_cycle_expression() -> void:
	if CinemaCast.has_actor(_selected_char):
		var event: String = CinemaCast.preview_bags.pick("expression"+str(_selected_char),["D01","D02","D03","D05","T13","T14","T15","T16"])
		_action_badge_lbl.text = {"D01":"近景","D02":"待机","D03":"亮相","D05":"胜利","T13":"得意","T14":"惊讶","T15":"不悦","T16":"平复"}[event]
		_stage.clip(event)
		return

const PERFORMANCES := {
	"C01":"登场", "C02":"大额加注", "C03":"全押", "C04":"对决", "C05":"小赢",
	"C06":"大赢", "C07":"史诗胜利", "C08":"小输", "C09":"大输", "C10":"离场", "M01":"主题曲",
}

func _on_cycle_performance() -> void:
	if CinemaCast.has_actor(_selected_char):
		var event: String = CinemaCast.preview_bags.pick("show"+str(_selected_char),PERFORMANCES.keys())
		_action_badge_lbl.text = PERFORMANCES[event]
		if event=="M01": CinemaCast.theme(_selected_char,_stage)
		else: _stage.clip(event)


func _refresh_connection_ui() -> void:
	_save.disabled = _saving or not NetworkClient.is_ws_connected()
	_save.modulate.a = .5 if _save.disabled else 1.0


func _on_lan_discovered(info: Dictionary) -> void:
	if AppSettings.server_selected or not NetworkClient.account.is_empty() or NetworkClient.is_ws_connected():
		return
	if AppSettings.server_url == "ws://127.0.0.1:3000/ws" or AppSettings.server_url.is_empty():
		var u := str(info.get("url", ""))
		if not u.is_empty():
			NetworkClient.connect_to(u)
			toast_requested.emit("已自动发现并连接局域网牌桌", false)


func _open_avatar_sheet() -> void:
	var page := _sheet.open_page("合成头像",3)
	AccountPages.avatars(page,_selected_avatar,func(aid: Variant):
		_selected_avatar = aid
		_avatar_badge.set_avatar(aid,44.0,false)
		_sheet.close_sheet(true))


# ---- Network Calls ----

func _effective_name() -> String:
	return _name_edit.text.strip_edges()


func _save_changes() -> bool:
	if _effective_name().is_empty():
		toast_requested.emit("请输入用户名", true)
		return false
	var profile := NetworkClient.account
	if profile.get("playerName") == _effective_name() and profile.get("characterId") == _selected_char and is_same(AvatarBadge.normalize(profile.get("avatarId")), _selected_avatar):
		return true
	var result := await NetworkClient.request("auth:profile",{
		"playerName":_effective_name(), "avatarId":_selected_avatar, "characterId":_selected_char
	})
	if not result.get("ok",false):
		toast_requested.emit(str(result.get("error","资料保存失败")),true)
		return false
	NetworkClient.set_account(result.data)
	return true


func _submit_create_room(password := "") -> void:
	# Older servers silently ignore unknown create fields.
	if not password.is_empty():
		var support := await NetworkClient.request("room:list")
		if not support.get("ok",false) or not support.data.get("supportsPassword",false):
			toast_requested.emit("无法确认服务器支持房间密码，未创建房间", true)
			return
	if not await _save_changes():
		return
	_selected_char = AppSettings.character_id
	_selected_avatar = AppSettings.avatar_id
	var b: Dictionary = BLIND_OPTS[_cfg_blind_idx]
	var actual_bots := mini(_cfg_bots, _cfg_seats - 1)
	if actual_bots > 0 and _cfg_bot_style == "character" and not NetworkClient.supports("characterStyleV1"):
		toast_requested.emit("当前服务器暂不支持角色牌风，请重新选择",true)
		return
	if not await before_create.call(_selected_char,_cfg_pace):
		return
	var res := await NetworkClient.enter_room("room:create", {
		"password": password,
		"playerName": _effective_name(),
		"avatarId": _selected_avatar,
		"characterId": _selected_char,
		"config": {
			"paceMode": _cfg_pace,
			"maxPlayers": _cfg_seats,
			"initialChips": maxi(int(b["bb"]) * 5, _cfg_chips),
			"smallBlind": int(b["sb"]),
			"bigBlind": int(b["bb"]),
			"ante": _cfg_ante,
			"turnSeconds": _cfg_timer,
			"nextHandSeconds": _cfg_interval,
		},
		"bots": actual_bots,
		"botLevel": _cfg_bot_level,
		"botStyle": _cfg_bot_style if actual_bots > 0 else "random",
	})
	if not bool(res.get("ok", false)):
		toast_requested.emit(str(res.get("error", "创建房间失败")), true)
		return
	entered_room.emit(false)
	if not GameState.is_fast(): AudioManager.play_voice(Characters.DEALER_ID, "welcome", 1.0, true)
	if not GameState.snapshot.get("config", {}).has("nextHandSeconds"):
		toast_requested.emit("当前服务器暂不支持自定义局间间隔", false)


func _submit_join_room(code: String, password: String, quote: Dictionary, connection: int) -> void:
	if not await _save_changes():
		return
	_selected_char = AppSettings.character_id
	_selected_avatar = AppSettings.avatar_id
	if connection != NetworkClient.connection_id():
		toast_requested.emit("连接已变化，请重新确认房间",true)
		return
	var payload := {
		"expectedPaceMode": quote.get("paceMode","normal"),
		"expectedPractice": quote.practice,
		"expectedInitialChips": int(quote.initialChips),
		"roomCode": code,
		"password": password,
		"playerName": _effective_name(),
		"avatarId": _selected_avatar,
		"characterId": _selected_char,
	}
	if code == AppSettings.last_room_code and not AppSettings.last_reconnect_token.is_empty():
		payload["reconnectToken"] = AppSettings.last_reconnect_token

	var res := await NetworkClient.enter_room("room:join", payload)
	if not bool(res.get("ok", false)):
		toast_requested.emit(str(res.get("error", "加入房间失败")), true)
		return
	entered_room.emit(true)

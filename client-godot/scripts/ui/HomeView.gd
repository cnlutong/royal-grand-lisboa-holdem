class_name HomeView
extends Control

## Flagship Portrait-First Macau VIP Game Home Page (430x932 responsive mobile grid):
## - Clean separation from Character Studio (LobbyView) and Poker Table (TableView)
## - Top player identity pill + live connection status + sound toggle
## - Grand Lisboa Macau skyline + frameless interactive 3D equipped character centerpiece
## - 1-tap Quick Play + Custom Room + Join Room + bottom 3-tile Feature Hub
##   (角色馆 / 牌桌风格自定义 / 牌型规则)

signal entered_room
signal open_characters_requested
signal open_create_room_requested
signal open_join_room_requested
signal open_server_config_requested
signal toast_requested(msg: String, is_error: bool)

var _pad: MarginContainer
var _sheet: BottomSheet

# Top HUD widgets
var _profile_btn: Button
var _profile_avatar: AvatarBadge
var _profile_name_lbl: Label
var _profile_sub_lbl: Label
var _conn_btn: Button
var _conn_dot: ColorRect
var _conn_lbl: Label
var _sound_btn: Button

# Interactive 3D Hero centerpiece
var _hero_vp: SubViewport
var _hero_rig: HeroRig3D
var _hero_rim: OmniLight3D
var _hero_tag_lbl: Label
var _hero_name_lbl: Label
var _hero_drag_yaw: float = 0.0
var _hero_dragging: bool = false
var _hero_drag_moved: bool = false
var _home_tap_idx: int = 0

# Primary CTAs & feature strip
var _resume_btn: SkewButton
var _quick_btn: SkewButton
var _custom_btn: SkewButton
var _join_btn: SkewButton
var _theme_dot: PanelContainer
var _theme_sub_lbl: Label


func bind_sheet(sheet: BottomSheet) -> void:
	_sheet = sheet


var _safe_left: int = 14
var _safe_right: int = 14


func apply_safe_insets(top_pad: int, bottom_pad: int, left_pad: int, right_pad: int) -> void:
	_safe_left = maxi(14, left_pad + 12)
	_safe_right = maxi(14, right_pad + 12)
	if _pad == null:
		return
	_pad.add_theme_constant_override("margin_top", maxi(10, top_pad + 8))
	_pad.add_theme_constant_override("margin_bottom", maxi(14, bottom_pad + 10))
	_update_side_padding()


func _update_side_padding() -> void:
	if _pad == null:
		return
	var w := size.x if size.x > 60.0 else get_viewport_rect().size.x
	var min_side := maxi(_safe_left, _safe_right)
	var side := UiTheme.centered_side_pad(w, min_side, 540.0)
	_pad.add_theme_constant_override("margin_left", maxi(_safe_left, side))
	_pad.add_theme_constant_override("margin_right", maxi(_safe_right, side))


func on_entered_home() -> void:
	_refresh_profile()
	_refresh_theme_tile()
	_refresh_connection_ui()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	_connect_signals()
	resized.connect(_update_side_padding)
	_update_side_padding()
	on_entered_home()


func _connect_signals() -> void:
	NetworkClient.connected_to_server.connect(_refresh_connection_ui)
	NetworkClient.disconnected_from_server.connect(func(_r: String): _refresh_connection_ui())
	GameState.room_left.connect(_refresh_connection_ui)
	AppSettings.table_theme_changed.connect(func(_tid: String): _refresh_theme_tile())


func _build_ui() -> void:
	# 1. Bespoke Macau Grand Lisboa Night Skyline Backdrop
	var bg_img := TextureRect.new()
	bg_img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_img.texture = load("res://assets/art/lobby_bg.jpg") as Texture2D
	add_child(bg_img)

	var scrim := _HomeAtmosphereScrim.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)

	# 2. Safe-area padded vertical layout
	_pad = MarginContainer.new()
	_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.add_theme_constant_override("margin_left", 14)
	_pad.add_theme_constant_override("margin_right", 14)
	_pad.add_theme_constant_override("margin_top", 12)
	_pad.add_theme_constant_override("margin_bottom", 14)
	add_child(_pad)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.add_child(root)

	# ---- Top Player Bar + Connection + Sound ----
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 8)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_bar)

	_profile_btn = Button.new()
	_profile_btn.focus_mode = Control.FOCUS_NONE
	_profile_btn.custom_minimum_size = Vector2(156, 46)
	var psb := UiTheme.make_panel(Color("#0c0712cc"), Color("#e8b84a55"), 99, 1, 6, 4)
	_profile_btn.add_theme_stylebox_override("normal", psb)
	_profile_btn.add_theme_stylebox_override("hover", UiTheme.make_panel(Color("#191022dd"), UiTheme.GOLD, 99, 1, 6, 4))
	_profile_btn.add_theme_stylebox_override("pressed", UiTheme.make_panel(Color("#08040cde"), UiTheme.GOLD_HI, 99, 1, 6, 4))
	_profile_btn.pressed.connect(func():
		AudioManager.play_sfx("click")
		open_characters_requested.emit()
	)
	top_bar.add_child(_profile_btn)

	var ph := HBoxContainer.new()
	ph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ph.add_theme_constant_override("separation", 8)
	ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_profile_btn.add_child(ph)

	var av_holder := CenterContainer.new()
	av_holder.custom_minimum_size = Vector2(36, 36)
	av_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ph.add_child(av_holder)

	_profile_avatar = AvatarBadge.new(0, 34.0)
	av_holder.add_child(_profile_avatar)

	var ptxt := VBoxContainer.new()
	ptxt.alignment = BoxContainer.ALIGNMENT_CENTER
	ptxt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ptxt.add_theme_constant_override("separation", -1)
	ptxt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ph.add_child(ptxt)

	_profile_name_lbl = Label.new()
	_profile_name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_profile_name_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_profile_name_lbl.add_theme_font_size_override("font_size", 13)
	_profile_name_lbl.add_theme_color_override("font_color", UiTheme.BONE)
	_profile_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ptxt.add_child(_profile_name_lbl)

	_profile_sub_lbl = Label.new()
	_profile_sub_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_profile_sub_lbl.add_theme_font_size_override("font_size", 10)
	_profile_sub_lbl.add_theme_color_override("font_color", UiTheme.GOLD)
	_profile_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ptxt.add_child(_profile_sub_lbl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)

	_conn_btn = Button.new()
	_conn_btn.focus_mode = Control.FOCUS_NONE
	_conn_btn.custom_minimum_size = Vector2(90, 42)
	_conn_btn.add_theme_stylebox_override("normal", UiTheme.make_panel(Color("#0c0712cc"), Color("#e8b84a44"), 99, 1, 10, 4))
	_conn_btn.add_theme_stylebox_override("hover", UiTheme.make_panel(Color("#191022dd"), UiTheme.GOLD, 99, 1, 10, 4))
	_conn_btn.add_theme_stylebox_override("pressed", UiTheme.make_panel(Color("#08040cde"), UiTheme.GOLD, 99, 1, 10, 4))
	_conn_btn.pressed.connect(func():
		AudioManager.play_sfx("click")
		open_server_config_requested.emit()
	)
	top_bar.add_child(_conn_btn)

	var ch := HBoxContainer.new()
	ch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ch.alignment = BoxContainer.ALIGNMENT_CENTER
	ch.add_theme_constant_override("separation", 6)
	ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_conn_btn.add_child(ch)

	_conn_dot = ColorRect.new()
	_conn_dot.custom_minimum_size = Vector2(8, 8)
	_conn_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_conn_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ch.add_child(_conn_dot)

	_conn_lbl = Label.new()
	_conn_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_conn_lbl.add_theme_font_size_override("font_size", 12)
	_conn_lbl.add_theme_color_override("font_color", UiTheme.BONE)
	_conn_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ch.add_child(_conn_lbl)

	_sound_btn = Button.new()
	_sound_btn.focus_mode = Control.FOCUS_NONE
	_sound_btn.text = "声"
	_sound_btn.custom_minimum_size = Vector2(42, 42)
	UiTheme.style_button(_sound_btn, Color("#0c0712cc"), Color("#e8b84a55"), UiTheme.GOLD, 99, 14)
	_sound_btn.pressed.connect(func():
		AudioManager.set_muted(not AppSettings.muted)
		_sound_btn.add_theme_color_override("font_color", UiTheme.BLOOD if AppSettings.muted else UiTheme.GOLD)
		_sound_btn.text = "静" if AppSettings.muted else "声"
	)
	top_bar.add_child(_sound_btn)

	# ---- Grand Brand Emblem ----
	var brand_box := VBoxContainer.new()
	brand_box.alignment = BoxContainer.ALIGNMENT_CENTER
	brand_box.add_theme_constant_override("separation", 1)
	brand_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(brand_box)

	var sub_macau := Label.new()
	sub_macau.text = "MACAU · 澳門"
	sub_macau.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_macau.add_theme_font_override("font", UiTheme.font_num())
	sub_macau.add_theme_font_size_override("font_size", 11)
	sub_macau.add_theme_color_override("font_color", Color("#ff5b6c"))
	brand_box.add_child(sub_macau)

	var title_lbl := Label.new()
	title_lbl.text = "皇家新葡京"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_manga_label(title_lbl, UiTheme.font_brush(), 44, Color("#ffe39e"), 6, Vector2(0, 4))
	brand_box.add_child(title_lbl)

	var subtitle_lbl := Label.new()
	subtitle_lbl.text = "──  德州扑克 VIP 贵宾厅  ──"
	subtitle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_lbl.add_theme_font_override("font", UiTheme.font_ui())
	subtitle_lbl.add_theme_font_size_override("font_size", 12)
	subtitle_lbl.add_theme_color_override("font_color", Color("#e8d4a2cc"))
	brand_box.add_child(subtitle_lbl)

	# ---- Frameless Interactive 3D Hero Centerpiece ----
	var stage := Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.custom_minimum_size = Vector2(0, 260)
	stage.mouse_filter = Control.MOUSE_FILTER_STOP
	stage.gui_input.connect(_on_stage_input)
	root.add_child(stage)

	var pedestal := _HeroPedestalAura.new()
	pedestal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pedestal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(pedestal)

	var vp_bundle := HeroRig3D.create_hidpi_viewport(stage, true, Viewport.MSAA_2X)
	_hero_vp = vp_bundle["viewport"] as SubViewport

	var rig_info := HeroRig3D.setup_cinematic_stage(
		_hero_vp,
		UiTheme.GOLD,
		Vector3(0.14, 1.24, 3.45),
		Vector3(0.0, 1.12, 0.0),
		30.0
	)
	_hero_rim = rig_info["rim"] as OmniLight3D
	_hero_rig = HeroRig3D.new()
	_hero_vp.add_child(_hero_rig)

	# Subtle bottom-left character name tag
	var name_plate := VBoxContainer.new()
	name_plate.anchor_left = 0.0
	name_plate.anchor_top = 1.0
	name_plate.anchor_bottom = 1.0
	name_plate.offset_left = 4.0
	name_plate.offset_top = -54.0
	name_plate.offset_right = 180.0
	name_plate.offset_bottom = -4.0
	name_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(name_plate)

	_hero_tag_lbl = Label.new()
	_hero_tag_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_hero_tag_lbl.add_theme_font_size_override("font_size", 11)
	_hero_tag_lbl.add_theme_color_override("font_color", UiTheme.GOLD)
	_hero_tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_plate.add_child(_hero_tag_lbl)

	_hero_name_lbl = Label.new()
	UiTheme.style_manga_label(_hero_name_lbl, UiTheme.font_brush(), 28, UiTheme.BONE, 4, Vector2(0, 2))
	_hero_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_plate.add_child(_hero_name_lbl)

	# Quick "更换形象 ›" pill at bottom-right of stage
	var swap_btn := Button.new()
	swap_btn.focus_mode = Control.FOCUS_NONE
	swap_btn.text = "更换形象 ›"
	swap_btn.anchor_left = 1.0
	swap_btn.anchor_right = 1.0
	swap_btn.anchor_top = 1.0
	swap_btn.anchor_bottom = 1.0
	swap_btn.offset_left = -98.0
	swap_btn.offset_right = -4.0
	swap_btn.offset_top = -36.0
	swap_btn.offset_bottom = -6.0
	UiTheme.style_button(swap_btn, Color("#0c0712be"), Color("#e8b84a66"), UiTheme.GOLD_HI, 99, 12)
	swap_btn.pressed.connect(func():
		AudioManager.play_sfx("click")
		open_characters_requested.emit()
	)
	stage.add_child(swap_btn)

	# ---- Resume Active Room Banner (conditional) ----
	_resume_btn = SkewButton.new("回到牌桌", "jade", "", 17)
	_resume_btn.custom_minimum_size = Vector2(0, 46)
	_resume_btn.visible = false
	_resume_btn.pressed.connect(_on_resume_pressed)
	root.add_child(_resume_btn)

	# ---- Primary Hero CTA: 1-Tap Quick Play ----
	_quick_btn = SkewButton.new("▶  快速开局", "gold", "6人局 · 3名AI陪玩", 21)
	_quick_btn.custom_minimum_size = Vector2(0, 62)
	_quick_btn.pressed.connect(_on_quick_play_pressed)
	root.add_child(_quick_btn)

	# ---- Secondary Row: Custom Table & Join Room ----
	var sec_row := HBoxContainer.new()
	sec_row.add_theme_constant_override("separation", 10)
	sec_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(sec_row)

	_custom_btn = SkewButton.new("自定义牌桌", "crimson", "", 16)
	_custom_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_custom_btn.custom_minimum_size = Vector2(0, 48)
	_custom_btn.pressed.connect(func():
		AudioManager.play_sfx("click")
		open_create_room_requested.emit()
	)
	sec_row.add_child(_custom_btn)

	_join_btn = SkewButton.new("加入牌桌", "ash", "", 16)
	_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_btn.custom_minimum_size = Vector2(0, 48)
	_join_btn.pressed.connect(func():
		AudioManager.play_sfx("click")
		open_join_room_requested.emit()
	)
	sec_row.add_child(_join_btn)

	# ---- Bottom 3-Tile Feature Hub (角色馆 / 牌桌风格 / 牌型规则) ----
	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 8)
	nav_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(nav_row)

	# Tile 1: 角色馆
	var char_tile := _make_feature_tile("角色馆", "切换3D形象", Color("#e8b84a"), func():
		open_characters_requested.emit()
	)
	nav_row.add_child(char_tile)

	# Tile 2: 牌桌风格 (with live color swatch dot!)
	var theme_tile := _make_feature_tile("牌桌风格", "翡翠经典绿", Color("#0f5e42"), func():
		TableThemes.open_theme_picker(_sheet, func(tid: String):
			_refresh_theme_tile()
			toast_requested.emit("已切换牌桌风格：%s" % str(TableThemes.get_theme(tid)["name"]), false)
		)
	)
	_theme_dot = theme_tile.get_node("Inner/TopRow/Dot") as PanelContainer
	_theme_sub_lbl = theme_tile.get_node("Inner/SubLbl") as Label
	nav_row.add_child(theme_tile)

	# Tile 3: 牌型规则
	var rule_tile := _make_feature_tile("牌型规则", "大小速查表", Color("#56b8e8"), func():
		TableThemes.open_rules_sheet(_sheet)
	)
	nav_row.add_child(rule_tile)


func _make_feature_tile(title: String, sub: String, dot_col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 58)
	b.add_theme_stylebox_override("normal", UiTheme.make_panel(Color("#0d0814d6"), Color("#e8b84a40"), 12, 1, 8, 6))
	b.add_theme_stylebox_override("hover", UiTheme.make_panel(Color("#191124e8"), UiTheme.GOLD, 12, 1, 8, 6))
	b.add_theme_stylebox_override("pressed", UiTheme.make_panel(Color("#08050de8"), UiTheme.GOLD_HI, 12, 1, 8, 6))
	b.pressed.connect(func():
		AudioManager.play_sfx("click")
		cb.call()
	)

	var v := VBoxContainer.new()
	v.name = "Inner"
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)

	var top := HBoxContainer.new()
	top.name = "TopRow"
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 5)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)

	var dot := PanelContainer.new()
	dot.name = "Dot"
	dot.custom_minimum_size = Vector2(9, 9)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.add_theme_stylebox_override("panel", UiTheme.make_panel(dot_col, Color("#ffffff88"), 99, 1, 0, 0))
	top.add_child(dot)

	var tl := Label.new()
	tl.text = title
	tl.add_theme_font_override("font", UiTheme.font_ui())
	tl.add_theme_font_size_override("font_size", 13)
	tl.add_theme_color_override("font_color", UiTheme.BONE)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(tl)

	var sl := Label.new()
	sl.name = "SubLbl"
	sl.text = sub
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sl.add_theme_font_override("font", UiTheme.font_ui())
	sl.add_theme_font_size_override("font_size", 10)
	sl.add_theme_color_override("font_color", UiTheme.MUTE)
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sl)

	return b


func _process(delta: float) -> void:
	if not visible or _hero_rig == null:
		return
	if not _hero_dragging:
		_hero_drag_yaw = lerpf(_hero_drag_yaw, sin(Time.get_ticks_msec() * 0.00075) * 0.22, minf(1.0, delta * 3.0))
	_hero_rig.rotation.y = _hero_drag_yaw


func _on_stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_hero_dragging = true
				_hero_drag_moved = false
			else:
				if _hero_dragging and not _hero_drag_moved:
					_trigger_hero_taunt()
				_hero_dragging = false
	elif event is InputEventMouseMotion and _hero_dragging:
		var mm := event as InputEventMouseMotion
		if absf(mm.relative.x) > 1.5:
			_hero_drag_moved = true
		_hero_drag_yaw += mm.relative.x * 0.011
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_hero_dragging = true
			_hero_drag_moved = false
		else:
			if _hero_dragging and not _hero_drag_moved:
				_trigger_hero_taunt()
			_hero_dragging = false
	elif event is InputEventScreenDrag and _hero_dragging:
		var sd := event as InputEventScreenDrag
		if absf(sd.relative.x) > 1.5:
			_hero_drag_moved = true
		_hero_drag_yaw += sd.relative.x * 0.011


func _trigger_hero_taunt() -> void:
	var f := Characters.get_fighter(AppSettings.character_id)
	AudioManager.play_sfx("click")
	_home_tap_idx += 1
	if _hero_rig:
		var mode := _home_tap_idx % 3
		if mode == 1:
			var info := _hero_rig.play_expression("", -1, 1.75)
			AudioManager.play_voice(AppSettings.character_id, str(info["voice"]))
			toast_requested.emit("%s · %s「%s」" % [str(f["name"]), str(info["emotion_label"]), str(info["label"])], false)
		elif mode == 2:
			var sname := _hero_rig.cycle_idle_stance()
			AudioManager.play_voice(AppSettings.character_id, "select")
			toast_requested.emit("%s · 切换站姿「%s」" % [str(f["name"]), sname], false)
		else:
			var uinfo := _hero_rig.play_ultimate(-1, 2.2)
			AudioManager.play_voice(AppSettings.character_id, str(uinfo["voice"]))
			toast_requested.emit("%s · 绝招「%s」" % [str(f["name"]), str(uinfo["label"])], false)
	else:
		AudioManager.play_voice(AppSettings.character_id, "allin")
		toast_requested.emit("%s：「%s」" % [str(f["name"]), str(f["title"])], false)


func _refresh_profile() -> void:
	var fid := AppSettings.character_id
	var f := Characters.get_fighter(fid)
	_profile_avatar.set_avatar(AppSettings.avatar_id, 34.0, false)
	_profile_name_lbl.text = AppSettings.player_name
	_profile_sub_lbl.text = str(f["title"]) + " · " + str(f["name"])

	_hero_tag_lbl.text = "✦ " + str(f["title"])
	_hero_name_lbl.text = str(f["name"])
	if _hero_rig:
		_hero_rig.load_hero(fid)
	if _hero_rim:
		var rim_col: Color = f["color"]
		_hero_rim.light_color = rim_col


func _refresh_theme_tile() -> void:
	var th := TableThemes.get_current()
	if _theme_sub_lbl:
		_theme_sub_lbl.text = str(th["name"])
	if _theme_dot:
		var sw: Color = th["swatch"]
		_theme_dot.add_theme_stylebox_override("panel", UiTheme.make_panel(sw, UiTheme.GOLD, 99, 1, 0, 0))


func _refresh_connection_ui() -> void:
	var ok := NetworkClient.is_ws_connected()
	_conn_dot.color = UiTheme.JADE if ok else UiTheme.BLOOD
	_conn_lbl.text = "在线" if ok else "离线"

	_quick_btn.disabled = not ok
	_custom_btn.disabled = not ok
	_join_btn.disabled = not ok
	_quick_btn.queue_redraw()
	_custom_btn.queue_redraw()
	_join_btn.queue_redraw()

	var has_resume := not AppSettings.last_room_code.is_empty() and not AppSettings.last_reconnect_token.is_empty()
	_resume_btn.visible = ok and has_resume
	if _resume_btn.visible:
		_resume_btn.set_content("回到牌桌 #" + AppSettings.last_room_code)


func _on_quick_play_pressed() -> void:
	AudioManager.play_sfx("click")
	if not NetworkClient.is_ws_connected():
		toast_requested.emit("尚未连接到服务器", true)
		return
	var res := await NetworkClient.request("room:create", {
		"playerName": AppSettings.player_name,
		"avatarId": AppSettings.avatar_id,
		"characterId": AppSettings.character_id,
		"config": {
			"maxPlayers": 6,
			"initialChips": 2000,
			"smallBlind": 10,
			"bigBlind": 20,
			"ante": 0,
			"turnSeconds": 30,
		},
		"bots": 3,
		"botLevel": "normal",
		"botStyle": "random",
	})
	if not bool(res.get("ok", false)):
		toast_requested.emit(str(res.get("error", "快速开局失败")), true)
		return
	var data: Dictionary = res.get("data", {})
	GameState.set_session(
		str(data.get("roomCode", "")),
		str(data.get("playerId", "")),
		str(data.get("reconnectToken", "")),
		data.get("snapshot", {})
	)
	AudioManager.play_voice(Characters.DEALER_ID, "welcome", 1.0, true)
	entered_room.emit()


func _on_resume_pressed() -> void:
	AudioManager.play_sfx("click")
	var res := await NetworkClient.request("room:reconnect", {
		"roomCode": AppSettings.last_room_code,
		"reconnectToken": AppSettings.last_reconnect_token,
	})
	if not bool(res.get("ok", false)):
		AppSettings.clear_session()
		_refresh_connection_ui()
		toast_requested.emit("原牌桌已关闭，请重新开桌", true)
		return
	var data: Dictionary = res.get("data", {})
	GameState.set_session(
		str(data.get("roomCode", "")),
		str(data.get("playerId", "")),
		str(data.get("reconnectToken", "")),
		data.get("snapshot", {})
	)
	entered_room.emit()


class _HomeAtmosphereScrim extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		# Clean dark top & bottom vignette so skyline peeks through center while UI stays razor-sharp
		draw_rect(Rect2(0, 0, w, h), Color(0.05, 0.02, 0.04, 0.42))
		for i in range(6):
			var frac := float(i) / 6.0
			draw_rect(Rect2(0, h * (0.55 + frac * 0.075), w, h * 0.08), Color(0.04, 0.02, 0.04, 0.14 * (i + 1)))


class _HeroPedestalAura extends Control:
	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y * 0.84)
		for i in range(4, 0, -1):
			var frac := float(i) / 4.0
			var rx := size.x * 0.36 * frac
			var ry := 28.0 * frac
			var pts := PackedVector2Array()
			pts.resize(40)
			for k in range(40):
				var a := TAU * float(k) / 40.0
				pts[k] = c + Vector2(cos(a) * rx, sin(a) * ry)
			draw_colored_polygon(pts, Color(0.95, 0.76, 0.34, (1.0 - frac * 0.7) * 0.14))

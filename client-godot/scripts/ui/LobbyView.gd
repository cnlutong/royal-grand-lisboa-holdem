class_name LobbyView
extends Control

## Edge-to-edge Portrait-First Macau Neon Casino Lobby (430x932 responsive mobile grid):
## - Full-bleed GPU Macau neon night shader + Grand Lisboa Lotus skyline + floating cards
## - Dynamic safe-area padding inside content MarginContainer (zero top black bar!)
## - Tilted Ma Shan Zheng gold-glint calligraphy Logo + live 3D Fighter Showcase
## - Crisp NotoSansSC-Bold UI tiles, Profile bar, Skewed fighting buttons
## - Uses Main's shared top-layer BottomSheet (layer 40) + auto-refreshes on room_left!

signal entered_room
signal back_to_home_requested
signal toast_requested(msg: String, is_error: bool)
signal preview_cutin_requested(char_id: int)

var _pad: MarginContainer
var _name_edit: LineEdit
var _avatar_badge: AvatarBadge
var _resume_btn: SkewButton
var _create_btn: SkewButton
var _join_btn: SkewButton
var _conn_pill_btn: Button
var _conn_dot: ColorRect
var _conn_lbl: Label

# 3D Fighter showcase stage
var _stage_panel: PanelContainer
var _stage_bg_rect: ColorRect
var _hero_vp: SubViewport
var _hero_rig: HeroRig3D
var _hero_rim: OmniLight3D
var _hero_title_pill: PanelContainer
var _hero_title_lbl: Label
var _hero_name_lbl: Label
var _action_badge_lbl: Label
var _stage_tap_count: int = 0
var _hero_drag_yaw: float = 0.0
var _hero_dragging: bool = false
var _hero_drag_moved: bool = false
var _fighter_tiles: Array[Button] = []

var _sheet: BottomSheet

# Create room presets
var _selected_char: int = 0
var _selected_avatar: int = 0
var _cfg_chips: int = 2000
var _cfg_blind_idx: int = 1
var _cfg_ante: int = 0
var _cfg_seats: int = 6
var _cfg_bots: int = 3
var _cfg_timer: int = 30
var _cfg_bot_level: String = "normal"
var _cfg_bot_style: String = "random"

const CHIPS_OPTS := [1000, 2000, 5000, 10000]
const BLIND_OPTS := [
	{"sb": 5, "bb": 10},
	{"sb": 10, "bb": 20},
	{"sb": 25, "bb": 50},
	{"sb": 50, "bb": 100},
]
const ANTE_OPTS := [0, 5, 10, 20]
const SEAT_OPTS := [2, 6, 8, 9]
const TIMER_OPTS := [0, 20, 30, 45, 60]
const BOT_OPTS := [0, 1, 2, 3, 5, 8]


func bind_sheet(sheet: BottomSheet) -> void:
	_sheet = sheet


var _safe_left: int = 14
var _safe_right: int = 14


func apply_safe_insets(top_pad: int, bottom_pad: int, left_pad: int, right_pad: int) -> void:
	_safe_left = maxi(14, left_pad + 12)
	_safe_right = maxi(14, right_pad + 12)
	if _pad == null:
		return
	_pad.add_theme_constant_override("margin_top", maxi(10, top_pad + 6))
	_pad.add_theme_constant_override("margin_bottom", maxi(12, bottom_pad + 10))
	_update_side_padding()


func _update_side_padding() -> void:
	if _pad == null:
		return
	var w := size.x if size.x > 60.0 else get_viewport_rect().size.x
	var min_side := maxi(_safe_left, _safe_right)
	var side := UiTheme.centered_side_pad(w, min_side, 540.0)
	_pad.add_theme_constant_override("margin_left", maxi(_safe_left, side))
	_pad.add_theme_constant_override("margin_right", maxi(_safe_right, side))


func open_create_room_sheet() -> void:
	_selected_char = AppSettings.character_id
	_selected_avatar = AppSettings.avatar_id
	_open_create_sheet()


func open_join_room_sheet() -> void:
	_selected_char = AppSettings.character_id
	_selected_avatar = AppSettings.avatar_id
	_open_join_sheet()


func open_server_config_sheet() -> void:
	_open_server_sheet()


func on_entered_lobby() -> void:
	_selected_char = AppSettings.character_id
	_selected_avatar = AppSettings.avatar_id
	if _avatar_badge:
		_avatar_badge.set_avatar(_selected_avatar, 48.0, false)
	if _hero_rig:
		_select_fighter(_selected_char, false)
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

	if not AppSettings.server_url.is_empty():
		NetworkClient.connect_to(AppSettings.server_url)


func _connect_signals() -> void:
	NetworkClient.connected_to_server.connect(_refresh_connection_ui)
	NetworkClient.disconnected_from_server.connect(func(_r: String): _refresh_connection_ui())
	NetworkClient.lan_server_discovered.connect(_on_lan_discovered)
	GameState.room_left.connect(_refresh_connection_ui)


func _build_ui() -> void:
	# 1. Bespoke Painted Macau Grand Lisboa Night Skyline Background + Atmospheric Gold Dust
	var bg_img := TextureRect.new()
	bg_img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_img.texture = load("res://assets/art/lobby_bg.jpg") as Texture2D
	add_child(bg_img)

	# Subtle dark crimson atmospheric scrim so foreground glass cards & typography pop crisply
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.color = Color(0.05, 0.015, 0.025, 0.34)
	add_child(scrim)

	var ambience := _MacauAmbience.new()
	ambience.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ambience.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ambience)

	# 2. Safe-area padded content column
	_pad = MarginContainer.new()
	_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.add_theme_constant_override("margin_left", 14)
	_pad.add_theme_constant_override("margin_right", 14)
	_pad.add_theme_constant_override("margin_top", 10)
	_pad.add_theme_constant_override("margin_bottom", 12)
	add_child(_pad)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.add_child(col)

	# Top navigation bar (Back to Home + Character Studio title + Table Style button)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 8)
	nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(nav)

	var back_btn := Button.new()
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.text = "‹ 返回主页"
	back_btn.custom_minimum_size = Vector2(96, 38)
	UiTheme.style_button(back_btn, Color("#0d0814d8"), Color("#e8b84a66"), UiTheme.GOLD_HI, 99, 13)
	back_btn.pressed.connect(func():
		AudioManager.play_sfx("click")
		back_to_home_requested.emit()
	)
	nav.add_child(back_btn)

	var studio_lbl := Label.new()
	studio_lbl.text = "角色与形象馆"
	studio_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	studio_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	studio_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	studio_lbl.add_theme_font_override("font", UiTheme.font_ui())
	studio_lbl.add_theme_font_size_override("font_size", 16)
	studio_lbl.add_theme_color_override("font_color", UiTheme.GOLD_HI)
	nav.add_child(studio_lbl)

	var theme_btn := Button.new()
	theme_btn.focus_mode = Control.FOCUS_NONE
	theme_btn.text = "牌桌风格"
	theme_btn.custom_minimum_size = Vector2(82, 38)
	UiTheme.style_button(theme_btn, Color("#0d0814d8"), Color("#2de2ff66"), UiTheme.CYAN, 99, 12)
	theme_btn.pressed.connect(func():
		AudioManager.play_sfx("click")
		TableThemes.open_theme_picker(_sheet, func(tid: String):
			toast_requested.emit("已切换牌桌风格：%s" % str(TableThemes.get_theme(tid)["name"]), false)
		)
	)
	nav.add_child(theme_btn)

	# 3D Fighter Showcase Stage
	col.add_child(_build_fighter_showcase())

	# Profile card (Art-Deco obsidian-gold glass bar)
	var profile := PanelContainer.new()
	profile.add_theme_stylebox_override(
		"panel",
		UiTheme.make_panel(Color("#15070ce6"), Color("#e8b84a66"), 16, 2, 10, 8)
	)
	col.add_child(profile)

	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 10)
	prow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	profile.add_child(prow)

	var av_btn := Button.new()
	av_btn.flat = true
	av_btn.focus_mode = Control.FOCUS_NONE
	av_btn.custom_minimum_size = Vector2(50, 50)
	av_btn.pressed.connect(_open_avatar_sheet)
	prow.add_child(av_btn)

	_avatar_badge = AvatarBadge.new(_selected_avatar, 48.0)
	_avatar_badge.position = Vector2(1, 1)
	av_btn.add_child(_avatar_badge)

	_name_edit = LineEdit.new()
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.custom_minimum_size = Vector2(0, 46)
	_name_edit.text = AppSettings.player_name
	_name_edit.placeholder_text = "输入昵称"
	_name_edit.max_length = 16
	UiTheme.style_input(_name_edit, 10)
	_name_edit.text_changed.connect(func(t: String):
		AppSettings.player_name = t
		AppSettings.save_settings()
	)
	prow.add_child(_name_edit)

	# Resume recent room button (ONLY visible when a live reconnect token exists)
	_resume_btn = SkewButton.new("回到牌桌", "jade", "", 17)
	_resume_btn.custom_minimum_size = Vector2(0, 48)
	_resume_btn.visible = false
	_resume_btn.pressed.connect(_on_resume_last_room)
	col.add_child(_resume_btn)

	# Primary Create / Join skewed fighting buttons
	var actions_row := HBoxContainer.new()
	actions_row.add_theme_constant_override("separation", 10)
	actions_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(actions_row)

	_create_btn = SkewButton.new("创建牌桌", "gold", "", 19)
	_create_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_create_btn.custom_minimum_size = Vector2(0, 58)
	_create_btn.pressed.connect(_open_create_sheet)
	actions_row.add_child(_create_btn)

	_join_btn = SkewButton.new("加入牌桌", "crimson", "", 19)
	_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_btn.custom_minimum_size = Vector2(0, 58)
	_join_btn.pressed.connect(_open_join_sheet)
	actions_row.add_child(_join_btn)

	# Compact bottom server status pill
	var srv_center := CenterContainer.new()
	srv_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(srv_center)

	_conn_pill_btn = Button.new()
	_conn_pill_btn.focus_mode = Control.FOCUS_NONE
	_conn_pill_btn.custom_minimum_size = Vector2(248, 34)
	_conn_pill_btn.add_theme_stylebox_override("normal", UiTheme.make_hud_chip())
	_conn_pill_btn.add_theme_stylebox_override("hover", UiTheme.make_hud_chip())
	_conn_pill_btn.add_theme_stylebox_override("pressed", UiTheme.make_hud_chip())
	_conn_pill_btn.pressed.connect(_open_server_sheet)
	srv_center.add_child(_conn_pill_btn)

	var srv_h := HBoxContainer.new()
	srv_h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	srv_h.alignment = BoxContainer.ALIGNMENT_CENTER
	srv_h.add_theme_constant_override("separation", 8)
	srv_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_conn_pill_btn.add_child(srv_h)

	_conn_dot = ColorRect.new()
	_conn_dot.custom_minimum_size = Vector2(8, 8)
	_conn_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_conn_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	srv_h.add_child(_conn_dot)

	_conn_lbl = Label.new()
	_conn_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_conn_lbl.add_theme_font_size_override("font_size", 12)
	_conn_lbl.add_theme_color_override("font_color", UiTheme.MUTE)
	_conn_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	srv_h.add_child(_conn_lbl)


func _build_logo() -> Control:
	var box := Control.new()
	box.custom_minimum_size = Vector2(0, 108)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(v)

	var macau := Label.new()
	macau.text = "M A C A U  ·  澳 門"
	macau.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_manga_label(macau, UiTheme.font_num(), 13, Color("#ff6b7a"), 3, Vector2(0, 0))
	v.add_child(macau)

	var main_t := Label.new()
	main_t.text = "皇家新葡京"
	main_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_manga_label(main_t, UiTheme.font_brush(), 52, UiTheme.GOLD_HI, 7, Vector2(3, 5))
	var glint_sh := load("res://assets/shaders/gold_glint.gdshader") as Shader
	if glint_sh:
		var gm := ShaderMaterial.new()
		gm.shader = glint_sh
		main_t.material = gm
	v.add_child(main_t)

	var sub_row := HBoxContainer.new()
	sub_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sub_row.add_theme_constant_override("separation", 10)
	sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sub_row)

	var l_line := ColorRect.new()
	l_line.custom_minimum_size = Vector2(38, 2)
	l_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l_line.color = UiTheme.GOLD
	sub_row.add_child(l_line)

	var sub := Label.new()
	sub.text = "德州扑克"
	UiTheme.style_manga_label(sub, UiTheme.font_brush(), 21, UiTheme.BONE, 4, Vector2(2, 2))
	sub_row.add_child(sub)

	var r_line := ColorRect.new()
	r_line.custom_minimum_size = Vector2(38, 2)
	r_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r_line.color = UiTheme.GOLD
	sub_row.add_child(r_line)

	# Manga floating onomatopoeia "ザワ…" top-right
	var zawa := Label.new()
	zawa.text = "ザワ…"
	zawa.anchor_left = 1.0
	zawa.anchor_right = 1.0
	zawa.offset_left = -82
	zawa.offset_top = 4
	zawa.rotation_degrees = 12.0
	zawa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.style_manga_label(zawa, UiTheme.font_display(), 20, Color("#ff5a6e"), 4, Vector2(2, 2))
	box.add_child(zawa)

	return box


func _build_fighter_showcase() -> Control:
	var wrap := VBoxContainer.new()
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("separation", 8)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Luxury Art-Deco glass-framed 3D character showcase stage
	_stage_panel = PanelContainer.new()
	_stage_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage_panel.custom_minimum_size = Vector2(0, 250)
	_stage_panel.clip_contents = true
	var stage_sb := UiTheme.make_panel(Color("#12060ac8"), Color("#e8b84a99"), 20, 2, 0, 0)
	stage_sb.shadow_size = 16
	stage_sb.shadow_color = Color(0, 0, 0, 0.65)
	_stage_panel.add_theme_stylebox_override("panel", stage_sb)
	wrap.add_child(_stage_panel)

	var stage_inner := Control.new()
	stage_inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage_inner.clip_contents = true
	stage_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_panel.add_child(stage_inner)

	_stage_bg_rect = ColorRect.new()
	_stage_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg_sh := load("res://assets/shaders/macau_bg.gdshader") as Shader
	if bg_sh:
		var sm := ShaderMaterial.new()
		sm.shader = bg_sh
		sm.set_shader_parameter("ray_strength", 0.28)
		sm.set_shader_parameter("halftone_strength", 0.22)
		_stage_bg_rect.material = sm
	stage_inner.add_child(_stage_bg_rect)

	# Live 3D Hero HiDPI SubViewport (native physical screen resolution!)
	var vp_bundle := HeroRig3D.create_hidpi_viewport(stage_inner, true, Viewport.MSAA_2X)
	_hero_vp = vp_bundle["viewport"] as SubViewport

	var rig_info := HeroRig3D.setup_cinematic_stage(
		_hero_vp,
		UiTheme.GOLD,
		Vector3(0.16, 1.24, 3.40),
		Vector3(0.0, 1.12, 0.0),
		30.0
	)
	_hero_rim = rig_info["rim"]

	_hero_rig = HeroRig3D.new()
	_hero_vp.add_child(_hero_rig)

	# Interactive 360-degree drag-to-spin & tap-to-taunt layer on 3D hero showcase!
	var touch_zone := Control.new()
	touch_zone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	touch_zone.mouse_filter = Control.MOUSE_FILTER_STOP
	touch_zone.gui_input.connect(_on_stage_gui_input)
	stage_inner.add_child(touch_zone)

	# Smooth vertical gradient vignette inside stage (zero hard seam!) so legs blend & name pops
	var bottom_fade := TextureRect.new()
	bottom_fade.anchor_left = 0.0
	bottom_fade.anchor_right = 1.0
	bottom_fade.anchor_top = 0.56
	bottom_fade.anchor_bottom = 1.0
	bottom_fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bottom_fade.stretch_mode = TextureRect.STRETCH_SCALE
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.04, 0.015, 0.025, 0.0), Color(0.04, 0.015, 0.025, 0.82)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0.5, 0.0)
	gt.fill_to = Vector2(0.5, 1.0)
	bottom_fade.texture = gt
	bottom_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_inner.add_child(bottom_fade)

	# Subtle interactive hint top-left + live stance/expression/ultimate badge
	var hint_col := VBoxContainer.new()
	hint_col.position = Vector2(12, 10)
	hint_col.add_theme_constant_override("separation", 3)
	hint_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_inner.add_child(hint_col)

	var spin_hint := Label.new()
	spin_hint.text = "↔ 拖动旋转 · 点按互动"
	spin_hint.add_theme_font_override("font", UiTheme.font_ui())
	spin_hint.add_theme_font_size_override("font_size", 10)
	spin_hint.add_theme_color_override("font_color", Color("#f4ece288"))
	spin_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_col.add_child(spin_hint)

	_action_badge_lbl = Label.new()
	_action_badge_lbl.text = ""
	_action_badge_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_action_badge_lbl.add_theme_font_size_override("font_size", 11)
	_action_badge_lbl.add_theme_color_override("font_color", UiTheme.GOLD_HI)
	_action_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_col.add_child(_action_badge_lbl)

	# Top-right manga "ゴゴゴ"
	var gogo := Label.new()
	gogo.text = "ゴゴゴ"
	gogo.anchor_left = 1.0
	gogo.anchor_right = 1.0
	gogo.offset_left = -84
	gogo.offset_top = 8
	gogo.rotation_degrees = 10.0
	gogo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.style_manga_label(gogo, UiTheme.font_display(), 21, UiTheme.GOLD, 4, Vector2(2, 2))
	stage_inner.add_child(gogo)

	# Bottom-left character badge & calligraphy name
	var name_box := VBoxContainer.new()
	name_box.anchor_left = 0.0
	name_box.anchor_top = 1.0
	name_box.anchor_bottom = 1.0
	name_box.offset_left = 12
	name_box.offset_top = -78
	name_box.offset_bottom = -8
	name_box.add_theme_constant_override("separation", 2)
	name_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_inner.add_child(name_box)

	_hero_title_pill = PanelContainer.new()
	_hero_title_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_hero_title_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_box.add_child(_hero_title_pill)

	_hero_title_lbl = Label.new()
	_hero_title_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_hero_title_lbl.add_theme_font_size_override("font_size", 11)
	_hero_title_lbl.add_theme_color_override("font_color", UiTheme.INK)
	_hero_title_pill.add_child(_hero_title_lbl)

	_hero_name_lbl = Label.new()
	UiTheme.style_manga_label(_hero_name_lbl, UiTheme.font_brush(), 36, UiTheme.GOLD_HI, 5, Vector2(2, 3))
	name_box.add_child(_hero_name_lbl)

	# Bottom-right sleek 4-pill Stance / Expression / Ultimate / Fullscreen Cut-In showcase controls!
	var act_row := HBoxContainer.new()
	act_row.anchor_left = 1.0
	act_row.anchor_right = 1.0
	act_row.anchor_top = 1.0
	act_row.anchor_bottom = 1.0
	act_row.offset_left = -258
	act_row.offset_right = -10
	act_row.offset_top = -42
	act_row.offset_bottom = -10
	act_row.add_theme_constant_override("separation", 5)
	stage_inner.add_child(act_row)

	var btn_stance := Button.new()
	btn_stance.text = "站姿"
	btn_stance.focus_mode = Control.FOCUS_NONE
	btn_stance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_button(btn_stance, Color("#140810cc"), Color("#ffcf3a88"), UiTheme.BONE, 10, 11)
	btn_stance.pressed.connect(_on_cycle_stance)
	act_row.add_child(btn_stance)

	var btn_expr := Button.new()
	btn_expr.text = "表情"
	btn_expr.focus_mode = Control.FOCUS_NONE
	btn_expr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_button(btn_expr, Color("#140810cc"), Color("#ffcf3a88"), UiTheme.GOLD_HI, 10, 11)
	btn_expr.pressed.connect(_on_cycle_expression)
	act_row.add_child(btn_expr)

	var btn_ult := Button.new()
	btn_ult.text = "绝招"
	btn_ult.focus_mode = Control.FOCUS_NONE
	btn_ult.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_button(btn_ult, Color("#8a1026dd"), UiTheme.GOLD, Color.WHITE, 10, 11)
	btn_ult.pressed.connect(_on_cycle_ultimate)
	act_row.add_child(btn_ult)

	var btn_cutin := Button.new()
	btn_cutin.text = "大招"
	btn_cutin.focus_mode = Control.FOCUS_NONE
	btn_cutin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_button(btn_cutin, Color("#c8102eee"), UiTheme.GOLD_HI, UiTheme.GOLD_HI, 10, 11)
	btn_cutin.pressed.connect(func():
		Input.vibrate_handheld(28)
		AudioManager.play_sfx("click")
		preview_cutin_requested.emit(_selected_char)
	)
	act_row.add_child(btn_cutin)

	# Fighter picker tiles below stage
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(row)

	for f in Characters.FIGHTERS:
		var fid := int(f["id"])
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 56)
		b.text = "%s\n%s" % [str(f["glyph"]), str(f["name"])]
		b.pressed.connect(func(): _select_fighter(fid, true))
		row.add_child(b)
		_fighter_tiles.append(b)

	return wrap


func _process(delta: float) -> void:
	if _hero_rig and not _hero_dragging:
		_hero_drag_yaw = lerpf(_hero_drag_yaw, 0.0, minf(1.0, delta * 2.4))
		_hero_rig.rotation_degrees.y = _hero_drag_yaw + sin(Time.get_ticks_msec() * 0.0012) * 6.0


func _on_stage_gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_hero_dragging = true
			_hero_drag_moved = false
		else:
			if _hero_dragging and not _hero_drag_moved and _hero_rig:
				_stage_tap_count += 1
				if _stage_tap_count % 2 == 1:
					_on_cycle_expression()
				else:
					_on_cycle_ultimate()
			_hero_dragging = false
	elif ev is InputEventMouseMotion and _hero_dragging:
		if absf(ev.relative.x) > 2.0:
			_hero_drag_moved = true
		_hero_drag_yaw = wrapf(_hero_drag_yaw + ev.relative.x * 0.65, -180.0, 180.0)
		if _hero_rig:
			_hero_rig.rotation_degrees.y = _hero_drag_yaw


func _select_fighter(fid: int, play_fx: bool) -> void:
	_selected_char = fid
	AppSettings.character_id = fid
	AppSettings.save_settings()

	var f := Characters.get_fighter(fid)
	var col: Color = f["color"]
	var dark: Color = f["dark"]

	_hero_rig.load_hero(fid)
	if _hero_rim:
		_hero_rim.light_color = col
	if _stage_bg_rect.material is ShaderMaterial:
		var sm := _stage_bg_rect.material as ShaderMaterial
		sm.set_shader_parameter("top_color", dark.lightened(0.08))
		sm.set_shader_parameter("bottom_color", Color("#07050c"))
		sm.set_shader_parameter("ray_color", col)

	_hero_title_pill.add_theme_stylebox_override(
		"panel",
		UiTheme.make_panel(col, UiTheme.INK, 6, 2, 8, 2)
	)
	_hero_title_lbl.text = str(f["title"])
	_hero_name_lbl.text = str(f["name"])

	for i in range(_fighter_tiles.size()):
		var cf: Dictionary = Characters.FIGHTERS[i]
		var on := (i == fid)
		var b := _fighter_tiles[i]
		if on:
			UiTheme.style_button(b, cf["color"].lerp(cf["dark"], 0.35), UiTheme.GOLD, Color.WHITE, 12, 13)
		else:
			UiTheme.style_button(b, Color("#0c060ad8"), Color("#ffffff22"), UiTheme.MUTE, 12, 12)

	if _action_badge_lbl:
		_action_badge_lbl.text = "✦ 站姿 · %s" % _hero_rig.get_current_stance_name()

	if play_fx:
		AudioManager.play_sfx("click")
		AudioManager.play_voice(fid, "select", 1.0, true)
		var info := _hero_rig.play_expression("smug", 0, 1.6)
		if _action_badge_lbl:
			_action_badge_lbl.text = "✦ %s · %s" % [str(info["emotion_label"]), str(info["label"])]


func _on_cycle_stance() -> void:
	if _hero_rig == null:
		return
	Input.vibrate_handheld(12)
	AudioManager.play_sfx("click")
	var sname := _hero_rig.cycle_idle_stance()
	if _action_badge_lbl:
		_action_badge_lbl.text = "✦ 站姿 · %s" % sname


func _on_cycle_expression() -> void:
	if _hero_rig == null:
		return
	Input.vibrate_handheld(14)
	AudioManager.play_sfx("click")
	var info := _hero_rig.play_expression("", -1, 1.8)
	AudioManager.play_voice(_selected_char, str(info["voice"]), 1.0, true)
	if _action_badge_lbl:
		_action_badge_lbl.text = "✦ 表情[%s %d/3] · %s" % [str(info["emotion_label"]), int(info["variant"]) + 1, str(info["label"])]


func _on_cycle_ultimate() -> void:
	if _hero_rig == null:
		return
	Input.vibrate_handheld(22)
	AudioManager.play_sfx("click")
	var info := _hero_rig.play_ultimate(-1, 2.3)
	AudioManager.play_voice(_selected_char, str(info["voice"]), 1.0, true)
	if _action_badge_lbl:
		_action_badge_lbl.text = "★ 绝招 %d/3 · %s" % [int(info["variant"]) + 1, str(info["label"])]


func _refresh_connection_ui() -> void:
	var ok := NetworkClient.is_ws_connected()
	_conn_dot.color = UiTheme.JADE if ok else UiTheme.BLOOD
	var short_url := AppSettings.server_url.replace("ws://", "").replace("wss://", "").replace("/ws", "")
	_conn_lbl.text = ("已连接 · " + short_url) if ok else ("未连接 · 点此设置服务器")
	_conn_lbl.add_theme_color_override("font_color", UiTheme.BONE if ok else Color("#ff8a96"))
	_create_btn.disabled = not ok
	_join_btn.disabled = not ok
	_create_btn.queue_redraw()
	_join_btn.queue_redraw()

	var can_resume := ok and not AppSettings.last_room_code.is_empty() and not AppSettings.last_reconnect_token.is_empty()
	_resume_btn.visible = can_resume
	if can_resume:
		_resume_btn.set_content("回到牌桌 #" + AppSettings.last_room_code, "", "jade")


func _on_lan_discovered(info: Dictionary) -> void:
	if not NetworkClient.is_ws_connected() and (AppSettings.server_url.contains("127.0.0.1") or AppSettings.server_url.is_empty()):
		var u := str(info.get("url", ""))
		if not u.is_empty():
			NetworkClient.connect_to(u)
			toast_requested.emit("已自动发现并连接局域网牌桌", false)


# ---- Mobile BottomSheets ----

func _open_create_sheet() -> void:
	if _sheet == null:
		return
	AudioManager.play_sfx("click")
	var body := _sheet.open_sheet("创建牌桌", 580.0)

	var chips_opts: Array[Dictionary] = []
	for v in CHIPS_OPTS:
		chips_opts.append({"label": "%dK" % (v / 1000), "value": v})
	BottomSheet.add_segmented(body, "初始筹码", chips_opts, _cfg_chips, func(v): _cfg_chips = int(v))

	var blind_opts: Array[Dictionary] = []
	for i in range(BLIND_OPTS.size()):
		blind_opts.append({"label": "%d/%d" % [BLIND_OPTS[i]["sb"], BLIND_OPTS[i]["bb"]], "value": i})
	BottomSheet.add_segmented(body, "盲注级别", blind_opts, _cfg_blind_idx, func(v): _cfg_blind_idx = int(v))

	var ante_opts: Array[Dictionary] = []
	for v in ANTE_OPTS:
		ante_opts.append({"label": "无" if v == 0 else str(v), "value": v})
	BottomSheet.add_segmented(body, "前注 (Ante)", ante_opts, _cfg_ante, func(v): _cfg_ante = int(v))

	var seat_opts: Array[Dictionary] = []
	for v in SEAT_OPTS:
		seat_opts.append({"label": "%d人" % v, "value": v})
	BottomSheet.add_segmented(body, "最大人数", seat_opts, _cfg_seats, func(v): _cfg_seats = int(v))

	var bot_opts: Array[Dictionary] = []
	for v in BOT_OPTS:
		bot_opts.append({"label": "无" if v == 0 else str(v), "value": v})
	BottomSheet.add_segmented(body, "开局机器人", bot_opts, _cfg_bots, func(v): _cfg_bots = int(v))

	var lv_opts: Array[Dictionary] = []
	for lv in Characters.BOT_LEVELS:
		lv_opts.append({"label": str(lv["label"]), "value": str(lv["id"])})
	BottomSheet.add_segmented(body, "机器人水平", lv_opts, _cfg_bot_level, func(v): _cfg_bot_level = str(v))

	var st_opts: Array[Dictionary] = []
	for st in Characters.BOT_STYLES:
		st_opts.append({"label": str(st["label"]), "value": str(st["id"])})
	BottomSheet.add_segmented(body, "机器人风格", st_opts, _cfg_bot_style, func(v): _cfg_bot_style = str(v))

	var timer_opts: Array[Dictionary] = []
	for v in TIMER_OPTS:
		timer_opts.append({"label": "不限" if v == 0 else "%ds" % v, "value": v})
	BottomSheet.add_segmented(body, "思考时间", timer_opts, _cfg_timer, func(v): _cfg_timer = int(v))

	var go_btn := SkewButton.new("开桌发牌  →", "gold", "", 19)
	go_btn.custom_minimum_size = Vector2(0, 56)
	go_btn.pressed.connect(func():
		_sheet.close_sheet()
		_submit_create_room()
	)
	_sheet.set_footer(go_btn)


func _open_join_sheet() -> void:
	if _sheet == null:
		return
	AudioManager.play_sfx("click")
	var body := _sheet.open_sheet("加入牌桌", 320.0)

	var hint := Label.new()
	hint.text = "输入房主分享的 6 位数字房间号"
	hint.add_theme_color_override("font_color", UiTheme.MUTE)
	body.add_child(hint)

	var boxes_row := HBoxContainer.new()
	boxes_row.add_theme_constant_override("separation", 6)
	body.add_child(boxes_row)

	var digit_panels: Array[PanelContainer] = []
	var digit_labels: Array[Label] = []
	for _i in range(6):
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.custom_minimum_size = Vector2(0, 58)
		p.add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#0d060bcc"), Color("#ffffff28"), 10, 2, 0, 0))
		boxes_row.add_child(p)
		digit_panels.append(p)

		var l := Label.new()
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_override("font", UiTheme.font_num())
		l.add_theme_font_size_override("font_size", 28)
		p.add_child(l)
		digit_labels.append(l)

	var code_edit := LineEdit.new()
	code_edit.placeholder_text = "点此输入 6 位房号"
	code_edit.max_length = 6
	code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	UiTheme.style_input(code_edit, 10)
	body.add_child(code_edit)

	var enter_btn := SkewButton.new("进入牌桌  →", "crimson", "", 19)
	enter_btn.custom_minimum_size = Vector2(0, 54)
	enter_btn.disabled = true
	body.add_child(enter_btn)

	code_edit.text_changed.connect(func(raw: String):
		var clean := ""
		for ch in raw:
			if ch >= "0" and ch <= "9":
				clean += ch
		if clean != raw:
			code_edit.text = clean
			code_edit.caret_column = clean.length()
		for i in range(6):
			if i < clean.length():
				digit_labels[i].text = clean[i]
				digit_labels[i].add_theme_color_override("font_color", UiTheme.INK)
				digit_panels[i].add_theme_stylebox_override("panel", UiTheme.make_panel(UiTheme.GOLD, UiTheme.INK, 10, 2, 0, 0))
			else:
				digit_labels[i].text = ""
				var active := (i == clean.length())
				digit_panels[i].add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#0d060bcc"), UiTheme.GOLD if active else Color("#ffffff24"), 10, 2, 0, 0))
		enter_btn.disabled = clean.length() < 6
		enter_btn.queue_redraw()
		if clean.length() == 6:
			_sheet.close_sheet()
			_submit_join_room(clean)
	)
	enter_btn.pressed.connect(func():
		if code_edit.text.length() == 6:
			_sheet.close_sheet()
			_submit_join_room(code_edit.text)
	)


func _open_avatar_sheet() -> void:
	if _sheet == null:
		return
	AudioManager.play_sfx("click")
	var body := _sheet.open_sheet("选择牌桌头像", 290.0)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	body.add_child(grid)

	for av in Characters.AVATARS:
		var aid := int(av["id"])
		var wrap := CenterContainer.new()
		wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(wrap)

		var btn := Button.new()
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(66, 66)
		btn.pressed.connect(func():
			AudioManager.play_sfx("chip")
			_selected_avatar = aid
			AppSettings.avatar_id = aid
			AppSettings.save_settings()
			_avatar_badge.set_avatar(aid, 48.0, false)
			_sheet.close_sheet()
		)
		wrap.add_child(btn)

		var badge := AvatarBadge.new(aid, 60.0)
		badge.position = Vector2(3, 3)
		if aid == _selected_avatar:
			badge.ring_color = UiTheme.GOLD
		btn.add_child(badge)


func _open_server_sheet() -> void:
	if _sheet == null:
		return
	AudioManager.play_sfx("click")
	var body := _sheet.open_sheet("服务器与局域网设置", 340.0)

	var edit := LineEdit.new()
	edit.text = AppSettings.server_url
	edit.placeholder_text = "ws://192.168.x.x:3000/ws"
	UiTheme.style_input(edit, 10)
	body.add_child(edit)

	var conn_b := SkewButton.new("连接服务器", "gold", "", 17)
	conn_b.custom_minimum_size = Vector2(0, 50)
	conn_b.pressed.connect(func():
		NetworkClient.connect_to(edit.text)
		_sheet.close_sheet()
	)
	body.add_child(conn_b)

	if not NetworkClient.discovered_lan_servers.is_empty():
		var lan_lbl := Label.new()
		lan_lbl.text = "同 Wi-Fi 自动发现的局域网牌桌："
		lan_lbl.add_theme_color_override("font_color", UiTheme.GOLD)
		body.add_child(lan_lbl)
		for u in NetworkClient.discovered_lan_servers.keys():
			var item: Dictionary = NetworkClient.discovered_lan_servers[u]
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.text = "%s (%s)" % [str(item["name"]), str(item["ip"])]
			UiTheme.style_button(b, Color("#172554"), UiTheme.CYAN, UiTheme.BONE, 10, 14)
			b.pressed.connect(func():
				NetworkClient.connect_to(str(item["url"]))
				_sheet.close_sheet()
			)
			body.add_child(b)


# ---- Network Calls ----

func _effective_name() -> String:
	var n := _name_edit.text.strip_edges()
	return n if not n.is_empty() else "濠江赌神"


func _submit_create_room() -> void:
	_selected_char = AppSettings.character_id
	_selected_avatar = AppSettings.avatar_id
	var b: Dictionary = BLIND_OPTS[_cfg_blind_idx]
	var actual_bots := mini(_cfg_bots, _cfg_seats - 1)
	var res := await NetworkClient.request("room:create", {
		"playerName": _effective_name(),
		"avatarId": _selected_avatar,
		"characterId": _selected_char,
		"config": {
			"maxPlayers": _cfg_seats,
			"initialChips": maxi(int(b["bb"]) * 5, _cfg_chips),
			"smallBlind": int(b["sb"]),
			"bigBlind": int(b["bb"]),
			"ante": _cfg_ante,
			"turnSeconds": _cfg_timer,
		},
		"bots": actual_bots,
		"botLevel": _cfg_bot_level,
		"botStyle": _cfg_bot_style,
	})
	if not bool(res.get("ok", false)):
		toast_requested.emit(str(res.get("error", "创建房间失败")), true)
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


func _submit_join_room(code: String) -> void:
	_selected_char = AppSettings.character_id
	_selected_avatar = AppSettings.avatar_id
	var payload := {
		"roomCode": code,
		"playerName": _effective_name(),
		"avatarId": _selected_avatar,
		"characterId": _selected_char,
	}
	if code == AppSettings.last_room_code and not AppSettings.last_reconnect_token.is_empty():
		payload["reconnectToken"] = AppSettings.last_reconnect_token

	var res := await NetworkClient.request("room:join", payload)
	if not bool(res.get("ok", false)):
		toast_requested.emit(str(res.get("error", "加入房间失败")), true)
		return
	var data: Dictionary = res.get("data", {})
	GameState.set_session(
		str(data.get("roomCode", "")),
		str(data.get("playerId", "")),
		str(data.get("reconnectToken", "")),
		data.get("snapshot", {})
	)
	AudioManager.play_voice(_selected_char, "sit", 0.9, true)
	entered_room.emit()


func _on_resume_last_room() -> void:
	var res := await NetworkClient.request("room:reconnect", {
		"roomCode": AppSettings.last_room_code,
		"reconnectToken": AppSettings.last_reconnect_token,
	})
	if not bool(res.get("ok", false)):
		AppSettings.clear_session()
		_refresh_connection_ui()
		toast_requested.emit(str(res.get("error", "上局房间已关闭")), true)
		return
	var data: Dictionary = res.get("data", {})
	GameState.set_session(
		str(data.get("roomCode", "")),
		str(data.get("playerId", "")),
		str(data.get("reconnectToken", "")),
		data.get("snapshot", {})
	)
	entered_room.emit()


## Drifting golden casino bokeh dust motes & subtle floating crimson card backs
class _MacauAmbience extends Control:
	var _t: float = 0.0
	var _card_tex: Texture2D
	var _motes: Array[Dictionary] = []

	func _ready() -> void:
		_card_tex = load("res://assets/textures/card_back.png") as Texture2D
		for i in range(22):
			_motes.append({
				"x": fmod(float(i * 73 + 19), 100.0) / 100.0,
				"y": fmod(float(i * 41 + 11), 100.0) / 100.0,
				"r": 1.6 + fmod(float(i * 17), 3.2),
				"spd": 0.015 + fmod(float(i * 13), 25.0) / 1000.0,
				"ph": float(i) * 1.1,
			})

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		for m in _motes:
			var y_n := fposmod(float(m["y"]) - _t * float(m["spd"]), 1.0)
			var x_p := float(m["x"]) * w + sin(_t * 0.9 + float(m["ph"])) * 10.0
			var y_p := y_n * h
			var a := (0.25 + 0.35 * sin(_t * 2.1 + float(m["ph"]))) * sin(y_n * PI)
			draw_circle(Vector2(x_p, y_p), float(m["r"]), Color(1.0, 0.86, 0.45, maxf(0.0, a)))

		if _card_tex:
			for k in range(3):
				var fx := w * (0.08 if k % 2 == 0 else 0.92)
				var fy := h * (0.18 + float(k) * 0.22) + sin(_t * 0.8 + float(k) * 1.7) * 12.0
				draw_set_transform(Vector2(fx, fy), sin(_t * 0.5 + float(k)) * 0.22, Vector2.ONE)
				draw_texture_rect(_card_tex, Rect2(-15, -21, 30, 42), false, Color(1, 1, 1, 0.16))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

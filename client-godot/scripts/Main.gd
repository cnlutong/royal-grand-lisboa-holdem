extends Control

## Root scene orchestrator:
## - True edge-to-edge fullscreen Macau backgrounds with per-view safe-area inset propagation
## - Dedicated CanvasLayer stack:
##   layer 0  : LobbyView / TableView / TableMotion
##   layer 40 : Shared global BottomSheet (always above seats, never overlapped!)
##   layer 80 : Floating Toast notification banner

var _last_back_ms := -300
var _stage_root: Control
var _auth := preload("res://scripts/ui/AuthView.gd").new()
var _home: HomeView
var _lobby: LobbyView
var _table: TableView
var _navigation := preload("res://scripts/ui/BottomNavigation.gd").new()
var _sheet: BottomSheet
var _table_fx: TableMotion
var _director: FxDirector
var _transition := preload("res://scripts/fx/RoomTransition.gd").new()
var _toast_panel: PanelContainer
var _toast_lbl: Label
var _toast_tween: Tween


func _ready() -> void:
	_setup_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_tree()
	GameState.fast_entry_started.connect(_prepare_fast_entry)
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	if NetworkClient.account.is_empty():
		_show_auth()
	else:
		_show_home()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		_request_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_request_back()


func _request_back() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_back_ms < 250:
		return
	_last_back_ms = now
	if _transition.visible:
		_transition.skip()
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit and DisplayServer.virtual_keyboard_get_height() > 0:
		focus.release_focus()
		DisplayServer.virtual_keyboard_hide()
		return
	if _sheet.visible:
		_sheet.go_back()
		return
	if _table.visible:
		_table.go_back()
		return
	if _lobby.visible:
		_lobby.go_back()
		return
	if CinemaCast.mode in ["gallery", "theme"]:
		CinemaCast.dismiss_preview()
		AudioManager.stop_all_voices()
		return
	if _auth.visible and _auth.go_back():
		return
	if _home.visible and _home._joining:
		return
	_confirm_exit()


func _confirm_exit() -> void:
	var hint := "退出后会保留登录状态。" if not NetworkClient.account.is_empty() else "确定要离开游戏吗？"
	_sheet.confirm("退出游戏？", hint, "退出游戏", _quit_game, "继续游戏")


func _quit_game() -> void:
	if _sheet.visible and not _sheet.closing and (_home.visible or _auth.visible):
		get_tree().quit()


func _setup_theme() -> void:
	var t := Theme.new()
	t.default_font = UiTheme.font_ui()
	t.default_font_size = 14
	theme = t


func _build_tree() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = UiTheme.BG_DARK
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# Full-bleed stage root
	_stage_root = Control.new()
	_stage_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage_root)

	# Global top-layer BottomSheet (layer 70 — strictly above TableView, Showdown card & FX overlays!)
	var sheet_layer := CanvasLayer.new()
	sheet_layer.layer = 70
	add_child(sheet_layer)
	_sheet = BottomSheet.new()
	sheet_layer.add_child(_sheet)

	_auth.sheet = _sheet
	_auth.signed_in.connect(_show_home)
	NetworkClient.login_restored.connect(_show_home)
	_auth.server_requested.connect(func(): _lobby.open_server_config_sheet())
	NetworkClient.signed_out.connect(_show_auth)
	NetworkClient.room_entry_recovered.connect(_show_table.bind(false))
	NetworkClient.room_restore_failed.connect(func(reason: String):
		_show_home()
		show_toast(reason, true)
	)
	_stage_root.add_child(_auth)

	_home = HomeView.new()
	_home.hide()
	_home.bind_sheet(_sheet)
	_home.exit_requested.connect(_confirm_exit)
	_home.before_create = _before_create
	_home.entered_room.connect(_show_table)
	_home.open_characters_requested.connect(_show_lobby)
	_home.open_create_room_requested.connect(func(): _lobby.open_create_room_sheet())
	_home.open_join_room_requested.connect(func(): _lobby.open_join_room_sheet())
	_home.open_server_config_requested.connect(func(): _lobby.open_server_config_sheet(_home._open_settings.bind(2)))
	_home.toast_requested.connect(show_toast)
	_stage_root.add_child(_home)

	_lobby = LobbyView.new()
	_lobby.bind_sheet(_sheet)
	_lobby.before_create = _before_create
	_lobby.entered_room.connect(_show_table)
	_lobby.back_to_home_requested.connect(_show_home)
	_lobby.toast_requested.connect(show_toast)
	_lobby.visible = false
	_stage_root.add_child(_lobby)

	_table = TableView.new()
	_table.bind_sheet(_sheet)
	_table.leave_completed.connect(_leave_table)
	_table.toast_requested.connect(show_toast)
	_table.visible = false
	_stage_root.add_child(_table)

	sheet_layer.add_child(_navigation)
	_navigation.selected.connect(_select_section)
	for view in [_home, _lobby, _sheet, _sheet._sheet_panel]:
		view.visibility_changed.connect(_sync_navigation)
	_sync_navigation()

	# Keep the same screen coordinates as the table. A separate CanvasLayer
	# would put flying chips above the price and the decision clock.
	_table_fx = TableMotion.new()
	add_child(_table_fx)

	_director = FxDirector.new()
	add_child(_director)
	_director.bind(_table_fx, _table)

	var transition_layer := CanvasLayer.new()
	transition_layer.layer = 75
	add_child(transition_layer)
	transition_layer.add_child(_transition)
	_transition.departure_finished.connect(func():
		if _home.visible and not _sheet.visible and AppSettings.high_fx_quality:
			_home._showcase.introduce()
	)

	# Layer 80: Floating Toast banner
	var toast_layer := CanvasLayer.new()
	toast_layer.layer = 80
	add_child(toast_layer)

	_toast_panel = PanelContainer.new()
	_toast_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_toast_panel.anchor_left = 0.08
	_toast_panel.anchor_right = 0.92
	_toast_panel.anchor_top = 0.0
	_toast_panel.anchor_bottom = 0.0
	_toast_panel.offset_top = 48
	_toast_panel.offset_bottom = 92
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.visible = false
	toast_layer.add_child(_toast_panel)

	_toast_lbl = Label.new()
	_toast_lbl.add_theme_color_override("font_shadow_color", Color.BLACK)
	_toast_lbl.add_theme_constant_override("shadow_offset_y", 2)
	_toast_lbl.add_theme_color_override("font_outline_color", Color("#000000bb"))
	_toast_lbl.add_theme_constant_override("outline_size", 3)
	_toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_toast_lbl.add_theme_font_size_override("font_size", 14)
	_toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_child(_toast_lbl)


func _apply_safe_area() -> void:
	var screen_size := Vector2(DisplayServer.window_get_size())
	var vp_size := get_viewport_rect().size
	var safe := DisplayServer.get_display_safe_area()

	var left_pad := 0
	var right_pad := 0
	var top_pad := 0
	var bottom_pad := 0

	if screen_size.x > 0.0 and screen_size.y > 0.0 and safe.size.x > 0 and safe.size.y > 0:
		var sx := vp_size.x / screen_size.x
		var sy := vp_size.y / screen_size.y
		left_pad = maxi(0, int(ceil(float(safe.position.x) * sx)))
		top_pad = maxi(0, int(ceil(float(safe.position.y) * sy)))
		var right_inset := screen_size.x - float(safe.position.x + safe.size.x)
		var bottom_inset := screen_size.y - float(safe.position.y + safe.size.y)
		right_pad = maxi(0, int(ceil(right_inset * sx)))
		bottom_pad = maxi(0, int(ceil(bottom_inset * sy)))

	_auth.apply_safe_insets(top_pad, bottom_pad, left_pad, right_pad)
	_home.apply_safe_insets(top_pad, bottom_pad, left_pad, right_pad)
	_lobby.apply_safe_insets(top_pad, bottom_pad, left_pad, right_pad)
	_table.apply_safe_insets(top_pad, bottom_pad, left_pad, right_pad)
	_navigation.apply_safe_insets(bottom_pad, left_pad, right_pad)
	_sheet.apply_safe_insets(top_pad, bottom_pad, left_pad, right_pad)

	_toast_panel.offset_top = float(top_pad + 12)
	_toast_panel.offset_bottom = float(top_pad + 54)


func _sync_navigation() -> void:
	var section := -1
	if _sheet.visible:
		if _sheet.page and not _sheet._sheet_panel.visible:
			section = _sheet.page.nav_index
	elif _lobby.visible:
		section = 1
	elif _home.visible:
		section = 0
	_navigation.set_active(section)


func _select_section(index: int) -> void:
	if index >= 2 and _navigation.active == index and _sheet.page:
		_sheet.page.scroll.glide_to(0)
		return
	if index == 0:
		if _lobby.visible:
			_show_home()
		elif _sheet.page:
			_home._return_to_hall()
		else:
			_home._reset_stage()
	elif index == 1:
		if _lobby.visible:
			_lobby._stage.rest()
		else:
			_show_lobby()
	else:
		_show_home(false, index)


func _show_auth() -> void:
	_transition.stop()
	CinemaCast.cancel()
	_sheet.close_sheet(true)
	_home.hide()
	_lobby.hide()
	_table.hide()
	_auth.show()


func _show_home(play_intro := true, section := 0) -> void:
	_transition.stop()
	CinemaCast.cancel()
	if NetworkClient.account.is_empty():
		_show_auth()
		return
	_auth.hide()
	_lobby.sync_name()
	AudioManager.stop_all_voices()
	_sheet.close_sheet(true)
	var introduce := play_intro and not _home.visible
	_home.visible = true
	_lobby.visible = false
	_table.visible = false
	# Other tabs use the home layout underneath. Draw only when the hall is revealed.
	match section:
		2: _home._open_records()
		3: _home._open_leaderboard()
		4: _home._open_account()
		_: _home.on_entered_home(introduce)


func _show_lobby() -> void:
	_transition.stop()
	CinemaCast.cancel()
	AudioManager.stop_all_voices()
	_sheet.close_sheet(true)
	_home.visible = false
	_lobby.visible = true
	_table.visible = false
	_lobby.on_entered_lobby()


func _leave_table(actor: int) -> void:
	var fast := GameState.left_fast
	_show_home(false)
	if fast: return
	if _home.visible and not _transition.play(actor, false) and AppSettings.high_fx_quality:
		_home._showcase.introduce()


func _prepare_fast_entry() -> void:
	_transition.stop()
	CinemaCast.cancel()
	AudioManager.stop_sfx()
	AudioManager.stop_all_voices()
	_table_fx.clear()


func _before_create(actor: int, mode := "normal") -> bool:
	if mode == "fast":
		GameState.preview_entry(true)
		return true
	CinemaCast.cancel()
	AudioManager.stop_all_voices()
	if actor >= 0: AudioManager.play_voice(actor, "sit", 1.0, false)
	return await _transition.before_create(actor)


func _show_table(animate := true) -> void:
	animate = animate and not _table.visible and not GameState.is_fast()
	_transition.stop()
	CinemaCast.cancel()
	if not GameState.is_fast(): AudioManager.stop_all_voices()
	_sheet.close_sheet(true)
	_home.visible = false
	_lobby.visible = false
	_table.visible = true
	_table.on_entered_table()
	if not animate or GameState.is_my_turn(): return
	var cid := int(GameState.get_my_seat().get("characterId", AppSettings.character_id))
	if not _transition.play(cid, true) and CinemaCast.has_actor(cid):
		_director.play_action(GameState.get_my_seat(),"T01")
	if cid>=0 and not CinemaCast.table_mix: AudioManager.play_voice(cid, "sit", 1.0, false)


func show_toast(msg: String, is_error: bool = false) -> void:
	_toast_lbl.text = msg
	_toast_lbl.add_theme_color_override("font_color", Color("#ffaaa1") if is_error else Color.WHITE)

	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_panel.visible = true
	_toast_panel.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, 0.14)
	_toast_tween.tween_interval(2.2)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.28)
	_toast_tween.tween_callback(func(): _toast_panel.visible = false)

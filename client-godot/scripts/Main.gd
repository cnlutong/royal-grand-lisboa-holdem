extends Control

## Root scene orchestrator:
## - True edge-to-edge fullscreen Macau backgrounds with per-view safe-area inset propagation
## - Dedicated CanvasLayer stack:
##   layer 0  : LobbyView / TableView
##   layer 40 : Shared global BottomSheet (always above seats, never overlapped!)
##   layer 35 : TableMotion (chips, cards and reveals)
##   layer 80 : Floating Toast notification banner

var _last_back_ms := -300
var _stage_root: Control
var _auth := preload("res://scripts/ui/AuthView.gd").new()
var _home: HomeView
var _lobby: LobbyView
var _table: TableView
var _sheet: BottomSheet
var _table_fx: TableMotion
var _director: FxDirector
var _toast_panel: PanelContainer
var _toast_lbl: Label
var _toast_tween: Tween


func _ready() -> void:
	# Cap at 60 FPS so ProMotion (120Hz) iPads do not overheat during video playback
	Engine.max_fps = 60
	_setup_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_tree()
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	_show_auth()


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

	_auth.signed_in.connect(_show_home)
	NetworkClient.login_restored.connect(_show_home)
	_auth.server_requested.connect(func(): _lobby.open_server_config_sheet())
	NetworkClient.signed_out.connect(_show_auth)
	NetworkClient.room_entry_recovered.connect(_show_table)
	NetworkClient.room_restore_failed.connect(func(reason: String):
		_show_home()
		show_toast(reason, true)
	)
	_stage_root.add_child(_auth)

	_home = HomeView.new()
	_home.bind_sheet(_sheet)
	_home.exit_requested.connect(_confirm_exit)
	_home.entered_room.connect(_show_table)
	_home.open_characters_requested.connect(_show_lobby)
	_home.open_create_room_requested.connect(func(): _lobby.open_create_room_sheet())
	_home.open_join_room_requested.connect(func(): _lobby.open_join_room_sheet())
	_home.open_server_config_requested.connect(func(): _lobby.open_server_config_sheet(_home._open_settings))
	_home.toast_requested.connect(show_toast)
	_stage_root.add_child(_home)

	_lobby = LobbyView.new()
	_lobby.bind_sheet(_sheet)
	_lobby.entered_room.connect(_show_table)
	_lobby.back_to_home_requested.connect(_show_home)
	_lobby.section_requested.connect(func(index: int):
		_show_home(false)
		if index == 2:
			_home._open_records()
		else:
			_home._open_account()
	)
	_lobby.toast_requested.connect(show_toast)
	_lobby.preview_allin_requested.connect(_on_preview_allin)
	_lobby.visible = false
	_stage_root.add_child(_lobby)

	_table = TableView.new()
	_table.bind_sheet(_sheet)
	_table.leave_completed.connect(_show_home)
	_table.toast_requested.connect(show_toast)
	_table.visible = false
	_stage_root.add_child(_table)

	# Layer 35: Table motion below dialogs
	var tfx_layer := CanvasLayer.new()
	tfx_layer.layer = 35
	add_child(tfx_layer)
	_table_fx = TableMotion.new()
	tfx_layer.add_child(_table_fx)

	_director = FxDirector.new()
	add_child(_director)
	_director.bind(_table_fx, _table)

	# Layer 80: Floating Toast banner
	var toast_layer := CanvasLayer.new()
	toast_layer.layer = 80
	add_child(toast_layer)

	_toast_panel = PanelContainer.new()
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
	_sheet.apply_safe_insets(top_pad, bottom_pad, left_pad, right_pad)

	_toast_panel.offset_top = float(top_pad + 12)
	_toast_panel.offset_bottom = float(top_pad + 54)


func _show_auth() -> void:
	CinemaCast.cancel()
	_sheet.close_sheet(true)
	_home.hide()
	_lobby.hide()
	_table.hide()
	_auth.show()


func _show_home(play_intro := true) -> void:
	CinemaCast.cancel()
	if NetworkClient.account.is_empty():
		_show_auth()
		return
	_auth.hide()
	_lobby.sync_name()
	AudioManager.stop_all_voices()
	_sheet.close_sheet(true)
	var introduce := play_intro and not _table.visible and not _home.visible
	_home.visible = true
	_lobby.visible = false
	_table.visible = false
	_home.on_entered_home(introduce)


func _show_lobby() -> void:
	CinemaCast.cancel()
	AudioManager.stop_all_voices()
	_sheet.close_sheet(true)
	_home.visible = false
	_lobby.visible = true
	_table.visible = false
	_lobby.on_entered_lobby()


func _show_table() -> void:
	CinemaCast.cancel()
	AudioManager.stop_all_voices()
	_sheet.close_sheet(true)
	_home.visible = false
	_lobby.visible = false
	_table.visible = true
	_table.on_entered_table()
	var cid := int(GameState.get_my_seat().get("characterId", -1))
	if CinemaCast.has_actor(cid):
		_director.play_action(GameState.get_my_seat(),"T01")
	if cid>=0: AudioManager.play_voice(cid, "sit", 1.0, false)


func _on_preview_allin(char_id: int) -> void:
	if CinemaCast.has_actor(char_id):
		_lobby._action_badge_lbl.text = "全押"
		_lobby._stage.clip("C03")


func show_toast(msg: String, is_error: bool = false) -> void:
	var bg := Color("#991b1bf4") if is_error else Color("#065f46f4")
	_toast_panel.add_theme_stylebox_override("panel", UiTheme.make_panel(bg, UiTheme.GOLD if not is_error else UiTheme.INK, 12, 2, 14, 8))
	_toast_lbl.text = msg
	_toast_lbl.add_theme_color_override("font_color", Color.WHITE)

	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_panel.visible = true
	_toast_panel.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, 0.14)
	_toast_tween.tween_interval(2.2)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.28)
	_toast_tween.tween_callback(func(): _toast_panel.visible = false)

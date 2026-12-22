extends Control

## Root scene orchestrator:
## - True edge-to-edge fullscreen Macau backgrounds with per-view safe-area inset propagation
## - Dedicated CanvasLayer stack:
##   layer 0  : LobbyView / TableView (with screen shake)
##   layer 40 : Shared global BottomSheet (always above seats, never overlapped!)
##   layer 45 : TableFx3D (3D gold coins, spinning chips, fluttering bills, cards, shockwaves, shatter!)
##   layer 55 : HeroCutInStage (full-screen 3D Character Cut-Ins + Spirit Stand + 6 signature abilities!)
##   layer 60 : MangaOverlay (per-seat SFX, speedlines, impact frames, stamps, rolling +Amount, freeze!)
##   layer 80 : Floating Toast notification banner

var _stage_root: Control
var _home: HomeView
var _lobby: LobbyView
var _table: TableView
var _sheet: BottomSheet
var _table_fx: TableFx3D
var _cutin: HeroCutInStage
var _manga: MangaOverlay
var _director: FxDirector
var _toast_panel: PanelContainer
var _toast_lbl: Label
var _toast_tween: Tween
var _shake_tween: Tween


func _ready() -> void:
	# Cap at 60 FPS so ProMotion (120Hz) iPads do not overheat rendering 3D stages
	Engine.max_fps = 60
	_setup_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_tree()
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	_show_home()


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

	# Full-bleed stage root (receives screen shake without clipping safe-area backgrounds)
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

	_home = HomeView.new()
	_home.bind_sheet(_sheet)
	_home.entered_room.connect(_show_table)
	_home.open_characters_requested.connect(_show_lobby)
	_home.open_create_room_requested.connect(func(): _lobby.open_create_room_sheet())
	_home.open_join_room_requested.connect(func(): _lobby.open_join_room_sheet())
	_home.open_server_config_requested.connect(func(): _lobby.open_server_config_sheet())
	_home.toast_requested.connect(show_toast)
	_stage_root.add_child(_home)

	_lobby = LobbyView.new()
	_lobby.bind_sheet(_sheet)
	_lobby.entered_room.connect(_show_table)
	_lobby.back_to_home_requested.connect(_show_home)
	_lobby.toast_requested.connect(show_toast)
	_lobby.preview_cutin_requested.connect(_on_preview_cutin)
	_lobby.visible = false
	_stage_root.add_child(_lobby)

	_table = TableView.new()
	_table.bind_sheet(_sheet)
	_table.leave_completed.connect(_show_home)
	_table.toast_requested.connect(show_toast)
	_table.visible = false
	_stage_root.add_child(_table)

	# Layer 45: Fullscreen 3D Table FX (coins, chips, bills, cards, shockwaves, aura, shatter)
	var tfx_layer := CanvasLayer.new()
	tfx_layer.layer = 45
	add_child(tfx_layer)
	_table_fx = TableFx3D.new()
	tfx_layer.add_child(_table_fx)

	# Layer 55: Fullscreen 3D Character Cut-In Stage (Hero + Spirit + 6 signature 3D abilities)
	var cutin_layer := CanvasLayer.new()
	cutin_layer.layer = 55
	add_child(cutin_layer)
	_cutin = HeroCutInStage.new()
	_cutin.shake_requested.connect(_do_screen_shake)
	cutin_layer.add_child(_cutin)

	# Layer 60: 2D Manga Overlay (speedlines, SFX, stamps, rolling +Amount, defeat freeze)
	var manga_layer := CanvasLayer.new()
	manga_layer.layer = 60
	add_child(manga_layer)
	_manga = MangaOverlay.new()
	_manga.shake_requested.connect(_do_screen_shake)
	manga_layer.add_child(_manga)

	_director = FxDirector.new()
	add_child(_director)
	_director.bind(_manga, _table_fx, _cutin, _table)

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


func _do_screen_shake(strength: float) -> void:
	if _shake_tween and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_tween = create_tween()
	for _i in range(6):
		var off := Vector2(randf_range(-strength, strength), randf_range(-strength, strength))
		_shake_tween.tween_property(_stage_root, "position", off, 0.032)
	_shake_tween.tween_property(_stage_root, "position", Vector2.ZERO, 0.05)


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

	_home.apply_safe_insets(top_pad, bottom_pad, left_pad, right_pad)
	_lobby.apply_safe_insets(top_pad, bottom_pad, left_pad, right_pad)
	_table.apply_safe_insets(top_pad, bottom_pad, left_pad, right_pad)
	_sheet.apply_safe_insets(top_pad, bottom_pad, left_pad, right_pad)

	_toast_panel.offset_top = float(top_pad + 12)
	_toast_panel.offset_bottom = float(top_pad + 54)


func _show_home() -> void:
	AudioManager.stop_all_voices()
	_sheet.close_sheet(true)
	_home.visible = true
	_lobby.visible = false
	_table.visible = false
	_home.on_entered_home()


func _show_lobby() -> void:
	AudioManager.stop_all_voices()
	_sheet.close_sheet(true)
	_home.visible = false
	_lobby.visible = true
	_table.visible = false
	_lobby.on_entered_lobby()


func _show_table() -> void:
	AudioManager.stop_all_voices()
	_sheet.close_sheet(true)
	_home.visible = false
	_lobby.visible = false
	_table.visible = true
	_table.on_entered_table()


func _on_preview_cutin(char_id: int) -> void:
	var fighter := Characters.get_fighter(char_id)
	var moves: Array = fighter.get("moves", ["ALL IN!!"])
	var move_name := str(moves[mini(2, moves.size() - 1)])
	_cutin.clear_all()
	_cutin.enqueue_cutin({
		"character_id": char_id,
		"kind": "allin",
		"tier": 3,
		"player_name": str(fighter.get("name", "龙哥")),
		"move_name": move_name,
		"caption": "「%s」" % str(fighter.get("allin_line", "ALL IN")),
		"amount": 0,
		"voice_char": char_id,
		"voice_cue": "allin",
	})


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

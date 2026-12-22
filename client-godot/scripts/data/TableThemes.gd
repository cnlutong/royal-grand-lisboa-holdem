class_name TableThemes
extends RefCounted

## Curated Macau VIP Poker Table Themes (default: clean high-readability Emerald Green!)
## Provides theme palettes + a reusable live-preview BottomSheet theme customizer.

const DEFAULT_THEME_ID := "emerald"

const ORDER := ["emerald", "sapphire", "obsidian", "jade", "crimson"]

const THEMES := {
	"emerald": {
		"id": "emerald",
		"name": "翡翠经典绿",
		"tag": "默认 · 高可读",
		"desc": "经典锦标赛级深绿绒面，红黑花色对比最清晰、久看不累",
		"bg_dark": Color("#050c09"),
		"bg_glow": Color(0.06, 0.24, 0.16, 1.0),
		"dealer_aura": Color(0.92, 0.76, 0.38, 1.0),
		"rail_outer": Color("#1d110b"),
		"rail_inner": Color("#2d1b12"),
		"trim_gold": Color("#e8be5e"),
		"felt_edge": Color("#073b29"),
		"felt_mid": Color("#0b5038"),
		"felt_center": Color("#116447"),
		"spot_tint": Color(0.85, 1.0, 0.90, 1.0),
		"watermark_col": Color("#e8d49428"),
		"track_col": Color("#e8be5e46"),
		"use_damask": false,
		"dealer_rim": Color("#46e0a8"),
		"swatch": Color("#0f5e42"),
	},
	"sapphire": {
		"id": "sapphire",
		"name": "皇家蓝宝石",
		"tag": "现代竞技",
		"desc": "蒙特卡洛深海蓝绒面配铂金细线，冷静沉稳、筹码辨识度高",
		"bg_dark": Color("#050912"),
		"bg_glow": Color(0.08, 0.18, 0.34, 1.0),
		"dealer_aura": Color(0.68, 0.84, 1.0, 1.0),
		"rail_outer": Color("#121722"),
		"rail_inner": Color("#1d2638"),
		"trim_gold": Color("#d4c48a"),
		"felt_edge": Color("#0a2340"),
		"felt_mid": Color("#10345c"),
		"felt_center": Color("#18487a"),
		"spot_tint": Color(0.82, 0.92, 1.0, 1.0),
		"watermark_col": Color("#cde0ff24"),
		"track_col": Color("#b8d4f844"),
		"use_damask": false,
		"dealer_rim": Color("#4da6ff"),
		"swatch": Color("#153f6e"),
	},
	"obsidian": {
		"id": "obsidian",
		"name": "黑金尊爵",
		"tag": "极简 VIP",
		"desc": "纯净哑光曜石黑桌布与流金镶边，极致对比度、毫无干扰",
		"bg_dark": Color("#060508"),
		"bg_glow": Color(0.18, 0.14, 0.08, 1.0),
		"dealer_aura": Color(0.98, 0.78, 0.34, 1.0),
		"rail_outer": Color("#0e0d12"),
		"rail_inner": Color("#1b1922"),
		"trim_gold": Color("#f0c44e"),
		"felt_edge": Color("#14131a"),
		"felt_mid": Color("#1e1d26"),
		"felt_center": Color("#2a2834"),
		"spot_tint": Color(1.0, 0.90, 0.68, 1.0),
		"watermark_col": Color("#f2ca6828"),
		"track_col": Color("#f0c44e48"),
		"use_damask": false,
		"dealer_rim": Color("#f2c14e"),
		"swatch": Color("#262430"),
	},
	"jade": {
		"id": "jade",
		"name": "青玉雅韵",
		"tag": "清雅护眼",
		"desc": "温润松石青玉绒面配花梨木扶手，柔光护眼、层次通透",
		"bg_dark": Color("#040b0d"),
		"bg_glow": Color(0.06, 0.24, 0.26, 1.0),
		"dealer_aura": Color(0.86, 0.94, 0.88, 1.0),
		"rail_outer": Color("#1e1214"),
		"rail_inner": Color("#2e1b1e"),
		"trim_gold": Color("#e4c272"),
		"felt_edge": Color("#093338"),
		"felt_mid": Color("#0f4950"),
		"felt_center": Color("#176068"),
		"spot_tint": Color(0.84, 1.0, 0.98, 1.0),
		"watermark_col": Color("#e4f0e826"),
		"track_col": Color("#e4c27246"),
		"use_damask": false,
		"dealer_rim": Color("#38d6cc"),
		"swatch": Color("#13545c"),
	},
	"crimson": {
		"id": "crimson",
		"name": "葡京绯红",
		"tag": "典藏风",
		"desc": "柔和低饱和皇家酒红暗纹绒面，保留新葡京经典贵宾厅氛围",
		"bg_dark": Color("#090407"),
		"bg_glow": Color(0.26, 0.06, 0.10, 1.0),
		"dealer_aura": Color(0.96, 0.72, 0.34, 1.0),
		"rail_outer": Color("#220c10"),
		"rail_inner": Color("#331318"),
		"trim_gold": Color("#f0c662"),
		"felt_edge": Color("#3a0b15"),
		"felt_mid": Color("#4d101d"),
		"felt_center": Color("#611727"),
		"spot_tint": Color(1.0, 0.88, 0.68, 1.0),
		"watermark_col": Color("#ffd97a28"),
		"track_col": Color("#e8b84a40"),
		"use_damask": true,
		"dealer_rim": Color("#ff3a4c"),
		"swatch": Color("#5c1424"),
	},
}


static func get_theme(theme_id: String) -> Dictionary:
	if THEMES.has(theme_id):
		return THEMES[theme_id]
	return THEMES[DEFAULT_THEME_ID]


static func get_current() -> Dictionary:
	return get_theme(AppSettings.table_theme)


static func open_theme_picker(sheet: BottomSheet, on_picked: Callable = Callable()) -> void:
	if sheet == null:
		return
	var body := sheet.open_sheet("牌桌风格自定义", 470.0)

	var hint := Label.new()
	hint.text = "选择你喜欢的牌桌色系，切换后即时生效并自动保存"
	hint.add_theme_font_override("font", UiTheme.font_ui())
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", UiTheme.MUTE)
	body.add_child(hint)

	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 9)
	body.add_child(list)

	var current_id: String = AppSettings.table_theme
	for raw_tid in ORDER:
		var tid: String = str(raw_tid)
		var t: Dictionary = THEMES[tid]
		var active: bool = (tid == current_id)

		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(0, 72)
		var bg := Color("#1c1522") if not active else Color("#231c10")
		var border := UiTheme.GOLD if active else Color("#e8b84a38")
		var sb := UiTheme.make_panel(bg, border, 12, 2 if active else 1, 10, 8)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", UiTheme.make_panel(bg.lightened(0.07), UiTheme.GOLD, 12, 2, 10, 8))
		btn.add_theme_stylebox_override("pressed", UiTheme.make_panel(bg.darkened(0.06), UiTheme.GOLD_HI, 12, 2, 10, 8))
		list.add_child(btn)

		var h := HBoxContainer.new()
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		h.add_theme_constant_override("separation", 12)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(h)

		# Live mini rounded-stadium table swatch preview!
		var preview := _MiniTableSwatch.new(t)
		preview.custom_minimum_size = Vector2(54, 56)
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(preview)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		info.add_theme_constant_override("separation", 3)
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(info)

		var top_line := HBoxContainer.new()
		top_line.add_theme_constant_override("separation", 6)
		top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(top_line)

		var name_lbl := Label.new()
		name_lbl.text = str(t["name"])
		name_lbl.add_theme_font_override("font", UiTheme.font_ui())
		name_lbl.add_theme_font_size_override("font_size", 15)
		name_lbl.add_theme_color_override("font_color", UiTheme.GOLD_HI if active else UiTheme.BONE)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_line.add_child(name_lbl)

		var tag_pill := PanelContainer.new()
		tag_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag_pill.add_theme_stylebox_override("panel", UiTheme.make_panel(
			Color("#2f2208") if active else Color("#14101a"),
			UiTheme.GOLD if active else Color("#ffffff28"),
			99, 1, 7, 1
		))
		var tag_l := Label.new()
		tag_l.text = str(t["tag"])
		tag_l.add_theme_font_override("font", UiTheme.font_ui())
		tag_l.add_theme_font_size_override("font_size", 10)
		tag_l.add_theme_color_override("font_color", UiTheme.GOLD if active else UiTheme.MUTE)
		tag_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag_pill.add_child(tag_l)
		top_line.add_child(tag_pill)

		var desc_lbl := Label.new()
		desc_lbl.text = str(t["desc"])
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_override("font", UiTheme.font_ui())
		desc_lbl.add_theme_font_size_override("font_size", 11)
		desc_lbl.add_theme_color_override("font_color", Color("#cfc6b8cc"))
		desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(desc_lbl)

		var badge := Label.new()
		badge.text = "✓ 使用中" if active else "选用"
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.add_theme_font_override("font", UiTheme.font_ui())
		badge.add_theme_font_size_override("font_size", 12)
		badge.add_theme_color_override("font_color", UiTheme.JADE if active else UiTheme.GOLD)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(badge)

		var picked_id: String = str(tid)
		btn.pressed.connect(func():
			AudioManager.play_sfx("click")
			AppSettings.set_table_theme(picked_id)
			if on_picked.is_valid():
				on_picked.call(picked_id)
			sheet.close_sheet()
		)


static func open_rules_sheet(sheet: BottomSheet) -> void:
	if sheet == null:
		return
	var body := sheet.open_sheet("德州扑克牌型大小", 440.0)
	var ranks := [
		["1. 皇家同花顺", "A K Q J 10 同花色", "最强"],
		["2. 同花顺", "五张连续同花色", "极强"],
		["3. 四条 (金刚)", "四张同点数 + 1单张", "极强"],
		["4. 葫芦 (满堂红)", "三条 + 一对", "强牌"],
		["5. 同花", "五张相同花色", "中强"],
		["6. 顺子", "五张连续不同花色", "中强"],
		["7. 三条", "三张同点数", "中等"],
		["8. 两对", "两组不同对子", "中等"],
		["9. 一对", "两张同点数", "基础"],
		["10. 高牌", "无以上组合，比最大单牌", "基础"],
	]
	for item in ranks:
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#17111ccc"), Color("#e8b84a28"), 8, 1, 10, 6))
		body.add_child(row)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		row.add_child(h)
		var l1 := Label.new()
		l1.text = str(item[0])
		l1.custom_minimum_size = Vector2(120, 0)
		l1.add_theme_font_override("font", UiTheme.font_ui())
		l1.add_theme_font_size_override("font_size", 13)
		l1.add_theme_color_override("font_color", UiTheme.GOLD_HI)
		h.add_child(l1)
		var l2 := Label.new()
		l2.text = str(item[1])
		l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l2.add_theme_font_override("font", UiTheme.font_ui())
		l2.add_theme_font_size_override("font_size", 12)
		l2.add_theme_color_override("font_color", UiTheme.BONE)
		h.add_child(l2)
		var l3 := Label.new()
		l3.text = str(item[2])
		l3.add_theme_font_override("font", UiTheme.font_ui())
		l3.add_theme_font_size_override("font_size", 11)
		l3.add_theme_color_override("font_color", UiTheme.MUTE)
		h.add_child(l3)


class _MiniTableSwatch extends Control:
	var _t: Dictionary

	func _init(theme_dict: Dictionary) -> void:
		_t = theme_dict

	func _draw() -> void:
		var r := Rect2(Vector2(6, 4), size - Vector2(12, 8))
		var sb_outer := StyleBoxFlat.new()
		sb_outer.bg_color = _t["rail_outer"]
		sb_outer.border_color = _t["trim_gold"]
		sb_outer.set_border_width_all(2)
		sb_outer.set_corner_radius_all(18)
		draw_style_box(sb_outer, r)

		var inner := r.grow(-4.0)
		var sb_felt := StyleBoxFlat.new()
		sb_felt.bg_color = _t["felt_mid"]
		sb_felt.border_color = _t["track_col"]
		sb_felt.set_border_width_all(1)
		sb_felt.set_corner_radius_all(14)
		draw_style_box(sb_felt, inner)

		draw_circle(inner.get_center(), inner.size.x * 0.28, Color(_t["felt_center"].r, _t["felt_center"].g, _t["felt_center"].b, 0.85))

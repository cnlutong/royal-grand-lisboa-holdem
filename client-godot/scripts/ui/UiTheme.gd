class_name UiTheme
extends RefCounted

## Macau night palette + crisp bundled typography:
## - font_ui / font_cn: NotoSansSC-Bold.otf (100% complete crisp bold CJK UI font)
## - font_brush: MaShanZheng-Regular.ttf (large calligraphy titles, glyphs & card back)
## - font_num: Anton-Regular.ttf (bold tabular digits, blinds & room codes)
## - font_display: DelaGothicOne-Regular.ttf (Japanese manga SFX & court cards)

const INK := Color("#0a0506")
const BG_DARK := Color("#070405")
const BG1 := Color("#140709")
const BG2 := Color("#220c11")
const PANEL_BG := Color("#1c0a0ef6")
const PANEL_SOFT := Color("#281014f4")
const FELT_CENTER := Color("#7a1420")
const FELT_MID := Color("#520b15")
const FELT_EDGE := Color("#230409")
const RAIL_GOLD := Color("#e8b84a")
const RAIL_WOOD := Color("#250b0e")

const GOLD := Color("#e8b84a")
const GOLD_HI := Color("#fff1c4")
const GOLD_LO := Color("#8a5a12")
const CRIMSON := Color("#c8102e")
const MAGENTA := Color("#ff2a6d")
const CYAN := Color("#2de2ff")
const BLOOD := Color("#ff3344")
const JADE := Color("#13b886")
const EMERALD := Color("#13b886")
const BONE := Color("#f4ece2")
const TEXT_MAIN := Color("#f4ece2")
const MUTE := Color("#b8a8ab")
const TEXT_MUTED := Color("#b8a8ab")

static var _fonts_ready: bool = false
static var _font_brush: Font
static var _font_cn: Font
static var _font_display: Font
static var _font_num: Font
static var _font_ui: Font


static func _ensure_fonts() -> void:
	if _fonts_ready:
		return
	_fonts_ready = true

	var sys := SystemFont.new()
	sys.font_names = PackedStringArray([
		"PingFang SC", "Noto Sans CJK SC", "MiSans",
		"HarmonyOS Sans SC", "Droid Sans Fallback", "sans-serif",
	])
	sys.font_weight = 700
	sys.antialiasing = TextServer.FONT_ANTIALIASING_GRAY

	# Crisp, bold, 100%-complete Simplified Chinese UI font
	_font_ui = _load_with_fallback("res://assets/fonts/NotoSansSC-Bold.otf", [sys])
	_font_cn = _font_ui

	_font_brush = _load_with_fallback("res://assets/fonts/MaShanZheng-Regular.ttf", [_font_ui, sys])
	_font_display = _load_with_fallback("res://assets/fonts/DelaGothicOne-Regular.ttf", [_font_ui, sys])
	_font_num = _load_with_fallback("res://assets/fonts/Anton-Regular.ttf", [_font_ui, sys])


static func _load_with_fallback(path: String, fallbacks: Array[Font]) -> Font:
	var f := load(path) as FontFile
	if f == null:
		return fallbacks[0]
	var dup := f.duplicate() as FontFile
	dup.fallbacks = fallbacks
	return dup


static func font_brush() -> Font:
	_ensure_fonts()
	return _font_brush


static func font_cn() -> Font:
	_ensure_fonts()
	return _font_cn


static func font_display() -> Font:
	_ensure_fonts()
	return _font_display


static func font_num() -> Font:
	_ensure_fonts()
	return _font_num


static func font_ui() -> Font:
	_ensure_fonts()
	return _font_ui


static func style_manga_label(
	lbl: Label,
	font: Font,
	font_size: int,
	color: Color,
	outline_size: int = 5,
	shadow_offset: Vector2 = Vector2(3, 4)
) -> void:
	lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", INK)
	lbl.add_theme_constant_override("outline_size", outline_size)
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	lbl.add_theme_constant_override("shadow_offset_x", int(shadow_offset.x))
	lbl.add_theme_constant_override("shadow_offset_y", int(shadow_offset.y))
	lbl.add_theme_constant_override("shadow_outline_size", maxi(2, outline_size - 2))


static func make_panel(
	bg: Color = PANEL_BG,
	border: Color = INK,
	radius: int = 14,
	border_w: int = 2,
	pad_x: int = 12,
	pad_y: int = 10
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.shadow_color = Color(0, 0, 0, 0.78)
	sb.shadow_size = 0
	sb.shadow_offset = Vector2(3, 4)
	return sb


static func make_hud_chip() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#0c0614e0")
	sb.border_color = Color("#e8b84a66")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(999)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	sb.shadow_color = Color(0, 0, 0, 0.65)
	sb.shadow_size = 0
	sb.shadow_offset = Vector2(0, 2)
	return sb


static func style_button(
	btn: Button,
	bg: Color,
	border: Color = INK,
	text_color: Color = BONE,
	radius: int = 10,
	font_size: int = 14
) -> void:
	var normal := make_panel(bg, border, radius, 2, 10, 6)
	normal.shadow_offset = Vector2(0, 3)
	var hover := make_panel(bg.lightened(0.1), border, radius, 2, 10, 6)
	hover.shadow_offset = Vector2(0, 3)
	var pressed := make_panel(bg.darkened(0.12), border, radius, 2, 10, 6)
	pressed.shadow_offset = Vector2(0, 1)
	var disabled := make_panel(Color("#241c20aa"), Color("#ffffff15"), radius, 1, 10, 6)
	disabled.shadow_offset = Vector2.ZERO
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", text_color)
	btn.add_theme_color_override("font_hover_color", text_color)
	btn.add_theme_color_override("font_pressed_color", text_color)
	btn.add_theme_color_override("font_disabled_color", Color("#7c6f75"))
	btn.add_theme_font_override("font", font_ui())
	btn.add_theme_font_size_override("font_size", font_size)


static func style_input(edit: LineEdit, radius: int = 12) -> void:
	var normal := make_panel(Color("#090407cc"), Color("#ffffff28"), radius, 2, 12, 8)
	normal.shadow_offset = Vector2.ZERO
	var focus := make_panel(Color("#14080fee"), GOLD, radius, 2, 12, 8)
	focus.shadow_offset = Vector2.ZERO
	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_color_override("font_color", BONE)
	edit.add_theme_color_override("font_placeholder_color", Color("#b8a8ab88"))
	edit.add_theme_font_override("font", font_ui())
	edit.add_theme_font_size_override("font_size", 15)


static func format_chips(amount: int) -> String:
	var abs_v := absi(amount)
	var sign_s := "-" if amount < 0 else ""
	if abs_v >= 1_000_000:
		return "%s%.2fM" % [sign_s, float(abs_v) / 1_000_000.0]
	if abs_v >= 100_000:
		return "%s%.1fK" % [sign_s, float(abs_v) / 1000.0]
	return "%s%d" % [sign_s, abs_v]


static func format_short(amount: int) -> String:
	var abs_v := absi(amount)
	var sign_s := "-" if amount < 0 else ""
	if abs_v >= 10_000:
		return "%s%.1fk" % [sign_s, float(abs_v) / 1000.0]
	if abs_v >= 1_000 and abs_v % 1000 == 0:
		return "%s%dk" % [sign_s, abs_v / 1000]
	return "%s%d" % [sign_s, abs_v]


## Responsive layout helpers (phone portrait / tablet portrait / landscape)
static func is_tablet_portrait(vp_size: Vector2) -> bool:
	if vp_size.y <= 1.0:
		return false
	var aspect := vp_size.x / vp_size.y
	return aspect >= 0.62 and aspect < 0.95


static func centered_side_pad(vp_w: float, min_pad: int, max_content_w: float = 540.0) -> int:
	if vp_w <= max_content_w + float(min_pad * 2):
		return min_pad
	var extra := int(floor((vp_w - max_content_w) * 0.5))
	return maxi(min_pad, extra)

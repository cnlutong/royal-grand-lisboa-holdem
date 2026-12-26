extends Button

const Style := preload("res://scripts/ui/Lounge.gd")

# Only panel styles are shared. Input, quote, focus and press feedback
# remain per button. Never mutate the cached styles after construction.
static var _palettes: Dictionary = {}
var _tone := ""

func _init(title: String, tone := "dark", px := 16) -> void:
	focus_mode = FOCUS_NONE
	size_flags_horizontal = SIZE_EXPAND_FILL
	custom_minimum_size.y = 49
	add_theme_font_override("font", UiTheme.font_ui())
	add_theme_font_size_override("font_size",px)
	add_theme_constant_override("line_spacing",-3)
	set_content(title,"",tone)

func set_content(title: String, amount := "", tone := "dark") -> void:
	var caption := title + ("" if amount.is_empty() else " " + amount)
	accessibility_name = caption
	if not amount.is_empty():
		if caption.length() > 8:
			caption = title + "\n" + amount
		var px := 13 if caption.length() > 9 else 16
		if get_theme_font_size("font_size") != px:
			add_theme_font_size_override("font_size", px)
	text = caption
	set_tone(tone)

func set_tone(tone: String) -> void:
	if tone == _tone: return
	_tone = tone
	if not _palettes.has(tone): _palettes[tone] = _palette(tone)
	begin_bulk_theme_override()
	for entry in _palettes[tone]:
		add_theme_stylebox_override(entry.state, entry.panel)
		add_theme_color_override(entry.key, entry.color)
	end_bulk_theme_override()


static func _palette(tone: String) -> Array:
	var entries := []
	var bg := Color("#211f1d")
	var fg := Style.IVORY
	var border := Color("#ffffff25")
	match tone:
		"gold":
			bg = Color("#f6d29a")
			fg = Color("#20150b")
		"danger":
			bg = Color("#1e231f")
			fg = Color("#ff8981")
		"sheet":
			bg = Color("#222723")
		"call":
			bg = Color("#fff7e7")
			fg = Color("#170f0b")
		"raise":
			bg = Color("#bc2117")
		"selected":
			bg = Color("#382b1b")
			fg = Style.GOLD
			border = Color("#e8ad61")
	for state in ["normal","hover","pressed","disabled"]:
		var fill := bg
		if state == "hover":
			fill = bg.lightened(.08)
		if state == "pressed":
			fill = bg.darkened(.2)
		if state == "disabled":
			fill = Color("#191816")
		var panel := UiTheme.make_panel(fill,border,6,1,1,0)
		var key: String = "font_color" if state == "normal" else "font_"+state+"_color"
		var color := Style.MUTED.darkened(.32) if state == "disabled" else fg
		entries.append({"state":state, "panel":panel, "key":key, "color":color})
	return entries

var _press_motion: Tween

func _reset_feedback() -> void:
	if _press_motion: _press_motion.kill()
	scale = Vector2.ONE
	self_modulate = Color.WHITE


func enable_feedback(chip := false) -> void:
	visibility_changed.connect(_reset_feedback)
	button_down.connect(func():
		if disabled or GameState.is_fast(): return
		AudioManager.play_sfx("chip" if chip else "click",-4.0,1.08 if chip else 1.0)
		if _press_motion: _press_motion.kill()
		pivot_offset = size*.5
		scale = Vector2(.95,.94)
		self_modulate = Color(1.22,1.17,1.1)
		_press_motion = create_tween().set_parallel()
		_press_motion.tween_property(self,"scale",Vector2.ONE,.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_press_motion.tween_property(self,"self_modulate",Color.WHITE,.15)
	)

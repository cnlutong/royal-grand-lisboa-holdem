extends Button

const Style := preload("res://scripts/ui/Lounge.gd")

func _init(title: String, tone := "dark", px := 16) -> void:
	focus_mode = FOCUS_NONE
	size_flags_horizontal = SIZE_EXPAND_FILL
	custom_minimum_size.y = 49
	add_theme_font_override("font", UiTheme.font_ui())
	add_theme_font_size_override("font_size",px)
	add_theme_constant_override("line_spacing",-3)
	set_content(title,"",tone)

func set_content(title: String, amount := "", tone := "dark") -> void:
	text = title + ("" if amount.is_empty() else " " + amount)
	accessibility_name = text
	if not amount.is_empty():
		add_theme_font_size_override("font_size",13 if text.length() > 9 else 16)
	set_tone(tone)

func set_tone(tone: String) -> void:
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
		add_theme_stylebox_override(state,UiTheme.make_panel(fill,border,6,1,1,0))
		var key: String = "font_color" if state == "normal" else "font_"+state+"_color"
		add_theme_color_override(key,Style.MUTED.darkened(.32) if state == "disabled" else fg)

var _press_motion: Tween

func enable_feedback(chip := false) -> void:
	button_down.connect(func():
		if disabled: return
		AudioManager.play_sfx("chip" if chip else "click",-4.0,1.08 if chip else 1.0)
		if _press_motion: _press_motion.kill()
		pivot_offset = size*.5
		scale = Vector2(.95,.94)
		self_modulate = Color(1.22,1.17,1.1)
		_press_motion = create_tween().set_parallel()
		_press_motion.tween_property(self,"scale",Vector2.ONE,.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_press_motion.tween_property(self,"self_modulate",Color.WHITE,.15)
	)

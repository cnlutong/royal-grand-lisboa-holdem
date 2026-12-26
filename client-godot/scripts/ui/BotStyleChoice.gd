extends HFlowContainer
## Keep one group across multiple rows, including the optional character binding.
const Style := preload("res://scripts/ui/Lounge.gd")
signal selected(id: String)
var note := Style.label("",14,Style.MUTED)
var current: String

func _init(parent: Container, initial: String) -> void:
	parent.add_child(self)
	resized.connect(_resize_buttons)
	add_theme_constant_override("h_separation",6)
	add_theme_constant_override("v_separation",6)
	var group := ButtonGroup.new()
	for option in Characters.BOT_STYLES:
		var b := Style.button(option.label,"",select.bind(option.id),15,Style.IVORY)
		b.custom_minimum_size = Vector2(60,44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.button_group = group
		for state in ["normal","hover","pressed","hover_pressed","disabled"]:
			var on: bool = state.contains("pressed")
			b.add_theme_stylebox_override(state,UiTheme.make_panel(Style.SELECTED if on else Style.SURFACE,Style.GOLD if on else Style.LINE,5,1,0,0))
			if on: b.add_theme_color_override("font_"+state+"_color",Style.GOLD)
		add_child(b)
	parent.add_child(note)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NetworkClient.capabilities_changed.connect(refresh)
	choose(initial)


func _resize_buttons() -> void:
	# Two rows of classic presets. The optional seventh choice takes a full row.
	var cell := maxf(64, floorf((size.x - 12) / 3))
	for b in get_children():
		b.custom_minimum_size.x = cell


func select(id: String) -> void:
	choose(id)
	selected.emit(id)


func choose(id: String) -> void:
	current = id
	refresh()


func refresh() -> void:
	var supported := NetworkClient.supports("characterStyleV1")
	for i in Characters.BOT_STYLES.size():
		var b := get_child(i) as Button
		var option: Dictionary = Characters.BOT_STYLES[i]
		var binding: bool = option.id == "character"
		b.disabled = binding and not supported
		b.visible = not binding or supported or current == "character"
		b.button_pressed = current == option.id
		b.accessibility_name = option.label + ("，已选择" if b.button_pressed else "")
	note.visible = visible and (supported or current == "character")
	note.text = Characters.CHARACTER_STYLE_NOTE if supported else "当前服务器暂不支持角色牌风，请重新选择"

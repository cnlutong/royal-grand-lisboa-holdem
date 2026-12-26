extends HFlowContainer
## Keep one group across multiple rows, including the optional character binding.
const Style := preload("res://scripts/ui/Lounge.gd")
signal selected(id: String)
var note := Style.help_text()
var current: String

func _init(parent: Container, initial: String) -> void:
	parent.add_child(self)
	resized.connect(_resize_buttons)
	add_theme_constant_override("h_separation",0)
	add_theme_constant_override("v_separation",0)
	var group := ButtonGroup.new()
	for option in Characters.BOT_STYLES:
		var b := Style.button(option.label,"",select.bind(option.id),15,Style.IVORY)
		b.custom_minimum_size = Vector2(60,44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.button_group = group
		Style.choice_style(b)
		add_child(b)
	Style.choice_surface(self,get_child(0))
	parent.add_child(note)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	NetworkClient.capabilities_changed.connect(refresh)
	choose(initial)


func _resize_buttons() -> void:
	var columns := 4 if get_child(-1).visible and size.x >= 274 else 3
	var cell := maxf(64, floorf(size.x / columns))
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
	_resize_buttons()
	note.visible = visible and current == "character"
	note.text = Characters.CHARACTER_STYLE_NOTE if supported else "角色牌风暂不可用，请换一种"

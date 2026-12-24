extends MarginContainer
## Full-screen form. Resize scrollable forms and lift fixed forms without
## moving the background or changing the viewport's safe-area measurements.
var scroll: ScrollContainer
var extra_below := 0.0
var _field: LineEdit
var _inset := 0
var _previous_scroll := 0
var _settle := 0

func _ready() -> void:
	set_process(OS.has_feature("mobile"))
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			_restore())

func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var pixels := DisplayServer.virtual_keyboard_get_height()
	var window_height := DisplayServer.window_get_size().y
	var height := get_viewport_rect().size.y
	_adjust(ceili(maxi(0, pixels) * height / maxi(1, window_height)))

func _restore() -> void:
	if _inset == 0:
		return
	offset_top = 0
	offset_bottom = 0
	if scroll:
		scroll.scroll_vertical = _previous_scroll
	_inset = 0
	_field = null
	_settle = 0

func _adjust(keyboard: int) -> void:
	var field := get_viewport().gui_get_focus_owner() as LineEdit
	if keyboard <= 0 or not field or not field.editable or not is_ancestor_of(field):
		_restore()
		return
	var limit := get_viewport_rect().size.y - keyboard - 16.0
	if _inset == 0 and scroll:
		_previous_scroll = scroll.scroll_vertical
	if _field != field or _inset != keyboard:
		_field = field
		_inset = keyboard
		_settle = 3
	if scroll:
		# Containers lay out after input, sometimes over several frames.
		var bottom := -maxi(0, keyboard + 16 - get_theme_constant("margin_bottom"))
		if offset_bottom != bottom:
			offset_bottom = bottom
			_settle = 3
		if _settle > 0:
			_settle -= 1
			scroll.ensure_control_visible(field)
		# An exceptionally tall keyboard may leave less than the header
		# and footer minimum. Keep the edit itself inside the usable area.
		if scroll.size.y >= field.size.y and scroll.get_global_rect().end.y <= limit + 1 and offset_top == 0:
			return
	var rect := field.get_global_rect()
	var base := rect.position.y - offset_top
	var top := float(get_theme_constant("margin_top"))
	var lift := clampf(base + rect.size.y + extra_below - limit, 0.0, maxf(0, base - top))
	if not is_equal_approx(offset_top, -lift):
		position.y = -lift

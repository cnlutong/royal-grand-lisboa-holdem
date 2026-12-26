extends ScrollContainer
## A non-interactive light on the viewport edge. No spacer or content movement.
var _edge := Node2D.new()
var _animation: Tween
var _scroll_tween: Tween
var _spread := 0.0
var _dragging := false
var _intent_until := 0
var _last_flash := -1000
var _hit := false


func _init() -> void:
	set_process_input(false)
	vertical_scroll_mode = SCROLL_MODE_SHOW_NEVER
	_edge.name = "BottomLight"
	_edge.hide()
	_edge.draw.connect(_draw_edge)
	add_child(_edge)
	scroll_started.connect(func():
		_stop_glide()
		_dragging = true
		_hit = false)
	scroll_ended.connect(func(): _dragging = false)
	gui_input.connect(_track_input)
	get_v_scroll_bar().value_changed.connect(_moved)
	visibility_changed.connect(_reset)
	resized.connect(_reset)


func glide_to(target: int) -> void:
	_stop_glide()
	if DisplayServer.accessibility_should_reduce_animation() == 1:
		scroll_vertical = target
	elif target != scroll_vertical:
		set_process_input(true)
		_scroll_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_scroll_tween.tween_property(self,"scroll_vertical",target,.24)
		_scroll_tween.finished.connect(set_process_input.bind(false))


# Buttons inside the list may consume gui_input before it reaches the scroll.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenDrag or event is InputEventPanGesture:
		_stop_glide()
	elif (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		_stop_glide()


func _stop_glide() -> void:
	set_process_input(false)
	if _scroll_tween:
		_scroll_tween.kill()
		_scroll_tween = null


func _reset() -> void:
	_stop_glide()
	_dragging = false
	_intent_until = 0
	_hit = false
	_clear()


func _clear() -> void:
	if _animation: _animation.kill()
	_edge.hide()


func _at_end() -> bool:
	var bar := get_v_scroll_bar()
	return bar.max_value > bar.page + 1 and bar.value >= bar.max_value - bar.page - .5


func _track_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		_hit = false
	var wheel: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN
	var pan: bool = event is InputEventPanGesture and event.delta.y > 0
	var drag: bool = event is InputEventScreenDrag and event.relative.y < 0
	if not (wheel or pan or drag): return
	_intent_until = Time.get_ticks_msec()+350
	if wheel or pan: _hit = false
	if _at_end(): _flash()


func _moved(_value: float) -> void:
	if not _at_end():
		_hit = false
		if _edge.visible: _clear()
	elif _dragging or Time.get_ticks_msec() < _intent_until:
		_flash()


func _flash() -> void:
	var now := Time.get_ticks_msec()
	if _hit or not is_visible_in_tree() or now-_last_flash < 650: return
	_last_flash = now
	_hit = true
	_clear()
	_edge.position = Vector2(size.x*.5,size.y-5)
	_edge.z_index = 1
	_edge.modulate.a = 0
	_edge.show()
	_animation = create_tween()
	_animation.tween_method(_expand,.14,1.0,.29).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_animation.parallel().tween_property(_edge,"modulate:a",1.0,.11)
	_animation.tween_property(_edge,"modulate:a",0.0,.31).set_trans(Tween.TRANS_SINE)
	_animation.tween_callback(_edge.hide)


func _expand(weight: float) -> void:
	_spread = weight * minf(size.x*.39,166)
	_edge.queue_redraw()


func _draw_edge() -> void:
	for side in [-1,1]:
		for i in 16:
			var start := Vector2(side*(7+_spread*i/16),0)
			var end := Vector2(side*(7+_spread*(i+1)/16),0)
			var strength := 1.0-i/16.0
			_edge.draw_line(start,end,Color(1,.70,.27,.15*strength),5,true)
			_edge.draw_line(start,end,Color(1,.83,.50,.92*strength),1.6,true)
	_edge.draw_colored_polygon(PackedVector2Array([Vector2(-4,0),Vector2(0,-4),Vector2(4,0),Vector2(0,4)]),Color("#ffe3a2"))

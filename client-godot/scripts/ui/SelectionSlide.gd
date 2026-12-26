extends RefCounted
## A single painted selection behind the buttons. Never moves their hit areas.
const Motion := preload("res://scripts/ui/LoungeMotion.gd")
const KEY := &"selection_slide"
var row: Container
var ink: StyleBoxFlat
var rect := Rect2()
var _target := Rect2()
var _selected: Button
var _slide: Tween
var _enter_from := Rect2()


func _init(parent: Container, style: StyleBoxFlat, initial: Button = null, origin := Rect2()) -> void:
	row = parent
	ink = style
	_selected = initial
	_enter_from = origin
	row.set_meta(KEY,self)
	row.draw.connect(_paint)
	row.sort_children.connect(_layout)
	row.visibility_changed.connect(_layout)
	for child in row.get_children():
		if child is Button and child.toggle_mode:
			if child.button_pressed: _selected = child
			child.toggled.connect(_toggle.bind(child))


func _toggle(on: bool, button: Button) -> void:
	if not on: return
	_selected = button
	_move(Rect2(button.position,button.size),true)


func _layout() -> void:
	if not _selected: return
	var destination := Rect2(_selected.position,_selected.size)
	if not destination.has_area(): return
	if _enter_from.has_area():
		rect = _enter_from
		_enter_from = Rect2()
		_move(destination,true)
	elif destination != _target or not row.is_visible_in_tree():
		_move(destination,false)


func _move(destination: Rect2, animate: bool) -> void:
	if _slide: _slide.kill()
	_target = destination
	if not animate or not rect.has_area() or rect == destination or not row.is_visible_in_tree() or Motion.reduced():
		_set_rect(destination)
		return
	FrameRate.boost(260)
	_slide = row.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide.tween_method(_set_rect,rect,destination,.19)


func _set_rect(value: Rect2) -> void:
	rect = value
	row.queue_redraw()


func _paint() -> void:
	if rect.has_area() and _selected and _selected.visible:
		row.draw_style_box(ink,rect)

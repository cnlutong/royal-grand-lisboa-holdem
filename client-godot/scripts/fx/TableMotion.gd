class_name TableMotion
extends Control

## Share table components and screen coordinates with the seats and pot.
func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE

func clear() -> void:
	for item in get_children():
		item.hide()
		item.queue_free()

func _slide(item: Control, origin: Vector2, destination: Vector2, delay: float, seconds: float, turn: float) -> void:
	item.mouse_filter = MOUSE_FILTER_IGNORE
	item.pivot_offset = item.size * .5
	item.position = origin - item.pivot_offset
	item.rotation = turn
	item.modulate.a = 0
	add_child(item)
	var motion := item.create_tween()
	motion.tween_interval(delay)
	motion.tween_property(item,"position",destination-item.pivot_offset,seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	motion.parallel().tween_property(item,"rotation",0.0,seconds)
	motion.parallel().tween_property(item,"modulate:a",.94,.07)
	motion.parallel().tween_property(item,"modulate:a",0.0,.12).set_delay(seconds-.12)
	motion.tween_callback(item.queue_free)

func deal_cards(origin: Vector2, targets: Array[Vector2], stagger: float) -> void:
	if not AppSettings.high_fx_quality: return
	for i in targets.size():
		var card := PlayingCardView.new(Vector2(24,34))
		var direction := signf(targets[i].x-origin.x)
		_slide(card,origin,targets[i],.16+i*stagger,.39,direction*.18)

func chips_fly(origin: Vector2, destination: Vector2, count: int, intensity: int) -> void:
	if not AppSettings.high_fx_quality: return
	var stacks := clampi(ceili(count/4.0),1,3)
	var side := (destination-origin).normalized().orthogonal()
	for i in stacks:
		var offset := side * (i-(stacks-1)*.5)*9
		var stack := ChipStackView.new(count,2,17.0 if intensity>1 else 15.0)
		_slide(stack,origin+offset,destination+offset*.45,i*.055,.43,0)

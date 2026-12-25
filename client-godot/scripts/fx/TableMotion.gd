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

const DEAL_START := .16
const DEAL_FLIGHT := .39
const DEAL_STAGGER := .055

static func hole_cards_duration(count: int) -> float:
	if not AppSettings.high_fx_quality or count == 0: return 0.0
	return DEAL_START + (count - 1) * DEAL_STAGGER + DEAL_FLIGHT

func deal_cards(origin: Vector2, targets: Array[Vector2], stagger: float = DEAL_STAGGER) -> void:
	if not AppSettings.high_fx_quality: return
	for i in targets.size():
		var card := PlayingCardView.new(Vector2(24,34))
		var direction := signf(targets[i].x-origin.x)
		_slide(card,origin,targets[i],DEAL_START+i*stagger,DEAL_FLIGHT,direction*.18)

func chips_fly(origin: Vector2, destination: Vector2, amount: int, intensity: int) -> void:
	if not AppSettings.high_fx_quality: return
	var piles := ChipStackView.split_amount(amount)
	var side := (destination-origin).normalized().orthogonal()
	for i in piles.size():
		var offset := side * (i-(piles.size()-1)*.5)*12
		var stack := ChipStackView.new(piles[i],19.0 if intensity>1 else 17.0)
		_slide(stack,origin+offset,destination+offset*.55,i*.09/maxi(1,piles.size()-1),.43,0)


func show_net(center: Vector2, net: int, major: bool) -> void:
	if not AppSettings.high_fx_quality or net == 0: return
	const Style := preload("res://scripts/ui/Lounge.gd")
	var win := net > 0
	var text := ("净赢 +" if win else "净输 −") + Style.amount(net)
	var label := Style.label(text, 32 if major else 24, Style.GOLD if win else Color("#ff9786"))
	label.add_theme_color_override("font_outline_color", Color("#160d13"))
	label.add_theme_constant_override("outline_size", 7)
	add_child(label)
	label.reset_size()
	label.pivot_offset = label.size * .5
	label.position = center - label.pivot_offset
	label.scale = Vector2.ONE * (.58 if win else 1.32)
	var motion := label.create_tween()
	motion.tween_property(label, "scale", Vector2.ONE, .24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	motion.parallel().tween_property(label, "position:y", label.position.y + (-36 if win else 28), .9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT if win else Tween.EASE_IN)
	motion.tween_property(label, "modulate:a", 0.0, .28)
	motion.tween_callback(label.queue_free)

class_name TableMotion
extends Control

## Share table components and screen coordinates with the seats and pot.
func _init() -> void:
	# Above the board and seats, below the price, clock, and controls.
	z_index = 27
	mouse_filter = MOUSE_FILTER_IGNORE

func clear() -> void:
	for item in get_children():
		item.hide()
		item.queue_free()

func _slide(item: Control, origin: Vector2, destination: Vector2, delay: float, seconds: float, turn: float, curve := false) -> Tween:
	FrameRate.boost(ceili((delay + seconds) * 1000.0) + 250)
	item.mouse_filter = MOUSE_FILTER_IGNORE
	item.pivot_offset = item.size * .5
	item.position = origin - item.pivot_offset
	item.rotation = turn
	item.modulate.a = 0
	# Transparent stacks still build every antialiased arc when added.
	# Let the original tween reveal each staggered stack on its first step.
	var staggered := item is ChipStackView and delay > 0
	if staggered: item.hide()
	add_child(item)
	var motion := item.create_tween()
	motion.tween_interval(delay)
	if staggered:
		motion.tween_callback(func():
			if not item.is_queued_for_deletion(): item.show())
	var finish := destination - item.pivot_offset
	if curve:
		# Lower seats push chips forward before turning toward the pot.
		# Leave the price visible while crossing the line below the board.
		motion.tween_property(item,"position:y",finish.y,seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		motion.parallel().tween_property(item,"position:x",finish.x,seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	elif item is PlayingCardView and destination.y-origin.y > 300 and absf(destination.x-origin.x) < 40:
		# The bottom seat lies directly behind the pot. Arc the two passes
		# around its left edge without changing the ease, landing or timing.
		var bow := minf(126.0,(destination.y-origin.y)*.18)
		var start := item.position
		motion.tween_method(func(t: float):
			item.position = start.lerp(finish,t) - Vector2(4.0*bow*t*(1.0-t),0),
			0.0,1.0,seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		motion.tween_property(item,"position",finish,seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	motion.parallel().tween_property(item,"rotation",0.0,seconds)
	motion.parallel().tween_property(item,"modulate:a",.94,.07)
	motion.parallel().tween_property(item,"modulate:a",0.0,.12).set_delay(seconds-.12)
	motion.tween_callback(item.queue_free)
	return motion

const DEAL_START := .16
const DEAL_FLIGHT := .39
const DEAL_STAGGER := .055

static func hole_cards_duration(count: int) -> float:
	if not GameState.table_motion_enabled() or count == 0: return 0.0
	return DEAL_START + (count - 1) * DEAL_STAGGER + DEAL_FLIGHT

func deal_cards(origin: Vector2, targets: Array[Vector2], stagger: float = DEAL_STAGGER) -> void:
	if not GameState.table_motion_enabled(): return
	for i in targets.size():
		var card := PlayingCardView.new(PlayingCardView.DEAL_SIZE)
		var direction := signf(targets[i].x-origin.x)
		_slide(card,origin,targets[i],DEAL_START+i*stagger,DEAL_FLIGHT,direction*.18)

func chips_fly(origin: Vector2, destination: Vector2, amount: int, intensity: int, payout := false) -> void:
	if not GameState.table_motion_enabled(): return
	var curve := not payout and origin.y > destination.y
	var piles := ChipStackView.split_amount(amount)
	var side := (destination-origin).normalized().orthogonal()
	for i in piles.size():
		var offset := side * (i-(piles.size()-1)*.5)*12
		var stack := ChipStackView.new(piles[i],19.0 if intensity>1 else 17.0)
		_slide(stack,origin+offset,destination+offset*.55,i*.09/maxi(1,piles.size()-1),.43,0,curve)


# First use of the outlined payout text otherwise falls on the same frame
# as the result film, face changes, and pot animation. Rasterize fixed public
# typography in small batches using the real font and outline sizes. No node
# enters the visible scene, and nothing reads the pending hand or its outcome.
const RESULT_OUTLINE := 6
const RESULT_LARGE := 28
const RESULT_SMALL := 21
# First-use button and brush glyphs can coincide with a large raise.
# These are fixed UI strings, independent of anyone's cards or intentions.
const _BRUSH_GLYPHS := [
	[34, 0, "大注加跟"],
	[34, 0, "全押过弃"],
]
const _RESULT_GLYPHS := _BRUSH_GLYPHS + [
	[14, 0, "过 / 弃自动过牌"],
	[14, 0, "跟任何（不含全押）"],
	[16, 0, "跟注加注至全押"],
	[13, 0, "最小半池¾底全下调"],
	[13, 0, "0123456789,"],
	[17, 0, "弃牌过牌加注"],
	[14, 0, "你 · 0123456789,"],
	[RESULT_LARGE, RESULT_OUTLINE, "净赢输"],
	[RESULT_LARGE, RESULT_OUTLINE, "−+01234"],
	[RESULT_LARGE, RESULT_OUTLINE, "56789,"],
	[14, 4, "赢得筹码"],
	[14, 4, "本手净盈亏"],
	[14, 4, "−+0123456789,"],
	[16, 0, "查看结算"],
	[RESULT_SMALL, RESULT_OUTLINE, "净赢输"],
	[RESULT_SMALL, RESULT_OUTLINE, "−+01234"],
	[RESULT_SMALL, RESULT_OUTLINE, "56789,"],
]
var _glyph_batch := 0

func needs_result_text() -> bool:
	return _glyph_batch < _RESULT_GLYPHS.size()


func prepare_result_text() -> void:
	if not needs_result_text(): return
	var batch: Array = _RESULT_GLYPHS[_glyph_batch]
	_glyph_batch += 1
	var font := UiTheme.font_brush() if _glyph_batch <= _BRUSH_GLYPHS.size() else UiTheme.font_ui()
	# This canvas is detached. Use the actual viewport scale so that a
	# high-density phone warms the same atlas as the visible labels.
	const JUSTIFY := TextServer.JUSTIFICATION_KASHIDA | TextServer.JUSTIFICATION_WORD_BOUND
	var scale_factor := get_viewport().get_oversampling()
	var item := RenderingServer.canvas_item_create()
	if batch[1] > 0:
		font.draw_string_outline(item, Vector2.ZERO, batch[2], HORIZONTAL_ALIGNMENT_LEFT, -1, batch[0], batch[1],
			Color.WHITE, JUSTIFY, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, scale_factor)
	font.draw_string(item, Vector2.ZERO, batch[2], HORIZONTAL_ALIGNMENT_LEFT, -1, batch[0],
		Color.WHITE, JUSTIFY, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, scale_factor)
	RenderingServer.free_rid(item)


func show_net(center: Vector2, net: int, major: bool, space := Vector2.ZERO) -> void:
	if not GameState.table_motion_enabled() or net == 0: return
	FrameRate.boost(2200)
	const Style := preload("res://scripts/ui/Lounge.gd")
	var win := net > 0
	var text := ("净赢 +" if win else "净输 −") + Style.amount(net)
	var label := Style.label(text, RESULT_LARGE if major else RESULT_SMALL, Style.GOLD if win else Color("#ff9786"))
	label.add_theme_color_override("font_outline_color", Color("#160d13"))
	label.add_theme_constant_override("outline_size", RESULT_OUTLINE)
	add_child(label)
	label.reset_size()
	label.pivot_offset = label.size * .5
	var resting := 1.0
	var initial := .58 if win else 1.18
	var travel := -36.0 if win else 28.0
	if space.x > 0 and space.y > 0:
		# Allow for the overshoot of the win tween. Preserve the full signed
		# amount, including all digits, for narrow screens and long payouts.
		var max_zoom := minf(space.x / (label.size.x + RESULT_OUTLINE * 2), space.y * .90 / label.size.y)
		resting = minf(1.0, max_zoom / (1.05 if win else 1.12))
		initial = minf(initial * resting, max_zoom)
		var peak := resting * 1.05 if win else initial
		var distance := maxf(0, space.y - peak * label.size.y)
		travel = clampf(travel, -distance, distance)
		center.y -= travel * .5
	label.position = center - label.pivot_offset
	label.scale = Vector2.ONE * initial
	var motion := label.create_tween()
	motion.tween_property(label, "scale", Vector2.ONE * resting, .24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	motion.parallel().tween_property(label, "position:y", label.position.y + travel, .9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT if win else Tween.EASE_IN)
	motion.tween_property(label, "modulate:a", 0.0, .28)
	motion.tween_callback(label.queue_free)

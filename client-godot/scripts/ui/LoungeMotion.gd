extends RefCounted
## UI time is measured in seconds, independent of the physics tick and FPS cap.

static func reduced() -> bool:
	return DisplayServer.accessibility_should_reduce_animation() == 1


# Replace only the tween that owns this property. Start from the current value
# so a second touch can interrupt a release or a change of destination.
static func channel(node: Node, key: StringName) -> Tween:
	var previous: Tween = node.get_meta(key) if node.has_meta(key) else null
	if previous:
		previous.kill()
	var tween := node.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	node.set_meta(key, tween)
	return tween


static func bind_press(button: Button, face: Control) -> void:
	button.button_down.connect(_press.bind(face, true))
	button.button_up.connect(_press.bind(face, false))
	button.visibility_changed.connect(func():
		if not button.is_visible_in_tree() and face.has_meta(&"press_motion"):
			face.get_meta(&"press_motion").kill()
			face.scale = Vector2.ONE)


static func _press(face: Control, down: bool) -> void:
	if not face.is_inside_tree() or reduced():
		return
	face.pivot_offset = face.size * .5
	var depth := clampf(9.0 / maxf(face.size.x, 1), .018, .055)
	if down:
		face.scale = Vector2.ONE * minf(face.scale.x,1.0-depth*.35)
	var target := Vector2.ONE * (1.0 - depth if down else 1.0)
	channel(face, &"press_motion").tween_property(face, "scale", target, .075 if down else .19)


# Only the foreground moves. Keep artwork, safe areas and keyboard lift intact.
static func reveal(content: Control, distance: float) -> void:
	FrameRate.boost(350)
	var tween := channel(content, &"reveal_motion").set_parallel()
	content.modulate.a = .42
	tween.tween_property(content, "modulate:a", 1.0, .16)
	content.position.x = 0 if reduced() else distance
	if content.position.x:
		tween.tween_property(content, "position:x", 0.0, .245).set_trans(Tween.TRANS_QUART)

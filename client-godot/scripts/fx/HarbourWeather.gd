extends Node2D
## Godot counterpart of website/src/rain.ts, in the portrait's logical pixels.
## The cast is baked into the artwork, so keep the centre clear.
var _rng := RandomNumberGenerator.new()
var _drops := PackedVector4Array() # Normalized x/y, depth, brightness
var _size := Vector2.ZERO
var _wind := 0.0
var _velocity := 1.0
var _count := 0.0
var _fade := 0.0
var _pending := 0.0
var _time := 0.0
var _rain := .85
var _from := .85
var _target := _rng.randf_range(.55, 1.1)
var _elapsed := 0.0
var _duration := _rng.randf_range(6, 10)
var _quiet_changes := 0
var _until_strike := _rng.randf_range(5, 15)
var _age := 1.0
var _intensity := 0.0
var _origin := Vector2.ZERO
var _paths: Array[PackedVector2Array] = []
var _cloud := GradientTexture2D.new()

func _ready() -> void:
	_cloud.fill = GradientTexture2D.FILL_RADIAL
	_cloud.fill_from = Vector2(.5, .5)
	_cloud.fill_to = Vector2(1, .5)
	_cloud.gradient = Gradient.new()
	_cloud.gradient.colors = [Color("#c8e5ff9c"), Color("#8caaff00")]
	visibility_changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	set_process(is_visible_in_tree())
	_age = 1.0
	queue_redraw()

func _process(delta: float) -> void:
	if not AppSettings.hall_weather or not AppSettings.high_fx_quality:
		if _time > 0:
			_time = 0
			_age = 1
			queue_redraw()
		return
	_pending += delta
	if _pending < .032:
		return
	var dt := minf(_pending, .06)
	_pending = 0
	var rect: Rect2 = get_parent().picture_rect()
	if not rect.has_area():
		return
	if _size != rect.size:
		_age = 1
		_size = rect.size
	position = rect.position
	_time += dt
	_advance_rain(dt)
	_until_strike -= dt
	_age += dt
	if _until_strike <= 0:
		_strike(rect.size)
	_wind = .12 + .08 * _rain + .055 * sin(_time / 2.7)
	_velocity = .8 + .2 * _rain
	var density := minf(390, rect.get_area() / 2400)
	_count = density * _rain
	_fade = maxf(4, density * .1)
	while _drops.size() < _count:
		_drops.append(Vector4(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()))
	for i in ceili(_count):
		var d := _drops[i]
		var distance := dt * (210 + d.z * 390) * _velocity
		d.x = wrapf(d.x - distance * _wind / rect.size.x, 0, 1)
		d.y = wrapf(d.y + distance / rect.size.y, 0, 1)
		_drops[i] = d
	queue_redraw()

func _advance_rain(dt: float) -> void:
	_elapsed += dt
	if _elapsed >= _duration:
		_elapsed -= _duration
		_from = _target
		if _from > 1.2:
			_target = _rng.randf_range(.5, .75)
			_duration = _rng.randf_range(8, 13)
			_quiet_changes = _rng.randi_range(2, 4)
		elif _quiet_changes > 0:
			_target = _rng.randf_range(.55, 1.13)
			_duration = _rng.randf_range(5, 9)
			_quiet_changes -= 1
		else:
			_target = _rng.randf_range(1.8, 2.3)
			_duration = _rng.randf_range(3, 5)
	_rain = lerpf(_from, _target, smoothstep(0, _duration, _elapsed))

func _strike(size: Vector2) -> void:
	_until_strike = _rng.randf_range(5, 15)
	_age = 0
	_intensity = _rng.randf_range(.45, 1)
	# Open space to the right of the face, below the wallet and settings.
	_origin = Vector2(_rng.randf_range(.83, .92), _rng.randf_range(.1, .18)) * size
	_paths.clear()
	var reach := minf(size.y * .43, size.x * .42)
	var point := _origin
	var bolt := PackedVector2Array([point])
	for i in 32:
		point += _step(reach, 0)
		point.x = clampf(point.x, size.x * .76, size.x * .97)
		bolt.append(point)
		if i in [7, 14, 21]:
			var fork := PackedVector2Array([point])
			for j in 10:
				var tip := fork[-1] + _step(reach, -.42 if i == 14 else .42)
				if tip.x < size.x * .72 or tip.x > size.x * .99:
					break
				fork.append(tip)
			if fork.size() > 1:
				_paths.append(fork)
	_paths.push_front(bolt)

func _step(reach: float, drift: float) -> Vector2:
	return reach * Vector2((_rng.randf() - .5 + drift) * .07, _rng.randf_range(.25, 1.75) / 32)

func _draw() -> void:
	if not AppSettings.hall_weather or not AppSettings.high_fx_quality or _time == 0:
		return
	var size := _size
	if _age < 1:
		var pulse := _intensity * (_age * 10 if _age < .1 else pow((1 - _age) / .9, 3))
		var radius := size * Vector2(.29, .42)
		var cloud := Rect2(_origin + Vector2(0, size.y * .09) - radius, radius * 2)
		var clipped := cloud.intersection(Rect2(Vector2.ZERO, size))
		var uv := Rect2((clipped.position - cloud.position) / cloud.size, clipped.size / cloud.size)
		draw_texture_rect_region(_cloud, clipped, Rect2(uv.position * _cloud.get_size(), uv.size * _cloud.get_size()), Color(Color.WHITE, pulse))
		for i in _paths.size():
			var width := 1.6 if i == 0 else .8
			var path := _paths[i]
			var colors := PackedColorArray()
			for j in path.size():
				var t := float(j) / (path.size() - 1)
				var fade := 1 - smoothstep(.65, 1, t)
				if i == 0:
					fade *= smoothstep(0, .15, t)
				colors.append(Color(Color("#e3f6ff"), pulse * fade))
			draw_polyline_colors(path, colors, width, true)
	for i in ceili(_count):
		var d := _drops[i]
		var alpha := smoothstep(.19, .39, absf(d.x - .5)) * (1 - smoothstep(.55, .81, d.y))
		alpha *= smoothstep(0, .14, d.y) * smoothstep(.02, .07, minf(d.x, 1 - d.x))
		if alpha <= 0:
			continue
		var color := Color("#ffdb9c") if d.y > .48 else Color("#b6d6d3")
		color.a = alpha * (.07 + .25 * d.w) * minf(1, (_count - i) / _fade)
		var start := Vector2(d.x, d.y) * size
		var length := (210 + d.z * 390) * _velocity * .039
		draw_line(start, start + Vector2(-_wind, 1) * length, color, .45 + d.z * .65, true)

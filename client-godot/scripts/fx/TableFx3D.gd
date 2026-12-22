class_name TableFx3D
extends SubViewportContainer

## Fullscreen transparent 3D Table-Space FX Engine (matching & exceeding original fx3d.ts):
## Uses a 1:1 screen-mapped orthographic 3D camera so every table anchor (seat, bet, pot, board, dealer)
## spawns real PBR-lit 3D spinning gold coins, striped casino chips, fluttering Macau banknotes,
## spinning playing cards, expanding shockwave rings, vertical jackpot pillars, menacing auras & crystal shards!
## Automatically sleeps (UPDATE_DISABLED) when zero active particles exist.

var _vp: SubViewport
var _cam: Camera3D
var _root: Node3D

var _coin_mesh: CylinderMesh
var _chip_mesh: CylinderMesh
var _bill_mesh: QuadMesh
var _card_mesh: QuadMesh
var _shard_mesh: PrismMesh
var _ring_mesh: TorusMesh
var _spark_mesh: QuadMesh
var _pillar_mesh: QuadMesh

var _coin_mat: StandardMaterial3D
var _chip_mats: Array[StandardMaterial3D] = []
var _bill_mat: StandardMaterial3D
var _card_mat: StandardMaterial3D
var _shard_mat: StandardMaterial3D

var _bodies: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _pillars: Array[Dictionary] = []

const CHIP_PALETTE: Array[Color] = [
	Color("#e61c34"),
	Color("#ffd040"),
	Color("#19c39a"),
	Color("#2988ff"),
	Color("#f4ece2"),
	Color("#9b3cff"),
]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stretch = true
	stretch_shrink = 1
	_build_3d()
	resized.connect(_sync_camera)
	call_deferred("_sync_camera")


func _build_3d() -> void:
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#fff2dc")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 25, 0)
	key.light_color = Color("#fff4d2")
	key.light_energy = 1.35
	_vp.add_child(key)

	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(25, -45, 0)
	rim.light_color = Color("#ff8a4c")
	rim.light_energy = 0.75
	_vp.add_child(rim)

	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.near = 0.1
	_cam.far = 2000.0
	_cam.current = true
	_vp.add_child(_cam)

	_root = Node3D.new()
	_vp.add_child(_root)

	# Shared 3D geometries & PBR materials
	_coin_mesh = CylinderMesh.new()
	_coin_mesh.top_radius = 12.0
	_coin_mesh.bottom_radius = 12.0
	_coin_mesh.height = 3.2
	_coin_mesh.radial_segments = 16
	_coin_mat = StandardMaterial3D.new()
	_coin_mat.albedo_color = Color("#ffd954")
	_coin_mat.metallic = 0.94
	_coin_mat.roughness = 0.16
	_coin_mat.emission_enabled = true
	_coin_mat.emission = Color("#e09112")
	_coin_mat.emission_energy_multiplier = 0.65

	_chip_mesh = CylinderMesh.new()
	_chip_mesh.top_radius = 11.5
	_chip_mesh.bottom_radius = 11.5
	_chip_mesh.height = 3.4
	_chip_mesh.radial_segments = 16
	var chip_tex := load("res://assets/textures/chip.png") as Texture2D
	for c in CHIP_PALETTE:
		var cm := StandardMaterial3D.new()
		cm.albedo_color = c
		if chip_tex:
			cm.albedo_texture = chip_tex
		cm.roughness = 0.32
		cm.metallic = 0.18
		_chip_mats.append(cm)

	_bill_mesh = QuadMesh.new()
	_bill_mesh.size = Vector2(54.0, 28.0)
	_bill_mat = StandardMaterial3D.new()
	_bill_mat.albedo_texture = load("res://assets/textures/bill.png") as Texture2D
	_bill_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bill_mat.roughness = 0.42
	_bill_mat.emission_enabled = true
	_bill_mat.emission = Color("#ffe599")
	_bill_mat.emission_energy_multiplier = 0.22

	_card_mesh = QuadMesh.new()
	_card_mesh.size = Vector2(36.0, 50.0)
	_card_mat = StandardMaterial3D.new()
	_card_mat.albedo_texture = load("res://assets/textures/card_back.png") as Texture2D
	_card_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_card_mat.roughness = 0.35

	_shard_mesh = PrismMesh.new()
	_shard_mesh.size = Vector3(16.0, 28.0, 6.0)
	_shard_mat = StandardMaterial3D.new()
	_shard_mat.albedo_color = Color("#b866ff")
	_shard_mat.metallic = 0.75
	_shard_mat.roughness = 0.12
	_shard_mat.emission_enabled = true
	_shard_mat.emission = Color("#9b3cff")
	_shard_mat.emission_energy_multiplier = 0.85

	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 0.82
	_ring_mesh.outer_radius = 1.0
	_ring_mesh.rings = 28
	_ring_mesh.ring_segments = 8

	_spark_mesh = QuadMesh.new()
	_spark_mesh.size = Vector2(8.0, 26.0)

	_pillar_mesh = QuadMesh.new()
	_pillar_mesh.size = Vector2(1.0, 1.0)


func _sync_camera() -> void:
	if _cam == null:
		return
	var s := size
	if s.x < 10.0 or s.y < 10.0:
		s = Vector2(430.0, 932.0)
	# Godot Ortho camera `size` is vertical world span when keep_aspect = KEEP_HEIGHT
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.size = s.y
	_cam.position = Vector3(s.x * 0.5, -s.y * 0.5, 500.0)
	_cam.rotation = Vector3.ZERO


func _wake() -> void:
	_sync_camera()
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _wpos(pt: Vector2, z: float = 0.0) -> Vector3:
	return Vector3(pt.x, -pt.y, z)


func _spawn_body(mesh: Mesh, mat: Material, pos: Vector3, vel: Vector3, spin: Vector3, life: float, scale_v: float = 1.0, gravity: float = -1250.0, delay: float = 0.0, sway: float = 0.0, arc_target: Variant = null, arc_start: Vector3 = Vector3.ZERO, arc_h: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = Vector3.ONE * scale_v
	mi.rotation = Vector3(randf_range(0, TAU), randf_range(0, TAU), randf_range(0, TAU))
	mi.visible = delay <= 0.0
	_root.add_child(mi)
	_bodies.append({
		"node": mi,
		"pos": pos,
		"vel": vel,
		"spin": spin,
		"age": -delay,
		"life": life,
		"scale": scale_v,
		"grav": gravity,
		"sway": sway,
		"phase": randf_range(0.0, TAU),
		"arc_target": arc_target,
		"arc_start": arc_start,
		"arc_h": arc_h,
	})
	_wake()


func _spawn_ring(pt: Vector2, col: Color, max_r: float, life: float, delay: float = 0.0, tilt_x: float = 0.95) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _ring_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.6
	mi.material_override = mat
	mi.position = _wpos(pt, 40.0)
	mi.rotation = Vector3(tilt_x, randf_range(-0.2, 0.2), randf_range(0, TAU))
	mi.scale = Vector3.ONE * 4.0
	mi.visible = delay <= 0.0
	_root.add_child(mi)
	_rings.append({
		"node": mi,
		"mat": mat,
		"col": col,
		"max_r": max_r,
		"age": -delay,
		"life": life,
	})
	_wake()


func _spawn_pillar(pt: Vector2, col: Color, w: float, h: float, life: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _pillar_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(col.r, col.g, col.b, 0.45)
	mi.material_override = mat
	mi.position = _wpos(pt + Vector2(0, -h * 0.35), 20.0)
	mi.scale = Vector3(w, h, 1.0)
	_root.add_child(mi)
	_pillars.append({
		"node": mi,
		"mat": mat,
		"col": col,
		"base_w": w,
		"base_h": h,
		"age": 0.0,
		"life": life,
	})
	_wake()


# ---- Public FX API matching original fx3d.ts ----

func deal_cards(from_pt: Vector2, target_pts: Array[Vector2], stagger: float = 0.065) -> void:
	for i in range(target_pts.size()):
		var p0 := _wpos(from_pt, 60.0)
		var p1 := _wpos(target_pts[i], 60.0)
		_spawn_body(
			_card_mesh, _card_mat, p0, Vector3.ZERO,
			Vector3(randf_range(-4, 4), randf_range(8, 14), randf_range(-8, 8)),
			0.34, 0.85, 0.0, float(i) * stagger, 0.0, p1, p0, 55.0
		)


func chips_fly(from_pt: Vector2, to_pt: Vector2, count: int = 8, intensity: int = 1) -> void:
	var n := clampi(count, 3, 42)
	for i in range(n):
		var jitter0 := Vector2(randf_range(-16, 16), randf_range(-12, 12))
		var jitter1 := Vector2(randf_range(-18, 18), randf_range(-14, 14))
		var p0 := _wpos(from_pt + jitter0, 50.0 + float(i % 5) * 4.0)
		var p1 := _wpos(to_pt + jitter1, 50.0 + float(i % 5) * 4.0)
		var mat := _chip_mats[i % _chip_mats.size()]
		var dur := randf_range(0.36, 0.56)
		var delay := float(i) * (0.016 if intensity >= 2 else 0.025)
		var sc := randf_range(0.85, 1.15) * (1.15 if intensity >= 3 else 1.0)
		_spawn_body(
			_chip_mesh, mat, p0, Vector3.ZERO,
			Vector3(randf_range(-16, 16), randf_range(-14, 14), randf_range(-12, 12)),
			dur, sc, 0.0, delay, 0.0, p1, p0, randf_range(55.0, 125.0)
		)


func coin_fountain(at_pt: Vector2, intensity: int = 2) -> void:
	var n := 24 if intensity == 1 else (48 if intensity == 2 else 76)
	var p0 := _wpos(at_pt, 70.0)
	for i in range(n):
		var ang := randf_range(-0.95, 0.95)
		var up_v := randf_range(440.0, 820.0) * (1.0 + 0.14 * float(intensity - 1))
		var side_v := sin(ang) * randf_range(160.0, 420.0)
		var vel := Vector3(side_v, up_v, randf_range(-140.0, 140.0))
		var sc := randf_range(0.85, 1.38)
		_spawn_body(
			_coin_mesh, _coin_mat, p0, vel,
			Vector3(randf_range(-18, 18), randf_range(-18, 18), randf_range(-14, 14)),
			randf_range(1.15, 1.85), sc, -1180.0, float(i) * 0.014
		)
	_spawn_ring(at_pt, UiTheme.GOLD, 95.0 + float(intensity) * 35.0, 0.55)


func jackpot_burst(at_pt: Vector2, intensity: int = 2) -> void:
	# Multi-ring shockwaves + golden light pillar + massive 3D gold coins + sparkling streaks
	_spawn_ring(at_pt, UiTheme.GOLD, 160.0 + float(intensity) * 45.0, 0.65, 0.0, 1.1)
	_spawn_ring(at_pt, Color.WHITE, 120.0 + float(intensity) * 35.0, 0.45, 0.06, 0.0)
	_spawn_ring(at_pt, UiTheme.MAGENTA if intensity >= 3 else UiTheme.GOLD_HI, 220.0 + float(intensity) * 40.0, 0.78, 0.12, 0.75)
	_spawn_pillar(at_pt, UiTheme.GOLD, 90.0 + float(intensity) * 30.0, 620.0, 1.45)

	var p0 := _wpos(at_pt, 80.0)
	var coins := 36 if intensity == 1 else (64 if intensity == 2 else 96)
	for i in range(coins):
		var a := randf_range(0.0, TAU)
		var sp := randf_range(220.0, 680.0)
		var vel := Vector3(cos(a) * sp, sin(a) * sp + 340.0, randf_range(-160.0, 160.0))
		_spawn_body(
			_coin_mesh, _coin_mat, p0, vel,
			Vector3(randf_range(-20, 20), randf_range(-20, 20), randf_range(-16, 16)),
			randf_range(1.2, 2.0), randf_range(0.95, 1.55), -1100.0, randf_range(0.0, 0.18)
		)

	# Glowing sparks
	var sp_mat := StandardMaterial3D.new()
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sp_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sp_mat.albedo_color = UiTheme.GOLD_HI
	for _k in range(28 + intensity * 10):
		var a := randf_range(0.0, TAU)
		var spd := randf_range(360.0, 920.0)
		_spawn_body(
			_spark_mesh, sp_mat, p0,
			Vector3(cos(a) * spd, sin(a) * spd, 0.0),
			Vector3(0, 0, randf_range(-12, 12)),
			randf_range(0.35, 0.75), randf_range(0.7, 1.3), -420.0
		)


func money_rain(intensity: int = 2) -> void:
	# Full-screen cascading 3D Macau banknotes + gleaming metallic gold coins + chips!
	var w := size.x if size.x > 60.0 else 430.0
	var bills := 32 if intensity == 1 else (58 if intensity == 2 else 90)
	var coins := 28 if intensity == 1 else (52 if intensity == 2 else 84)
	for i in range(bills):
		var x := randf_range(16.0, w - 16.0)
		var y := randf_range(-90.0, -10.0)
		var delay := randf_range(0.0, 1.65)
		var sc := randf_range(0.95, 1.48)
		_spawn_body(
			_bill_mesh, _bill_mat, _wpos(Vector2(x, y), randf_range(40.0, 120.0)),
			Vector3(randf_range(-55.0, 55.0), randf_range(-340.0, -520.0), 0.0),
			Vector3(randf_range(-6, 6), randf_range(-8, 8), randf_range(-6, 6)),
			randf_range(2.2, 3.3), sc, -80.0, delay, randf_range(45.0, 110.0)
		)
	for i in range(coins):
		var x := randf_range(14.0, w - 14.0)
		var y := randf_range(-80.0, -10.0)
		var delay := randf_range(0.0, 1.5)
		var sc := randf_range(0.9, 1.45)
		_spawn_body(
			_coin_mesh, _coin_mat, _wpos(Vector2(x, y), randf_range(50.0, 130.0)),
			Vector3(randf_range(-40.0, 40.0), randf_range(-420.0, -680.0), 0.0),
			Vector3(randf_range(-16, 16), randf_range(-16, 16), randf_range(-14, 14)),
			randf_range(1.7, 2.7), sc, -260.0, delay
		)


func impact(at_pt: Vector2, col: Color = UiTheme.GOLD, scale_f: float = 1.0) -> void:
	_spawn_ring(at_pt, col, 110.0 * scale_f, 0.45, 0.0, 1.05)
	_spawn_ring(at_pt, Color.WHITE, 75.0 * scale_f, 0.30, 0.03, 0.0)
	if scale_f > 1.15:
		_spawn_ring(at_pt, col, 165.0 * scale_f, 0.60, 0.07, 0.65)
	var sp_mat := StandardMaterial3D.new()
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sp_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sp_mat.albedo_color = col.lightened(0.25)
	var p0 := _wpos(at_pt, 65.0)
	for _i in range(int(18 * scale_f)):
		var a := randf_range(0.0, TAU)
		var spd := randf_range(260.0, 680.0) * scale_f
		_spawn_body(
			_spark_mesh, sp_mat, p0,
			Vector3(cos(a) * spd, sin(a) * spd, 0.0),
			Vector3(0, 0, a),
			randf_range(0.22, 0.46), randf_range(0.65, 1.2) * scale_f, 0.0
		)


func reveal_burst(at_pt: Vector2, col: Color = UiTheme.GOLD) -> void:
	impact(at_pt, col, 0.95)


func menacing(at_pt: Vector2, duration: float = 1.6) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color("#ff2a6d")
	for i in range(22):
		var delay := randf_range(0.0, duration * 0.7)
		var off := Vector2(randf_range(-44.0, 44.0), randf_range(-16.0, 26.0))
		_spawn_body(
			_spark_mesh, mat, _wpos(at_pt + off, 55.0),
			Vector3(randf_range(-25.0, 25.0), randf_range(120.0, 240.0), 0.0),
			Vector3(0, 0, randf_range(-2, 2)),
			randf_range(0.45, 0.85), randf_range(0.8, 1.5), 40.0, delay, 16.0
		)


func shatter(at_pt: Vector2) -> void:
	_spawn_ring(at_pt, Color("#9b3cff"), 135.0, 0.55, 0.0, 0.35)
	var p0 := _wpos(at_pt, 70.0)
	for _i in range(26):
		var a := randf_range(0.0, TAU)
		var sp := randf_range(180.0, 560.0)
		_spawn_body(
			_shard_mesh, _shard_mat, p0,
			Vector3(cos(a) * sp, sin(a) * sp + 180.0, randf_range(-140.0, 140.0)),
			Vector3(randf_range(-16, 16), randf_range(-16, 16), randf_range(-16, 16)),
			randf_range(0.8, 1.4), randf_range(0.7, 1.35), -980.0
		)


func _process(delta: float) -> void:
	if _bodies.is_empty() and _rings.is_empty() and _pillars.is_empty():
		if _vp.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return

	var i := _bodies.size() - 1
	while i >= 0:
		var b: Dictionary = _bodies[i]
		b["age"] = float(b["age"]) + delta
		var age: float = b["age"]
		var node: MeshInstance3D = b["node"]
		if age < 0.0:
			i -= 1
			continue
		var life: float = b["life"]
		if age >= life:
			node.queue_free()
			_bodies.remove_at(i)
			i -= 1
			continue
		node.visible = true
		var k := age / life
		if b["arc_target"] != null:
			var p0: Vector3 = b["arc_start"]
			var p1: Vector3 = b["arc_target"]
			var ek := 1.0 - pow(1.0 - k, 3.0)
			var pos := p0.lerp(p1, ek)
			pos.y += sin(k * PI) * float(b["arc_h"])
			pos.z += sin(k * PI) * 80.0
			node.position = pos
		else:
			var vel: Vector3 = b["vel"]
			vel.y += float(b["grav"]) * delta
			b["vel"] = vel
			var pos: Vector3 = b["pos"] + vel * delta
			var sw: float = b["sway"]
			if sw > 0.0:
				pos.x += sin(age * 5.0 + float(b["phase"])) * sw * delta
			b["pos"] = pos
			node.position = pos
		var spin: Vector3 = b["spin"]
		node.rotation += spin * delta
		var sc: float = b["scale"]
		var fade_s := minf(1.0, age * 10.0) * (clampf((life - age) / 0.16, 0.0, 1.0) if age > life - 0.16 else 1.0)
		node.scale = Vector3.ONE * (sc * fade_s)
		i -= 1

	var r_i := _rings.size() - 1
	while r_i >= 0:
		var r: Dictionary = _rings[r_i]
		r["age"] = float(r["age"]) + delta
		var age: float = r["age"]
		var node: MeshInstance3D = r["node"]
		if age < 0.0:
			r_i -= 1
			continue
		var life: float = r["life"]
		if age >= life:
			node.queue_free()
			_rings.remove_at(r_i)
			r_i -= 1
			continue
		node.visible = true
		var k := age / life
		var ek := 1.0 - pow(1.0 - k, 4.0)
		var rad := lerpf(10.0, float(r["max_r"]), ek)
		node.scale = Vector3(rad, rad, rad * 0.45)
		var mat: StandardMaterial3D = r["mat"]
		var col: Color = r["col"]
		mat.albedo_color = Color(col.r, col.g, col.b, pow(1.0 - k, 1.35))
		r_i -= 1

	var p_i := _pillars.size() - 1
	while p_i >= 0:
		var pl: Dictionary = _pillars[p_i]
		pl["age"] = float(pl["age"]) + delta
		var age: float = pl["age"]
		var life: float = pl["life"]
		var node: MeshInstance3D = pl["node"]
		if age >= life:
			node.queue_free()
			_pillars.remove_at(p_i)
			p_i -= 1
			continue
		var k := age / life
		var a := minf(1.0, k / 0.12) * pow(1.0 - k, 1.3) * 0.52
		var mat: StandardMaterial3D = pl["mat"]
		var col: Color = pl["col"]
		mat.albedo_color = Color(col.r, col.g, col.b, a)
		node.scale = Vector3(float(pl["base_w"]) * (1.0 + 0.35 * sin(age * 16.0)), float(pl["base_h"]), 1.0)
		p_i -= 1

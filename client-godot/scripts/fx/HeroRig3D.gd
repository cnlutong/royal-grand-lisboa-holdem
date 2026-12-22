class_name HeroRig3D
extends Node3D

## Drives the studio-sculpted Blender 5.3 Armature-skinned 3D character GLB models
## (hero_0..4 & chief dealer hero_99) with smooth Skeleton3D bone posing (relative
## to rest pose), preserved PBR/anime face & brocade textures, metallic gold accents,
## subtle CULL_FRONT anime ink rim outline, and zero null-material errors.

const POSES_PATH := "res://assets/models/hero_poses.json"

static var _poses_db: Dictionary = {}
static var _poses_loaded: bool = false
static var _ink_outline_mat: StandardMaterial3D

var character_id: int = 0
var enable_auto_fidget: bool = true
## Enables lively on-table dealer mode: richer idle breathing/sway, frequent varied
## autonomous micro-actions, periodic stance shifts, smooth gaze tracking, and facial expressions.
var dealer_table_mode: bool = false
var _model_root: Node3D
var _skeleton: Skeleton3D
var _is_pbr_hero: bool = false
var _is_humanoid_hero: bool = false
var _face_mesh: MeshInstance3D
var _anim_player: AnimationPlayer
var _anim_tree: AnimationTree
var _action_anim_node: AnimationNodeAnimation
var _humanoid_idle_clips: Array[String] = []
var _humanoid_ult_clips: Array[String] = []
var _humanoid_avail_clips: Dictionary = {}
var _prop_attach_r: BoneAttachment3D
var _prop_attach_l: BoneAttachment3D
var _prop_fan_node: Node3D
var _fan_trail_fx: GPUParticles3D
var _fan_tip_prev_pos: Vector3 = Vector3.ZERO
var _fan_tip_has_prev: bool = false
var _fan_open_target: float = 1.0
var _fan_open_cur: float = 1.0
var _fan_vis_target: float = 1.0
var _fan_vis_cur: float = 1.0
# Universal per-hero detached signature props (Heroes 0, 1, 3, 4, 5, 6, 7, 99) + speed-reactive trails
var _prop_nodes: Array[Node3D] = []
var _prop_base_scales: Array[float] = []
var _prop_trails: Array[GPUParticles3D] = []
var _prop_trail_prev_pos: Array[Vector3] = []
var _prop_trail_has_prev: Array[bool] = []
var _prop_trail_always: Array[bool] = []
var _prop_trail_thresh: Array[float] = []
# Direction B: Calibrated 3D wet-eye catchlight nodes (dart ahead of Head turns!)
var _eye_attach_l: BoneAttachment3D
var _eye_attach_r: BoneAttachment3D
var _eye_catch_l: MeshInstance3D
var _eye_catch_r: MeshInstance3D
var _eye_dart_x: float = 0.0
var _eye_dart_y: float = 0.0
var _eye_catch_base_y: float = 0.0
var _eye_catch_base_alpha: float = 0.42
# Direction A: Cinematic Action Camera Rig + Dynamic Mood Lighting state
var _stage_cam: Camera3D
var _stage_rim: OmniLight3D
var _stage_key: DirectionalLight3D
var _stage_scanned: bool = false
var _cine_timer: float = 0.0
var _cine_dur: float = 0.0
var _cine_fov_delta: float = 0.0
var _cine_pan_x: float = 0.0
var _cine_pan_y: float = 0.0
var _cine_shake: float = 0.0
var _cine_rim_boost: float = 0.0
var _cine_key_boost: float = 0.0
var _cine_rim_color: Color = Color.WHITE
var _cine_fov_cur: float = 0.0
var _cine_pan_cur: Vector2 = Vector2.ZERO
var _cine_rim_k: float = 0.0
var _live_modifier: _HumanoidLiveModifier
var _spring_sim: SpringBoneSimulator3D
var _spring_gust_strength: float = 0.0
var _spring_gust_dir: Vector3 = Vector3(0.85, 0.12, -0.50)
var _prev_rig_yaw: float = 0.0
var _bs_indices: Dictionary = {}
var _hum_blink_timer: float = 3.2
var _hum_blink_phase: float = -1.0
var _hum_double_blink: bool = false
var _hum_lip_open: float = 0.0
var _hum_saccade_timer: float = 1.6
var _hum_saccade_yaw: float = 0.0
var _hum_saccade_pitch: float = 0.0
var _hum_action_timer: float = 0.0
var _hum_action_dur: float = 0.0
var _hum_action_dramatic: bool = false
var _bone_indices: Dictionary = {}
var _bone_rest_quats: Dictionary = {}
var _joints: Dictionary = {}
var _poses: Dictionary = {}
var _current_pose: String = "idle"
var _action_pose: String = ""
var _action_timer: float = 0.0
var _action_duration: float = 0.0
var _time: float = 0.0

# Multi-variant stance, expression & ultimate choreography state
var _stance_idx: int = 0
var _prev_stance_bones: Dictionary = {}
var _stance_blend: float = 1.0
var _choreo_keys: Array = []
var _choreo_timer: float = 0.0
var _choreo_duration: float = 0.0
var _choreo_rhythm: String = ""
var _expr_cursor: int = 0
var _ult_cursor: int = 0
var _fidget_cooldown: float = 7.5
var _stance_shift_cooldown: float = 12.0
var _dealer_fidget_bag: Array[int] = []
var _dealer_action_variant: int = 0

# Smooth gaze tracking (degrees): dealer turns naturally toward acting seat / board / player
var _gaze_target_yaw: float = 0.0
var _gaze_target_pitch: float = 0.0
var _gaze_yaw: float = 0.0
var _gaze_pitch: float = 0.0

# Head-mounted 3D anime expression emblem + dual-eye starlight glint + living face overlays
var _head_attach: BoneAttachment3D
var _emote_lbl: Label3D
var _eye_glint: MeshInstance3D
var _emote_timer: float = 0.0
var _emote_duration: float = 0.0
var _emote_kind: String = ""
var _emote_color: Color = Color("#ffcf3a")

# Living face overlays for Chief Dealer (blink/wink/happy eyelids, cheek blush, mouth, eye sparkle)
var _face_mode: String = "normal" # normal | wink | smile | gasp | blush | focus | pity | kiss
var _face_mode_timer: float = 0.0
var _face_mode_duration: float = 0.0
var _lid_l: MeshInstance3D
var _lid_r: MeshInstance3D
var _blush_l: MeshInstance3D
var _blush_r: MeshInstance3D
var _mouth_mesh: MeshInstance3D
var _sparkle_l: MeshInstance3D
var _sparkle_r: MeshInstance3D
var _blink_timer: float = 2.6
var _blink_phase: float = -1.0
var _double_blink_pending: bool = false
var _blush_level: float = 0.14
var _speak_phase: float = 0.0


static func _load_poses_db() -> void:
	if _poses_loaded:
		return
	_poses_loaded = true
	if FileAccess.file_exists(POSES_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(POSES_PATH))
		if parsed is Dictionary:
			_poses_db = parsed


static func _get_outline_mat() -> StandardMaterial3D:
	if _ink_outline_mat == null:
		_ink_outline_mat = StandardMaterial3D.new()
		_ink_outline_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ink_outline_mat.albedo_color = Color("#14060a")
		_ink_outline_mat.cull_mode = BaseMaterial3D.CULL_FRONT
		_ink_outline_mat.grow = true
		_ink_outline_mat.grow_amount = 0.0036
	return _ink_outline_mat


func load_hero(id: int, enable_outline: bool = true) -> bool:
	_load_poses_db()
	character_id = id

	if _model_root and is_instance_valid(_model_root):
		_model_root.queue_free()
		_model_root = null
	_skeleton = null
	_is_pbr_hero = false
	_is_humanoid_hero = false
	_face_mesh = null
	_anim_player = null
	_anim_tree = null
	_action_anim_node = null
	_humanoid_idle_clips.clear()
	_humanoid_ult_clips.clear()
	_humanoid_avail_clips.clear()
	_prop_attach_r = null
	_prop_attach_l = null
	_prop_fan_node = null
	_fan_trail_fx = null
	_fan_tip_has_prev = false
	_fan_open_target = 1.0
	_fan_open_cur = 1.0
	_fan_vis_target = 1.0
	_fan_vis_cur = 1.0
	_prop_nodes.clear()
	_prop_base_scales.clear()
	_prop_trails.clear()
	_prop_trail_prev_pos.clear()
	_prop_trail_has_prev.clear()
	_prop_trail_always.clear()
	_prop_trail_thresh.clear()
	_eye_attach_l = null
	_eye_attach_r = null
	_eye_catch_l = null
	_eye_catch_r = null
	_eye_dart_x = 0.0
	_eye_dart_y = 0.0
	_stage_scanned = false
	_cine_timer = 0.0
	_cine_dur = 0.0
	_cine_fov_cur = 0.0
	_cine_pan_cur = Vector2.ZERO
	_cine_rim_k = 0.0
	_live_modifier = null
	_spring_sim = null
	_spring_gust_strength = 0.0
	_prev_rig_yaw = rotation.y
	_bs_indices.clear()
	_hum_blink_timer = randf_range(2.2, 4.4)
	_hum_blink_phase = -1.0
	_hum_double_blink = false
	_hum_lip_open = 0.0
	_hum_saccade_timer = randf_range(1.2, 2.6)
	_hum_saccade_yaw = 0.0
	_hum_saccade_pitch = 0.0
	_hum_action_timer = 0.0
	_hum_action_dur = 0.0
	_hum_action_dramatic = false
	_head_attach = null
	_emote_lbl = null
	_eye_glint = null
	_lid_l = null
	_lid_r = null
	_blush_l = null
	_blush_r = null
	_mouth_mesh = null
	_sparkle_l = null
	_sparkle_r = null
	_bone_indices.clear()
	_bone_rest_quats.clear()
	_joints.clear()
	_choreo_keys.clear()
	_choreo_duration = 0.0
	_choreo_timer = 0.0
	_choreo_rhythm = ""
	_emote_timer = 0.0
	_emote_duration = 0.0
	_face_mode = "normal"
	_face_mode_timer = 0.0
	_face_mode_duration = 0.0
	_blink_timer = randf_range(1.4, 2.8)
	_blink_phase = -1.0
	_double_blink_pending = false
	_blush_level = 0.14
	_stance_idx = 0
	_prev_stance_bones.clear()
	_stance_blend = 1.0
	_fidget_cooldown = randf_range(2.4, 4.2) if dealer_table_mode else randf_range(6.5, 9.5)
	_stance_shift_cooldown = randf_range(10.0, 15.0)
	_dealer_fidget_bag.clear()

	var path := "res://assets/models/hero_%d.glb" % id
	if not ResourceLoader.exists(path):
		# Graceful fallback while a brand-new hero's 3D GLB is still pending export
		var fallback_id := 5 if Characters.get_fighter(id).get("gender", "m") == "f" else 0
		var fallback_path := "res://assets/models/hero_%d.glb" % fallback_id
		if ResourceLoader.exists(fallback_path):
			path = fallback_path
		else:
			return false

	var packed := load(path) as PackedScene
	if packed == null:
		return false

	_model_root = packed.instantiate() as Node3D
	if _model_root == null:
		return false

	# Patch materials & discover Skeleton3D BEFORE add_child so RenderingServer never sees null!
	_index_rig(_model_root)
	_enhance_materials(_model_root, Characters.get_fighter(id), enable_outline)
	add_child(_model_root)
	_setup_head_vfx()

	if _is_humanoid_hero:
		_setup_humanoid_pipeline(id)
		return true

	var entry: Dictionary = _poses_db.get(str(id), {})
	_poses = entry.get("poses", {})
	_current_pose = "idle"
	_action_pose = ""
	_apply_blended_pose("idle", "idle", 0.0)
	return true


func _setup_head_vfx() -> void:
	var head_bname := "Head" if _bone_indices.has("Head") else ("head" if _bone_indices.has("head") else "")
	if _skeleton == null or head_bname.is_empty():
		return
	_head_attach = BoneAttachment3D.new()
	_head_attach.bone_name = head_bname
	_skeleton.add_child(_head_attach)

	# Crisp floating 3D anime expression emblem beside the head (zero face distortion!)
	_emote_lbl = Label3D.new()
	_emote_lbl.position = Vector3(0.145, 0.155, 0.05) if dealer_table_mode else Vector3(0.21, 0.17, 0.04)
	_emote_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_emote_lbl.no_depth_test = true
	_emote_lbl.pixel_size = 0.00145 if dealer_table_mode else 0.0017
	_emote_lbl.font_size = 42
	_emote_lbl.outline_size = 10
	_emote_lbl.outline_modulate = Color("#12040a")
	_emote_lbl.font = UiTheme.font_display()
	_emote_lbl.visible = false
	_head_attach.add_child(_emote_lbl)

	# Soft 4-point diamond anime star-flare glint (never a hard rectangle!)
	_eye_glint = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.32, 0.12) if dealer_table_mode else Vector2(0.42, 0.16)
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	gm.no_depth_test = true
	gm.albedo_texture = _get_star_flare_tex()
	gm.albedo_color = Color("#ffe58f")
	_eye_glint.mesh = qm
	_eye_glint.material_override = gm
	var eye_y := 0.095 if character_id in [2, 3, 4, 5, 6, 99] else 0.115
	_eye_glint.position = Vector3(0.042, eye_y, 0.175) if character_id == 99 else Vector3(0.035, eye_y, 0.13)
	_eye_glint.visible = false
	_head_attach.add_child(_eye_glint)

	# Precision-fitted living facial expression overlays ONLY for legacy non-Humanoid Chief Dealer 99
	if _is_pbr_hero and character_id == 99 and not _is_humanoid_hero:
		_setup_dealer_face_overlays()


func _setup_dealer_face_overlays() -> void:
	# 1. Left & Right eyelid overlays (exact measured eye landmarks on hero_99.glb; hidden when eyes open)
	var lid_mesh := QuadMesh.new()
	lid_mesh.size = Vector2(0.046, 0.038)
	for side: String in ["L", "R"]:
		var is_l: bool = (side == "L")
		var mi := MeshInstance3D.new()
		mi.mesh = lid_mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.78
		mat.metallic = 0.0
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.albedo_texture = _get_eyelid_blink_tex()
		mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if is_l:
			mi.position = Vector3(0.0445, 0.0955, 0.1715)
			mi.rotation_degrees = Vector3(-4.0, 17.5, -2.0)
			_lid_l = mi
		else:
			mi.position = Vector3(-0.0435, 0.0968, 0.1718)
			mi.rotation_degrees = Vector3(-2.5, -14.5, 2.0)
			_lid_r = mi
		mi.visible = false
		_head_attach.add_child(mi)

	# 2. Delicate iris starlight sparkles (gives the dealer's emerald eyes living shimmer!)
	var sp_mesh := QuadMesh.new()
	sp_mesh.size = Vector2(0.015, 0.015)
	for side: String in ["L", "R"]:
		var is_l: bool = (side == "L")
		var mi := MeshInstance3D.new()
		mi.mesh = sp_mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.albedo_texture = _get_star_flare_tex()
		mat.albedo_color = Color(1.0, 0.98, 0.88, 0.25)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if is_l:
			mi.position = Vector3(0.047, 0.099, 0.1672)
			mi.rotation_degrees = Vector3(0.0, 15.0, 0.0)
			_sparkle_l = mi
		else:
			mi.position = Vector3(-0.039, 0.100, 0.1676)
			mi.rotation_degrees = Vector3(0.0, -12.0, 0.0)
			_sparkle_r = mi
		_head_attach.add_child(mi)

	# 3. Soft rosy cheek blush patches (warmly blooms on wink/kiss/celebrate/gasp/tap!)
	var blush_mesh := QuadMesh.new()
	blush_mesh.size = Vector2(0.036, 0.022)
	for side: String in ["L", "R"]:
		var is_l: bool = (side == "L")
		var mi := MeshInstance3D.new()
		mi.mesh = blush_mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.albedo_texture = _get_blush_tex()
		mat.albedo_color = Color(1.0, 0.56, 0.64, 0.14)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if is_l:
			mi.position = Vector3(0.051, 0.069, 0.1595)
			mi.rotation_degrees = Vector3(4.0, 24.0, -6.0)
			_blush_l = mi
		else:
			mi.position = Vector3(-0.050, 0.070, 0.1600)
			mi.rotation_degrees = Vector3(4.0, -22.0, 6.0)
			_blush_r = mi
		_head_attach.add_child(mi)

	# 4. Dynamic expressive mouth overlay (hidden in neutral smile; blooms for gasp/celebrate/speaking!)
	_mouth_mesh = MeshInstance3D.new()
	var m_quad := QuadMesh.new()
	m_quad.size = Vector2(0.028, 0.022)
	var m_mat := StandardMaterial3D.new()
	m_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	m_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_mat.roughness = 0.45
	m_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m_mat.albedo_texture = _get_mouth_smile_tex()
	m_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	_mouth_mesh.mesh = m_quad
	_mouth_mesh.material_override = m_mat
	_mouth_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mouth_mesh.position = Vector3(0.0, 0.0368, 0.1805)
	_mouth_mesh.rotation_degrees = Vector3(4.0, 0.0, 0.0)
	_mouth_mesh.visible = false
	_head_attach.add_child(_mouth_mesh)


static var _star_flare_tex: ImageTexture = null
static var _eye_catch_tex: ImageTexture = null
static var _eyelid_blink_tex: ImageTexture = null
static var _eyelid_happy_tex: ImageTexture = null
static var _blush_tex: ImageTexture = null
static var _mouth_o_tex: ImageTexture = null
static var _mouth_smile_tex: ImageTexture = null


static func _get_star_flare_tex() -> ImageTexture:
	if _star_flare_tex != null:
		return _star_flare_tex
	var w := 128
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var ny := (float(y) / float(h - 1)) * 2.0 - 1.0
		for x in range(w):
			var nx := (float(x) / float(w - 1)) * 2.0 - 1.0
			# Horizontal sharp anime streak + subtle vertical diamond cross + soft bright core
			var h_beam := exp(-absf(ny) * 14.0) * pow(maxf(0.0, 1.0 - absf(nx)), 1.7)
			var v_beam := exp(-absf(nx) * 16.0) * pow(maxf(0.0, 1.0 - absf(ny)), 1.9) * 0.72
			var core := exp(-(nx * nx * 28.0 + ny * ny * 18.0))
			var a := clampf(h_beam + v_beam + core, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_star_flare_tex = ImageTexture.create_from_image(img)
	return _star_flare_tex


static func _get_eye_catchlight_tex() -> ImageTexture:
	if _eye_catch_tex != null:
		return _eye_catch_tex
	var w := 48
	var h := 48
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var ny := (float(y) / float(h - 1)) * 2.0 - 1.0
		for x in range(w):
			var nx := (float(x) / float(w - 1)) * 2.0 - 1.0
			# Crisp wet-cornea dual softbox catchlight (bright upper-left primary dot + tiny lower-right rim echo)
			var d1 := (nx + 0.16) * (nx + 0.16) + (ny + 0.18) * (ny + 0.18)
			var d2 := (nx - 0.34) * (nx - 0.34) + (ny - 0.32) * (ny - 0.32)
			var c1 := exp(-d1 * 11.5)
			var c2 := exp(-d2 * 26.0) * 0.42
			var a := clampf(c1 + c2, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.99, 0.96, a))
	_eye_catch_tex = ImageTexture.create_from_image(img)
	return _eye_catch_tex


static func _build_eyelid_tex(happy_arc: bool) -> ImageTexture:
	var w := 96
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	# Matched to hero_99 lit face tone with opaque inner cover + soft feathered rim + crisp anime lash arc
	var skin := Color("#f5d7cb")
	var lid_shade := Color("#e4bcb0")
	var lash := Color("#231114")
	for y in range(h):
		var ny := (float(y) / float(h - 1)) * 2.0 - 1.0 # -1 top .. +1 bottom
		for x in range(w):
			var nx := (float(x) / float(w - 1)) * 2.0 - 1.0 # -1 left .. +1 right
			# Wide opaque oval skin cover completely masks underlying open iris
			var d := sqrt((nx * nx) / 0.86 + (ny * ny) / 0.82)
			var skin_a := clampf(1.0 - smoothstep(0.76, 1.0, d), 0.0, 1.0)
			var col := skin.lerp(lid_shade, clampf((ny + 0.5) * 0.24, 0.0, 0.28))
			# Crisp curved closed-eye eyelash line
			var arc_y := (-0.04 + 0.44 * nx * nx) if happy_arc else (0.14 - 0.24 * nx * nx)
			var x_mask := clampf(1.0 - smoothstep(0.58, 0.82, absf(nx)), 0.0, 1.0)
			var thick := (0.115 if happy_arc else 0.10) * (0.58 + 0.42 * (1.0 - absf(nx)))
			var dist := absf(ny - arc_y)
			var lash_a := clampf(1.0 - smoothstep(thick * 0.52, thick * 1.22, dist), 0.0, 1.0) * x_mask
			# Delicate upper crease fold line
			var crease_y := arc_y - 0.26
			var crease_a := clampf(1.0 - smoothstep(0.015, 0.045, absf(ny - crease_y)), 0.0, 1.0) * x_mask * 0.30
			var out_c := col.lerp(lid_shade.darkened(0.28), crease_a).lerp(lash, lash_a)
			var out_a := maxf(skin_a, lash_a)
			img.set_pixel(x, y, Color(out_c.r, out_c.g, out_c.b, out_a))
	return ImageTexture.create_from_image(img)


static func _get_eyelid_blink_tex() -> ImageTexture:
	if _eyelid_blink_tex == null:
		_eyelid_blink_tex = _build_eyelid_tex(false)
	return _eyelid_blink_tex


static func _get_eyelid_happy_tex() -> ImageTexture:
	if _eyelid_happy_tex == null:
		_eyelid_happy_tex = _build_eyelid_tex(true)
	return _eyelid_happy_tex


static func _get_blush_tex() -> ImageTexture:
	if _blush_tex != null:
		return _blush_tex
	var w := 96
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var ny := (float(y) / float(h - 1)) * 2.0 - 1.0
		for x in range(w):
			var nx := (float(x) / float(w - 1)) * 2.0 - 1.0
			var r2 := nx * nx + ny * ny
			var glow := exp(-r2 * 2.6)
			# Subtle anime blush hatch lines near the core
			var hatch := 0.0
			if r2 < 0.45:
				var stripe := sin((nx * 14.0 + ny * 5.0) * PI)
				hatch = smoothstep(0.65, 0.95, stripe) * 0.26 * (1.0 - r2 / 0.45)
			var a := clampf(glow * 0.85 + hatch, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.42, 0.52, a))
	_blush_tex = ImageTexture.create_from_image(img)
	return _blush_tex


static func _get_mouth_o_tex() -> ImageTexture:
	if _mouth_o_tex != null:
		return _mouth_o_tex
	var w := 64
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var skin := Color("#f5d7cb")
	var lip := Color("#d86476")
	var inner := Color("#541320")
	var tongue := Color("#c64a5d")
	for y in range(h):
		var ny := (float(y) / float(h - 1)) * 2.0 - 1.0
		for x in range(w):
			var nx := (float(x) / float(w - 1)) * 2.0 - 1.0
			var d_skin := sqrt((nx * nx) / 0.85 + (ny * ny) / 0.62)
			var d_lip := sqrt((nx * nx) / 0.34 + (ny * ny) / 0.44)
			var d_in := sqrt((nx * nx) / 0.21 + (ny * ny) / 0.30)
			if d_skin > 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var skin_a := clampf(1.0 - smoothstep(0.55, 1.0, d_skin), 0.0, 1.0)
			var lip_a := clampf(1.0 - smoothstep(0.68, 1.0, d_lip), 0.0, 1.0)
			var in_a := clampf(1.0 - smoothstep(0.72, 1.0, d_in), 0.0, 1.0)
			var c := skin.lerp(lip, lip_a).lerp(inner.lerp(tongue, smoothstep(0.05, 0.55, ny)), in_a)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, maxf(skin_a, maxf(lip_a, in_a))))
	_mouth_o_tex = ImageTexture.create_from_image(img)
	return _mouth_o_tex


static func _get_mouth_smile_tex() -> ImageTexture:
	if _mouth_smile_tex != null:
		return _mouth_smile_tex
	var w := 80
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var skin := Color("#f5d7cb")
	var lip := Color("#d86274")
	var inner := Color("#661626")
	var tongue := Color("#d65a6e")
	var teeth := Color("#fff8f6")
	for y in range(h):
		var ny := (float(y) / float(h - 1)) * 2.0 - 1.0
		for x in range(w):
			var nx := (float(x) / float(w - 1)) * 2.0 - 1.0
			var d_skin := sqrt((nx * nx) / 0.90 + (ny * ny) / 0.68)
			var skin_a := clampf(1.0 - smoothstep(0.58, 1.0, d_skin), 0.0, 1.0)
			# D-shaped open cheerful anime smile: gently curved upper lip, deeper lower arc
			var top_y := -0.22 + 0.14 * nx * nx
			var bot_y := 0.46 - 0.52 * nx * nx
			var in_x := absf(nx) < 0.66
			var inside := in_x and ny >= top_y and ny <= bot_y
			var d_edge := minf(absf(ny - top_y), absf(ny - bot_y))
			if inside:
				var c := inner
				if ny < top_y + 0.17:
					c = teeth
				elif ny > bot_y - 0.24:
					c = tongue
				c = lip.lerp(c, smoothstep(0.0, 0.12, d_edge))
				img.set_pixel(x, y, Color(c.r, c.g, c.b, 0.98))
			elif skin_a > 0.01:
				var dy := (top_y - ny) if ny < top_y else (ny - bot_y)
				var halo := clampf(1.0 - smoothstep(0.0, 0.14, dy), 0.0, 1.0) * clampf(1.0 - smoothstep(0.52, 0.72, absf(nx)), 0.0, 1.0)
				var c := skin.lerp(lip, halo * 0.62)
				img.set_pixel(x, y, Color(c.r, c.g, c.b, maxf(skin_a, halo * 0.55)))
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	_mouth_smile_tex = ImageTexture.create_from_image(img)
	return _mouth_smile_tex


func set_gaze_target(yaw_deg: float, pitch_deg: float = 0.0) -> void:
	_gaze_target_yaw = clampf(yaw_deg, -18.0, 18.0)
	_gaze_target_pitch = clampf(pitch_deg, -10.0, 10.0)


func set_face_mode(mode: String, duration: float = 1.6) -> void:
	_face_mode = mode
	_face_mode_timer = 0.0
	_face_mode_duration = maxf(0.3, duration)


func _trigger_emote_vfx(emote_kind: String, col: Color, duration: float) -> void:
	_emote_kind = emote_kind
	_emote_color = col
	_emote_duration = maxf(0.4, duration)
	_emote_timer = 0.0
	if _emote_lbl:
		match emote_kind:
			"spark": _emote_lbl.text = "◆"
			"star":  _emote_lbl.text = "★"
			"crown": _emote_lbl.text = "王"
			"music": _emote_lbl.text = "♪"
			"heart": _emote_lbl.text = "♥"
			"anger": _emote_lbl.text = "怒"
			"bang":  _emote_lbl.text = "!!"
			"think": _emote_lbl.text = "…?"
			"drop":  _emote_lbl.text = "汗"
			"eye_flash": _emote_lbl.text = "◆"
			_: _emote_lbl.text = ""
		_emote_lbl.modulate = col
		_emote_lbl.visible = not _emote_lbl.text.is_empty()
	if _eye_glint and _eye_glint.material_override is StandardMaterial3D:
		(_eye_glint.material_override as StandardMaterial3D).albedo_color = col.lightened(0.25)


func _update_head_vfx(delta: float) -> void:
	_update_face_expressions(delta)
	if _emote_duration <= 0.0:
		return
	_emote_timer += delta
	if _emote_timer >= _emote_duration:
		_emote_duration = 0.0
		if _emote_lbl:
			_emote_lbl.visible = false
		if _eye_glint:
			_eye_glint.visible = false
		return

	var u := _emote_timer / _emote_duration
	var pop_in := clampf(u / 0.16, 0.0, 1.0)
	var fade_out := 1.0 - clampf((u - 0.72) / 0.28, 0.0, 1.0)
	var alpha := pop_in * fade_out

	if _emote_lbl and _emote_lbl.visible:
		var spring := 1.0 + sin(pop_in * PI) * 0.28
		_emote_lbl.scale = Vector3.ONE * (0.65 + 0.45 * pop_in) * spring
		var bob := sin(_emote_timer * 7.0) * 0.012
		var shake := sin(_emote_timer * 34.0) * 0.009 if (_emote_kind == "anger" or _emote_kind == "bang") else 0.0
		var bx := 0.142 if dealer_table_mode else 0.19
		var by := 0.152 if dealer_table_mode else 0.16
		_emote_lbl.position = Vector3(bx + shake, by + bob + u * 0.022, 0.05)
		_emote_lbl.modulate = Color(_emote_color.r, _emote_color.g, _emote_color.b, alpha)
		_emote_lbl.outline_modulate = Color(0.07, 0.02, 0.04, alpha)

	if _eye_glint:
		if _emote_kind in ["eye_flash", "spark", "star", "crown", "heart"]:
			var strong_flash := _emote_kind in ["eye_flash", "star", "crown"]
			var peak_t := 0.26 if strong_flash else 0.24
			var ef := clampf(1.0 - absf(u - peak_t) / 0.18, 0.0, 1.0)
			_eye_glint.visible = ef > 0.03
			if _eye_glint.visible:
				var w_sc := 0.3 + ef * (1.25 if strong_flash else 0.65)
				_eye_glint.scale = Vector3(w_sc, 0.42 + ef * 0.8, 1.0)
				if _eye_glint.material_override is StandardMaterial3D:
					var gm := _eye_glint.material_override as StandardMaterial3D
					gm.albedo_color = Color(_emote_color.r, _emote_color.g, _emote_color.b, ef * 0.88)
		else:
			_eye_glint.visible = false


func _update_face_expressions(delta: float) -> void:
	if _lid_l == null or _lid_r == null:
		return

	# Face mode decay timer
	var face_k := 0.0
	if _face_mode_duration > 0.0:
		_face_mode_timer += delta
		if _face_mode_timer >= _face_mode_duration:
			_face_mode_duration = 0.0
			_face_mode = "normal"
		else:
			var fu := _face_mode_timer / _face_mode_duration
			var fin := clampf(fu / 0.18, 0.0, 1.0)
			var fout := 1.0 - clampf((fu - 0.74) / 0.26, 0.0, 1.0)
			face_k = fin * fout

	# Natural autonomous blinking (including occasional realistic double-blinks!)
	var blink_val := 0.0
	if _blink_phase >= 0.0:
		_blink_phase += delta
		var dur := 0.165
		if _blink_phase >= dur:
			_blink_phase = -1.0
			if _double_blink_pending:
				_double_blink_pending = false
				_blink_timer = 0.11
			else:
				_blink_timer = randf_range(2.2, 4.6)
		else:
			var bu := _blink_phase / dur
			# Fast close (0..0.35), tiny hold (0.35..0.48), smooth open (0.48..1.0)
			if bu < 0.35:
				blink_val = smoothstep(0.0, 0.35, bu)
			elif bu < 0.48:
				blink_val = 1.0
			else:
				blink_val = 1.0 - smoothstep(0.48, 1.0, bu)
	else:
		_blink_timer -= delta
		if _blink_timer <= 0.0:
			_blink_phase = 0.0
			_double_blink_pending = (randf() < 0.22)

	# Compute per-eye closure & lid style (normal blink vs happy/wink curved smile eye)
	var shut_l := blink_val
	var shut_r := blink_val
	var happy_l := false
	var happy_r := false

	if _face_mode == "wink" or _face_mode == "kiss":
		# Right eye closes into a playful wink crescent; left eye stays bright & sparkling!
		shut_r = maxf(shut_r, face_k)
		happy_r = face_k > 0.12
		if face_k > 0.2:
			shut_l = 0.0
	elif _face_mode == "smile" and face_k > 0.22:
		# Warm joyous crescent eyes at the peak of celebration / happy laugh
		var smile_eye := clampf((face_k - 0.22) / 0.55, 0.0, 1.0) * 0.95
		shut_l = maxf(shut_l, smile_eye)
		shut_r = maxf(shut_r, smile_eye)
		happy_l = true
		happy_r = true
	elif _face_mode == "gasp" and face_k > 0.1:
		# Wide-eyed shock: suppress blinking during peak gasp
		shut_l = 0.0
		shut_r = 0.0

	_apply_lid_mesh(_lid_l, shut_l, happy_l)
	_apply_lid_mesh(_lid_r, shut_r, happy_r)

	# Living emerald eye sparkle (dims cleanly when eyelid closes, brightens on excited/wink/smile)
	var sp_boost := 1.0
	if _face_mode in ["wink", "kiss", "smile", "blush", "gasp"]:
		sp_boost = 1.0 + face_k * 0.9
	var sp_pulse := 0.22 + 0.16 * (0.5 + 0.5 * sin(_time * 2.6))
	if _sparkle_l:
		var a_l := sp_pulse * sp_boost * clampf(1.0 - shut_l * 1.4, 0.0, 1.0)
		_sparkle_l.visible = a_l > 0.03
		if _sparkle_l.visible:
			(_sparkle_l.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.98, 0.86, a_l)
			_sparkle_l.scale = Vector3.ONE * (0.85 + 0.3 * sin(_time * 3.1))
	if _sparkle_r:
		var a_r := sp_pulse * sp_boost * clampf(1.0 - shut_r * 1.4, 0.0, 1.0)
		_sparkle_r.visible = a_r > 0.03
		if _sparkle_r.visible:
			(_sparkle_r.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.98, 0.86, a_r)
			_sparkle_r.scale = Vector3.ONE * (0.85 + 0.3 * cos(_time * 2.9))

	# Dynamic rosy cheek blush
	var target_blush := 0.14
	match _face_mode:
		"wink", "blush":
			target_blush = lerpf(0.14, 0.52, face_k)
		"kiss":
			target_blush = lerpf(0.14, 0.64, face_k)
		"smile":
			target_blush = lerpf(0.14, 0.42, face_k)
		"gasp":
			target_blush = lerpf(0.14, 0.38, face_k)
		"pity":
			target_blush = lerpf(0.14, 0.24, face_k)
	_blush_level = lerpf(_blush_level, target_blush, minf(1.0, delta * 7.0))
	for bm in [_blush_l, _blush_r]:
		if bm and bm.material_override is StandardMaterial3D:
			(bm.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.50, 0.60, _blush_level)

	# Dynamic mouth expression (gasp "O", joyful open smile, or live voice lip-sync!)
	if _mouth_mesh and _mouth_mesh.material_override is StandardMaterial3D:
		var m_mat := _mouth_mesh.material_override as StandardMaterial3D
		var speaking := AudioManager.is_char_speaking(character_id)
		if speaking:
			_speak_phase += delta * 15.5
		if _face_mode == "gasp" and face_k > 0.08:
			m_mat.albedo_texture = _get_mouth_o_tex()
			m_mat.albedo_color = Color(1.0, 1.0, 1.0, clampf(face_k * 1.1, 0.0, 0.96))
			_mouth_mesh.scale = Vector3(0.88 + 0.24 * face_k, 0.78 + 0.45 * face_k, 1.0)
			_mouth_mesh.visible = true
		elif speaking:
			var syl := 0.35 + 0.65 * absf(sin(_speak_phase) * cos(_speak_phase * 0.43 + 0.7))
			m_mat.albedo_texture = _get_mouth_smile_tex()
			m_mat.albedo_color = Color(1.0, 1.0, 1.0, clampf(0.35 + syl * 0.60, 0.0, 0.92))
			_mouth_mesh.scale = Vector3(0.82 + 0.22 * syl, 0.45 + 0.65 * syl, 1.0)
			_mouth_mesh.visible = true
		elif (_face_mode == "smile" or _face_mode == "kiss") and face_k > 0.18:
			var sm_k := clampf((face_k - 0.18) / 0.6, 0.0, 1.0)
			m_mat.albedo_texture = _get_mouth_o_tex() if _face_mode == "kiss" else _get_mouth_smile_tex()
			m_mat.albedo_color = Color(1.0, 1.0, 1.0, sm_k * 0.88)
			_mouth_mesh.scale = Vector3(0.68, 0.68, 1.0) if _face_mode == "kiss" else Vector3(0.92 + 0.14 * sm_k, 0.65 + 0.32 * sm_k, 1.0)
			_mouth_mesh.visible = true
		else:
			_mouth_mesh.visible = false


func _apply_lid_mesh(mi: MeshInstance3D, shut: float, happy: bool) -> void:
	if shut <= 0.06:
		mi.visible = false
		return
	mi.visible = true
	var mat := mi.material_override as StandardMaterial3D
	mat.albedo_texture = _get_eyelid_happy_tex() if happy else _get_eyelid_blink_tex()
	# Snap cleanly to full opacity once mostly shut so the green iris underneath never ghosts through
	var alpha := clampf(smoothstep(0.06, 0.42, shut), 0.0, 1.0)
	mat.albedo_color = Color(1.0, 1.0, 1.0, alpha)
	mi.scale = Vector3(1.0, clampf(0.45 + shut * 0.60, 0.45, 1.05), 1.0)


func _index_rig(node: Node) -> void:
	if node is Skeleton3D and _skeleton == null:
		_skeleton = node as Skeleton3D
		for i in range(_skeleton.get_bone_count()):
			var bname: String = _skeleton.get_bone_name(i)
			_bone_indices[bname] = i
			_bone_rest_quats[bname] = _skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
		_is_humanoid_hero = (
			_bone_indices.has("Hips")
			and _bone_indices.has("LeftUpperArm")
			and _bone_indices.has("RightUpperArm")
		)
	elif node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if _face_mesh == null and mi.get_blend_shape_count() > 0:
			_face_mesh = mi
			for bi in range(mi.get_blend_shape_count()):
				var bs_name := String(mi.mesh.get_blend_shape_name(bi))
				_bs_indices[bs_name] = bi
	elif node is Node3D:
		var n := node.name
		if n.begins_with("joint_"):
			_joints[n.trim_prefix("joint_")] = node
	for c in node.get_children():
		_index_rig(c)


func _enhance_materials(node: Node, _fighter: Dictionary, enable_outline: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var mesh := mi.mesh
		var mname := String(mi.name)
		var is_pbr_mesh := mname == "HeroPBRMesh"
		if is_pbr_mesh:
			_is_pbr_hero = true
		var is_face_mesh := mname.begins_with("Head") and not mname.contains("_")
		var is_lash := mname.contains("Lash")
		var is_body := mname == "BodyBase"
		var is_tiny_acc := (
			is_lash or mname.contains("Button") or mname.contains("Gold") or mname.contains("Ruby")
			or mname.contains("Diamond") or mname.contains("Cigar") or mname.contains("Tiara")
			or mname.contains("Pin") or mname.contains("Orb") or mname.contains("Scar")
			or mname.contains("Ear") or mname.contains("Card") or mname.contains("Belt")
			or mname.contains("Choker") or mname.contains("Bow") or mname.contains("Rose")
			or mname.contains("Fan") or mname.contains("Rim") or mname.contains("Katana")
			or mname.contains("Slide") or mname.contains("Grip") or mname.contains("Chain")
			or mname.contains("Clip") or mname.contains("Keyhole") or mname.contains("Pocket")
			or mname.contains("Hoop") or mname.contains("Stud") or mname.contains("Cuff")
		)
		if mesh:
			var outline := _get_outline_mat() if (enable_outline and not is_pbr_mesh and not is_face_mesh and not is_body and not is_tiny_acc) else null
			for s in range(mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				var dup: StandardMaterial3D
				if mat is StandardMaterial3D:
					dup = mat.duplicate() as StandardMaterial3D
				else:
					dup = StandardMaterial3D.new()
					dup.albedo_color = Color("#1c1418")

				dup.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
				dup.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
				dup.cull_mode = BaseMaterial3D.CULL_BACK if (is_pbr_mesh or is_face_mesh or is_body) else BaseMaterial3D.CULL_DISABLED
				dup.rim_enabled = not is_lash
				dup.rim = 0.16 if is_pbr_mesh else (0.08 if is_face_mesh else (0.18 if is_body else 0.28))
				dup.rim_tint = 0.42 if is_pbr_mesh else 0.35

				if is_pbr_mesh:
					# High-craft multi-view PBR hero: preserve full 2K Albedo + Metallic/Roughness + Normal maps + 16x Anisotropic filtering
					# + subtle warm studio wrap backlight for rich skin & silk glow without over-brightening pale faces!
					dup.albedo_color = Color.WHITE
					dup.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					dup.backlight_enabled = true
					dup.backlight = Color(0.08, 0.045, 0.04)
					if dup.roughness_texture != null:
						dup.roughness = 1.0
					if dup.metallic_texture != null:
						dup.metallic = 1.0
					if dup.normal_texture != null:
						dup.normal_enabled = true
						dup.normal_scale = 0.85
					dup.next_pass = null
				elif is_face_mesh:
					# Pure 2048x2048 anime face albedo + preserved 1024x1024 wet-eye/glossy-lip roughness & normal maps!
					dup.albedo_color = Color.WHITE
					dup.metallic = 0.0
					if dup.roughness_texture != null:
						dup.roughness = 1.0
					else:
						dup.roughness = 0.68
					if dup.normal_texture != null:
						dup.normal_enabled = true
						dup.normal_scale = 0.55
					dup.next_pass = null
				elif is_lash:
					# Razor-sharp matte 3D floating anime eyelashes
					dup.albedo_color = Color("#0a050a")
					dup.roughness = 0.86
					dup.metallic = 0.0
					dup.next_pass = null
				elif is_body and dup.albedo_texture != null:
					# Pure 1024x1024 sculpted skin / Irezumi tattoo / sheer lace-top stockings texture!
					dup.albedo_color = Color.WHITE
					dup.roughness = 0.66
					dup.metallic = 0.0
					dup.next_pass = null
				elif dup.metallic > 0.45:
					# Preserve gleaming Macau gold & brushed metal accents!
					dup.roughness = clampf(dup.roughness, 0.16, 0.32)
					dup.metallic = clampf(dup.metallic, 0.65, 0.95)
					dup.next_pass = null
				elif dup.albedo_texture != null:
					# Woven pinstripe / brocade / velvet / pleated fabric & anisotropic hair textures!
					dup.albedo_color = Color.WHITE
					dup.roughness = clampf(dup.roughness, 0.44, 0.72)
					dup.metallic = 0.0
					dup.next_pass = outline
				else:
					# Matte skin, silky hair, tailored solid garments
					dup.roughness = clampf(dup.roughness, 0.42, 0.72)
					dup.metallic = clampf(dup.metallic, 0.0, 0.15)
					dup.next_pass = outline

				mi.set_surface_override_material(s, dup)
	for c in node.get_children():
		_enhance_materials(c, _fighter, enable_outline)


func cycle_idle_stance() -> String:
	var stances := HeroChoreography.get_idle_stances(character_id)
	if stances.is_empty():
		return ""
	_stance_idx = (_stance_idx + 1) % stances.size()
	if _is_humanoid_hero and _anim_tree != null and not _humanoid_idle_clips.is_empty():
		var slot := posmod(_stance_idx, _humanoid_idle_clips.size())
		_anim_tree.set("parameters/ActionOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
		_anim_tree.set("parameters/IdleTransition/transition_request", "idle_%d" % slot)
		_fan_vis_target = 0.0 if (character_id == 2 and slot == 2) else 1.0
		_fan_open_target = 1.0
		_hum_action_dur = 0.0
		_hum_action_timer = 0.0
		return str(stances[_stance_idx]["name"])
	_prev_stance_bones = _get_active_idle_bones()
	_stance_blend = 0.0
	_choreo_keys.clear()
	_choreo_duration = 0.0
	_action_pose = ""
	return str(stances[_stance_idx]["name"])


func get_current_stance_name() -> String:
	var stances := HeroChoreography.get_idle_stances(character_id)
	if stances.is_empty():
		return ""
	return str(stances[posmod(_stance_idx, stances.size())]["name"])


func play_expression(emotion: String = "", variant: int = -1, duration: float = 1.75) -> Dictionary:
	var em := emotion
	var v := variant
	if em.is_empty():
		# Cycle cleanly across all 6 emotions x 3 variants = 18 unique expressions!
		var em_idx := (_expr_cursor / 3) % HeroChoreography.EMOTION_LIST.size()
		em = HeroChoreography.EMOTION_LIST[em_idx]
		v = _expr_cursor % 3
		_expr_cursor = (_expr_cursor + 1) % (HeroChoreography.EMOTION_LIST.size() * 3)
	elif v < 0:
		v = _expr_cursor % 3
		_expr_cursor += 1

	var is_f: bool = character_id in [2, 3, 4, 5, 6, 99]
	var data := HeroChoreography.get_expression_variant(em, v, is_f)
	if _is_humanoid_hero and _anim_tree != null:
		var v_idx := posmod(v, 3)
		var clip := "expr_%s_%d" % [em, v_idx]
		if not _humanoid_avail_clips.has(clip):
			clip = "expr_" + em
		if not _humanoid_avail_clips.has(clip):
			clip = "expr_smug_0" if _humanoid_avail_clips.has("expr_smug_0") else "expr_smug"
		_fire_humanoid_oneshot(clip, maxf(0.8, duration), em in ["angry", "shock", "smug"])
		if em in ["angry", "shock"]:
			_trigger_spring_gust(0.95)
		elif em in ["smug", "happy"]:
			_trigger_spring_gust(0.55)
		# Per-clip logical prop summon/stow: cleanly stow on free-hand Mixamo acts
		# (Blow_A_Kiss, Laughing, Standing_Clap, Shock x3, Lose x3) so hands never clip!
		var free_hand_clips := [
			"expr_smug_0", "expr_happy_0", "expr_happy_1",
			"expr_shock_0", "expr_shock_1", "expr_shock_2", "expr_shock",
			"expr_lose_0", "expr_lose_1", "expr_lose_2", "expr_lose",
		]
		# Keep prop visible during Thinking for Cigar (Hero 0), Pen (Hero 6) & Pocket Watch (Hero 7)!
		if character_id not in [0, 6, 7]:
			free_hand_clips.append("expr_think_0")
		# Hero 1 Katana & Hero 3 Dual Revolvers look awesome on smug_0/angry/happy_2 too; stow only on clap/shock/lose
		if character_id in [1, 3]:
			free_hand_clips.erase("expr_smug_0")
		_fan_vis_target = 0.0 if (clip in free_hand_clips) else 1.0
		_fan_open_target = 1.04 if em in ["smug", "happy", "angry"] else 0.88
		_trigger_emote_vfx(str(data["emote"]), data["color"], maxf(0.8, duration) * 0.92)
		# Direction A: Emotion-reactive Action Camera + Dynamic Mood Lighting cue!
		var is_fierce := em in ["angry", "shock"]
		_trigger_cinematic_cue(
			data["color"],
			maxf(0.8, duration),
			-2.8 if is_fierce else (-2.0 if em in ["smug", "happy"] else -1.3),
			0.035 if em in ["smug", "angry"] else -0.025,
			0.020 if is_fierce else 0.012,
			0.0075 if is_fierce else 0.0,
			1.15 if is_fierce else 0.65,
			0.08 if em in ["happy", "smug"] else 0.04
		)
	elif _is_pbr_hero:
		_choreo_keys = data["keys"]
		_choreo_duration = maxf(0.6, duration)
		_choreo_timer = 0.0
		_action_pose = ""
		_trigger_emote_vfx(str(data["emote"]), data["color"], _choreo_duration * 0.92)
	else:
		play_action("wink" if em == "smug" else ("gasp" if em == "shock" else "celebrate"), duration)

	return {
		"emotion": em,
		"emotion_label": str(HeroChoreography.EMOTION_LABELS.get(em, em)),
		"variant": posmod(v, 3),
		"label": str(data["label"]),
		"voice": str(data["voice"]),
	}


func play_ultimate(variant: int = -1, duration: float = 2.25) -> Dictionary:
	var v := variant
	if v < 0:
		v = _ult_cursor % 3
		_ult_cursor = (_ult_cursor + 1) % 3

	var data := HeroChoreography.get_ultimate_variant(character_id, v)
	if _is_humanoid_hero and _anim_tree != null and not _humanoid_ult_clips.is_empty():
		var uclip: String = _humanoid_ult_clips[posmod(v, _humanoid_ult_clips.size())]
		_fire_humanoid_oneshot(uclip, maxf(1.2, duration), true)
		_trigger_spring_gust(1.85)
		_fan_vis_target = 0.0 if (uclip == "ult_spider_lily") else 1.0
		_fan_open_target = 1.08
		_trigger_emote_vfx(str(data["emote"]), data["color"], maxf(1.2, duration) * 0.95)
		# Direction A: Dramatic Ultimate Action Camera push-in + impact shake + spotlight surge!
		_trigger_cinematic_cue(
			data["color"],
			maxf(1.3, duration),
			-4.6,
			-0.045 if (posmod(v, 2) == 0) else 0.045,
			0.038,
			0.012,
			1.65,
			0.14
		)
	elif _is_pbr_hero:
		_choreo_keys = data["keys"]
		_choreo_duration = maxf(0.8, duration)
		_choreo_timer = 0.0
		_action_pose = ""
		_trigger_emote_vfx(str(data["emote"]), data["color"], _choreo_duration * 0.95)
	else:
		_action_pose = "allin"
		_action_duration = maxf(0.5, duration)
		_action_timer = 0.0

	return {
		"variant": posmod(v, 3),
		"label": str(data["label"]),
		"voice": str(data["voice"]),
	}


func play_dealer_action(action_name: String, duration: float = -1.0, variant: int = -1) -> Dictionary:
	var v := variant
	if v < 0:
		v = _dealer_action_variant
		_dealer_action_variant += 1
	var data := HeroChoreography.get_dealer_action(action_name, v)
	var dur := duration if duration > 0.2 else float(data.get("duration", 1.5))
	if _is_humanoid_hero and _anim_tree != null:
		var clip := "dealer_" + action_name
		if not _humanoid_avail_clips.has(clip):
			match action_name:
				"gasp": clip = "expr_shock_0"
				"celebrate": clip = "expr_happy_0"
				"wink": clip = "expr_smug_1"
				"kiss": clip = "expr_smug_0"
				"pity": clip = "expr_lose_1"
				_: clip = "dealer_deal" if _humanoid_avail_clips.has("dealer_deal") else "expr_happy_0"
		_fire_humanoid_oneshot(clip, maxf(0.8, dur))
		var dealer_free_hand := ["dealer_gasp", "dealer_celebrate", "dealer_pity", "dealer_kiss", "expr_shock_0", "expr_happy_0", "expr_lose_1", "expr_smug_0"]
		_fan_vis_target = 0.0 if (clip in dealer_free_hand) else 1.0
		var em := str(data.get("emote", ""))
		if not em.is_empty():
			_trigger_emote_vfx(em, data["color"], maxf(0.8, dur) * 0.92)
		_trigger_cinematic_cue(data["color"], maxf(0.8, dur), -1.4, 0.0, 0.0, 0.0, 0.55, 0.05)
		_fidget_cooldown = randf_range(3.2, 5.4) if dealer_table_mode else randf_range(7.0, 11.0)
	elif _is_pbr_hero:
		_choreo_keys = data["keys"]
		_choreo_duration = maxf(0.55, dur)
		_choreo_timer = 0.0
		_choreo_rhythm = str(data.get("rhythm", ""))
		_action_pose = ""
		var face := str(data.get("face", "normal"))
		if face != "normal":
			set_face_mode(face, _choreo_duration * 0.95)
		var em := str(data.get("emote", ""))
		if not em.is_empty():
			_trigger_emote_vfx(em, data["color"], _choreo_duration * 0.92)
		_fidget_cooldown = randf_range(3.2, 5.4) if dealer_table_mode else randf_range(7.0, 11.0)
	else:
		_action_pose = action_name
		_action_duration = maxf(0.4, dur)
		_action_timer = 0.0
	return data


func _next_dealer_fidget_idx() -> int:
	if _dealer_fidget_bag.is_empty():
		for i in range(HeroChoreography.DEALER_FIDGET_COUNT):
			_dealer_fidget_bag.append(i)
		_dealer_fidget_bag.shuffle()
	return int(_dealer_fidget_bag.pop_back())


func play_action(pose_name: String, duration: float = 1.2) -> void:
	if pose_name.is_empty():
		return
	if _is_pbr_hero:
		if character_id == 99 or pose_name in [
			"deal", "shuffle", "reveal", "announce", "kiss", "beckon", "nod", "excited", "pity", "hurry"
		]:
			if character_id == 99 and pose_name in ["lose", "bust", "consolation"]:
				play_dealer_action("pity", duration)
				return
			if pose_name in [
				"deal", "shuffle", "reveal", "announce", "gasp", "celebrate",
				"wink", "kiss", "beckon", "nod", "excited", "pity", "hurry"
			]:
				play_dealer_action(pose_name, duration)
				return
		match pose_name:
			"allin":
				play_ultimate(-1, maxf(1.5, duration))
				return
			"win":
				play_ultimate(0, maxf(1.6, duration))
				return
			"win2":
				play_ultimate(1, maxf(1.8, duration))
				return
			"win3", "win4":
				play_ultimate(2, maxf(2.0, duration))
				return
			"celebrate":
				play_expression("happy", -1, maxf(1.5, duration))
				return
			"reveal", "announce":
				play_expression("happy", 2, maxf(1.4, duration))
				return
			"deal":
				play_expression("smug", 1, maxf(1.1, duration))
				return
			"gasp":
				play_expression("shock", -1, maxf(1.4, duration))
				return
			"wink", "point":
				play_expression("smug", -1, maxf(1.4, duration))
				return
			"think":
				play_expression("think", -1, maxf(1.5, duration))
				return
			"lose", "bust", "consolation":
				play_expression("lose", -1, maxf(1.6, duration))
				return
			"angry", "bigraise":
				play_expression("angry", -1, maxf(1.5, duration))
				return
	_action_pose = pose_name
	_action_duration = maxf(0.4, duration)
	_action_timer = 0.0


func set_base_pose(pose_name: String) -> void:
	if not pose_name.is_empty():
		_current_pose = pose_name


func _get_active_idle_stance() -> Dictionary:
	var stances := HeroChoreography.get_idle_stances(character_id)
	if stances.is_empty():
		return {"name": "", "breath_spd": 1.6, "sway_amp": 1.0, "twist_amp": 1.6, "bones": {}}
	return stances[posmod(_stance_idx, stances.size())]


func _get_active_idle_bones() -> Dictionary:
	var st := _get_active_idle_stance()
	var target: Dictionary = st.get("bones", {})
	if _stance_blend >= 0.999 or _prev_stance_bones.is_empty():
		return target
	var s := _stance_blend * _stance_blend * (3.0 - 2.0 * _stance_blend)
	var out: Dictionary = {}
	for bname in _bone_indices.keys():
		var va: Vector3 = _prev_stance_bones.get(bname, Vector3.ZERO)
		var vb: Vector3 = target.get(bname, Vector3.ZERO)
		out[bname] = va.lerp(vb, s)
	return out


func _eval_choreo_bones(idle_bones: Dictionary, u: float) -> Dictionary:
	if _choreo_keys.is_empty():
		return idle_bones
	var k_prev: Dictionary = _choreo_keys[0]
	var k_next: Dictionary = _choreo_keys[_choreo_keys.size() - 1]
	for i in range(_choreo_keys.size() - 1):
		var a: Dictionary = _choreo_keys[i]
		var b: Dictionary = _choreo_keys[i + 1]
		if u >= float(a["t"]) and u <= float(b["t"]):
			k_prev = a
			k_next = b
			break
	var t0 := float(k_prev["t"])
	var t1 := float(k_next["t"])
	var local_t := clampf((u - t0) / maxf(0.001, t1 - t0), 0.0, 1.0)
	# Smooth cosine-Hermite easing between choreographed beats
	var s := local_t * local_t * (3.0 - 2.0 * local_t)
	var ba: Dictionary = k_prev.get("bones", {})
	var bb: Dictionary = k_next.get("bones", {})
	var out: Dictionary = {}
	for bname in _bone_indices.keys():
		var fallback: Vector3 = idle_bones.get(bname, Vector3.ZERO)
		var va: Vector3 = ba.get(bname, fallback)
		var vb: Vector3 = bb.get(bname, fallback)
		out[bname] = va.lerp(vb, s)
	return out


func _process(delta: float) -> void:
	if _model_root == null:
		return
	_time += delta
	if _stance_blend < 1.0:
		var blend_spd := 0.85 if dealer_table_mode else 2.4
		_stance_blend = minf(1.0, _stance_blend + delta * blend_spd)
	# Smooth damped gaze tracking toward current acting seat / board / player
	var gaze_k := minf(1.0, delta * 4.2)
	_gaze_yaw = lerpf(_gaze_yaw, _gaze_target_yaw, gaze_k)
	_gaze_pitch = lerpf(_gaze_pitch, _gaze_target_pitch, gaze_k)
	_update_head_vfx(delta)

	if _is_humanoid_hero:
		_update_humanoid_live_layer(delta)
		return

	if _is_pbr_hero:
		if _choreo_duration > 0.0:
			_choreo_timer += delta
			if _choreo_timer >= _choreo_duration:
				_choreo_duration = 0.0
				_choreo_keys.clear()
				_choreo_rhythm = ""
				_fidget_cooldown = randf_range(3.0, 5.2) if dealer_table_mode else randf_range(7.0, 11.0)
		elif enable_auto_fidget:
			if dealer_table_mode:
				# Periodic graceful weight/stance shifts so the dealer never feels statue-like
				_stance_shift_cooldown -= delta
				if _stance_shift_cooldown <= 0.0:
					_stance_shift_cooldown = randf_range(10.5, 16.0)
					var stances := HeroChoreography.get_idle_stances(character_id)
					if stances.size() > 1:
						_prev_stance_bones = _get_active_idle_bones()
						_stance_idx = (_stance_idx + 1 + (randi() % (stances.size() - 1))) % stances.size()
						_stance_blend = 0.0
			_fidget_cooldown -= delta
			if _fidget_cooldown <= 0.0:
				if dealer_table_mode and character_id == 99:
					_fidget_cooldown = randf_range(3.4, 5.8)
					var f_idx := _next_dealer_fidget_idx()
					var fdata := HeroChoreography.get_dealer_fidget(f_idx)
					_choreo_keys = fdata["keys"]
					_choreo_duration = float(fdata.get("duration", 2.2))
					_choreo_timer = 0.0
					_choreo_rhythm = str(fdata.get("rhythm", ""))
					var face := str(fdata.get("face", "normal"))
					if face != "normal":
						set_face_mode(face, _choreo_duration * 0.92)
					var em := str(fdata.get("emote", ""))
					if not em.is_empty():
						_trigger_emote_vfx(em, fdata["color"], _choreo_duration * 0.85)
				else:
					_fidget_cooldown = randf_range(8.5, 13.0)
					# Spontaneous subtle living micro-expression while standing in lobby/home!
					var pool := ["smug", "think", "happy"]
					var pick: String = pool[randi() % pool.size()]
					var data := HeroChoreography.get_expression_variant(pick, randi() % 3, character_id in [2, 3, 4, 5, 6, 99])
					_choreo_keys = data["keys"]
					_choreo_duration = 2.0
					_choreo_timer = 0.0
					_choreo_rhythm = ""
					_trigger_emote_vfx(str(data["emote"]), data["color"], 1.55)
		_apply_blended_pose("idle", "idle", 0.0)
		return

	var target := _current_pose
	var k := 0.0
	if not _action_pose.is_empty():
		_action_timer += delta
		if _action_timer >= _action_duration:
			_action_pose = ""
		else:
			target = _action_pose
			var enter_t := clampf(_action_timer / 0.24, 0.0, 1.0)
			var inv := 1.0 - enter_t
			var enter_k := 1.0 - inv * inv * inv + sin(enter_t * PI) * 0.08
			var exit_t := clampf((_action_timer - (_action_duration - 0.34)) / 0.34, 0.0, 1.0)
			var exit_k := 1.0 - (exit_t * exit_t * (3.0 - 2.0 * exit_t))
			k = clampf(enter_k * exit_k, 0.0, 1.08)

	_apply_blended_pose(_current_pose, target, k)


func _get_signature_idle_pose() -> Dictionary:
	# Clean, tear-free heroic contrapposto stances for high-craft PBR single-mesh A-Pose heroes
	# Note: head turn is split cleanly across neck (35%) + head (65%), and hips sway is counter-balanced on thighs!
	if _is_pbr_hero:
		match character_id:
			0:
				# 0 龙哥 — Commanding Godfather stance (relaxed broad posture, calm dominant chin)
				return {
					"hips": Vector3(0.0, 8.0, -1.2),
					"spine": Vector3(0.0, -2.5, 0.8),
					"chest": Vector3(-1.5, -4.0, 0.6),
					"neck": Vector3(-0.8, -2.0, -0.6),
					"head": Vector3(-1.2, -3.5, -1.0),
					"shoulderR": Vector3(-6.0, 3.0, -10.0),
					"elbowR": Vector3(-14.0, 0.0, -4.0),
					"handR": Vector3(4.0, 0.0, -4.0),
					"shoulderL": Vector3(3.0, -2.0, 11.0),
					"elbowL": Vector3(-10.0, 0.0, 4.0),
					"handL": Vector3(3.0, 0.0, 4.0),
					"thighL": Vector3(0.0, -4.0, 1.2),
					"thighR": Vector3(0.0, -4.0, 1.2),
				}
			1:
				# 1 刃 — Cool Ronin swordsman poised stance
				return {
					"hips": Vector3(1.5, -10.0, 1.2),
					"spine": Vector3(1.5, 3.0, -0.8),
					"chest": Vector3(2.0, 5.0, -0.8),
					"neck": Vector3(-1.0, 2.5, -0.8),
					"head": Vector3(-1.8, 4.5, -1.2),
					"shoulderL": Vector3(-6.0, -3.0, 10.0),
					"elbowL": Vector3(-14.0, 0.0, 4.0),
					"handL": Vector3(4.0, 0.0, 4.0),
					"shoulderR": Vector3(3.0, 2.0, -11.0),
					"elbowR": Vector3(-10.0, 0.0, -4.0),
					"handR": Vector3(3.0, 0.0, -4.0),
					"thighL": Vector3(0.0, 5.0, -1.2),
					"thighR": Vector3(0.0, 5.0, -1.2),
				}
			2:
				# 2 蝶姐 — Alluring Qipao Femme Fatale contrapposto (graceful S-curve, grounded heels)
				return {
					"hips": Vector3(0.0, -9.0, 2.2),
					"spine": Vector3(0.0, 3.0, -1.2),
					"chest": Vector3(-1.5, 4.5, -1.2),
					"neck": Vector3(0.8, -2.0, 1.5),
					"head": Vector3(1.2, -3.5, 2.5),
					"shoulderR": Vector3(-7.0, 3.0, -10.0),
					"elbowR": Vector3(-14.0, 0.0, -4.0),
					"handR": Vector3(5.0, 0.0, -5.0),
					"shoulderL": Vector3(3.0, -2.0, 11.0),
					"elbowL": Vector3(-10.0, 0.0, 4.0),
					"handL": Vector3(4.0, 0.0, 5.0),
					"thighL": Vector3(0.0, 4.5, -2.2),
					"thighR": Vector3(0.0, 4.5, -2.2),
				}
			3:
				# 3 红玫 — Bold Gunslinger S-curve stance (lively poise, clear of holsters)
				return {
					"hips": Vector3(0.0, 9.5, -2.2),
					"spine": Vector3(0.0, -3.0, 1.2),
					"chest": Vector3(-1.5, -5.0, 1.2),
					"neck": Vector3(0.6, 2.5, -1.5),
					"head": Vector3(1.0, 4.0, -2.5),
					"shoulderR": Vector3(-8.0, 3.0, -9.0),
					"elbowR": Vector3(-16.0, 0.0, -4.0),
					"handR": Vector3(5.0, 0.0, -4.0),
					"shoulderL": Vector3(-3.0, -3.0, 10.0),
					"elbowL": Vector3(-11.0, 0.0, 4.0),
					"handL": Vector3(4.0, 0.0, 4.0),
					"thighL": Vector3(0.0, -4.5, 2.2),
					"thighR": Vector3(0.0, -4.5, 2.2),
				}
			5:
				# 5 白石 — Seiso-kei Japanese OL polite stance (graceful upright poise, restrained composure)
				return {
					"hips": Vector3(0.0, -7.0, 1.5),
					"spine": Vector3(1.0, 2.2, -0.8),
					"chest": Vector3(1.0, 3.2, -0.8),
					"neck": Vector3(0.8, -1.5, 1.0),
					"head": Vector3(1.2, -2.5, 1.8),
					"shoulderR": Vector3(-11.0, 5.0, -8.5),
					"elbowR": Vector3(-22.0, 0.0, -6.0),
					"handR": Vector3(4.0, 0.0, -4.0),
					"shoulderL": Vector3(-9.0, -4.5, 8.5),
					"elbowL": Vector3(-20.0, 0.0, 6.0),
					"handL": Vector3(4.0, 0.0, 4.0),
					"thighL": Vector3(0.0, 3.5, -1.5),
					"thighR": Vector3(0.0, 3.5, -1.5),
				}
			6:
				# 6 浅田美 — Bold passionate graduate S-type leaning stance (lively curves, confident gaze)
				return {
					"hips": Vector3(0.0, 11.0, -2.5),
					"spine": Vector3(3.0, -3.5, 1.3),
					"chest": Vector3(3.5, -5.0, 1.3),
					"neck": Vector3(-1.5, 2.5, -1.8),
					"head": Vector3(-2.5, 4.5, -3.2),
					"shoulderR": Vector3(-14.0, 5.0, -8.5),
					"elbowR": Vector3(-24.0, 0.0, -6.0),
					"handR": Vector3(6.0, 0.0, -5.0),
					"shoulderL": Vector3(4.0, -2.5, 10.5),
					"elbowL": Vector3(-14.0, 0.0, 5.0),
					"handL": Vector3(5.0, 0.0, 5.0),
					"thighL": Vector3(0.0, -5.5, 2.5),
					"thighR": Vector3(0.0, -5.5, 2.5),
				}
			7:
				# 7 银成文 — Introverted aloof Korean student poise (minimalist calm, quiet weight shift)
				return {
					"hips": Vector3(0.0, -6.5, 0.8),
					"spine": Vector3(1.2, 2.0, -0.5),
					"chest": Vector3(1.0, 3.0, -0.5),
					"neck": Vector3(1.2, -1.5, 0.6),
					"head": Vector3(2.0, -2.8, 1.0),
					"shoulderR": Vector3(-5.0, 2.5, -9.5),
					"elbowR": Vector3(-14.0, 0.0, -4.0),
					"handR": Vector3(3.0, 0.0, -3.0),
					"shoulderL": Vector3(2.0, -2.0, 10.0),
					"elbowL": Vector3(-10.0, 0.0, 4.0),
					"handL": Vector3(2.0, 0.0, 3.0),
					"thighL": Vector3(0.0, 3.2, -0.8),
					"thighR": Vector3(0.0, 3.2, -0.8),
				}
			_:
				# 4 / 99 莉莎 — Graceful VIP Casino Hostess poise
				return {
					"hips": Vector3(0.0, -8.5, 2.0),
					"spine": Vector3(1.5, 3.0, -1.0),
					"chest": Vector3(1.5, 4.0, -1.0),
					"neck": Vector3(-0.5, -1.8, 1.4),
					"head": Vector3(-1.0, -3.2, 2.4),
					"shoulderR": Vector3(-7.0, 3.0, -10.0),
					"elbowR": Vector3(-14.0, 0.0, -4.0),
					"handR": Vector3(4.0, 0.0, -4.0),
					"shoulderL": Vector3(3.0, -2.0, 11.0),
					"elbowL": Vector3(-10.0, 0.0, 4.0),
					"handL": Vector3(4.0, 0.0, 4.0),
					"thighL": Vector3(0.0, 4.0, -2.0),
					"thighR": Vector3(0.0, 4.0, -2.0),
				}

	# Legacy V5 procedural character stances (hero_4 / hero_99 until upgraded)
	match character_id:
		0:
			# 0 龙哥 — Commanding Macau Godfather stance (broad chest angled, right hand near cigar/lapel, left on hip)
			return {
				"hips": Vector3(0.0, 14.0, -2.0),
				"spine": Vector3(0.0, -4.0, 1.0),
				"chest": Vector3(-4.0, -8.0, 1.0),
				"head": Vector3(-4.0, -8.0, -2.0),
				"shoulderR": Vector3(-34.0, 16.0, -14.0),
				"elbowR": Vector3(-64.0, 0.0, 20.0),
				"shoulderL": Vector3(14.0, -10.0, 18.0),
				"elbowL": Vector3(-36.0, 0.0, -26.0),
			}
		1:
			# 1 刃 — Lethal Samurai Iaijutsu stance (side-angled torso, left hand poised on crimson katana hilt!)
			return {
				"hips": Vector3(4.0, -16.0, 2.0),
				"spine": Vector3(2.0, 5.0, -1.0),
				"chest": Vector3(4.0, 10.0, -1.0),
				"head": Vector3(-5.0, 10.0, -4.0),
				"shoulderL": Vector3(-28.0, -18.0, 16.0),
				"elbowL": Vector3(-48.0, 0.0, -24.0),
				"shoulderR": Vector3(14.0, 14.0, -14.0),
				"elbowR": Vector3(-28.0, 0.0, 14.0),
			}
		2:
			# 2 蝶姐 — Sultry Qipao Femme Fatale contrapposto (butterfly fan raised near cheek, left hand on curved hip!)
			return {
				"hips": Vector3(0.0, -16.0, 7.0),
				"spine": Vector3(0.0, 6.0, -4.0),
				"chest": Vector3(-4.0, 10.0, -4.0),
				"head": Vector3(3.0, -6.0, 9.0),
				"shoulderR": Vector3(-44.0, 22.0, -12.0),
				"elbowR": Vector3(-76.0, 0.0, 24.0),
				"shoulderL": Vector3(16.0, -8.0, 22.0),
				"elbowL": Vector3(-46.0, 0.0, -34.0),
			}
		3:
			# 3 红玫 — Bold Dual-Pistol Gunslinger S-curve (right gilded pistol raised high, left swept boldly low!)
			return {
				"hips": Vector3(0.0, 18.0, -7.0),
				"spine": Vector3(0.0, -8.0, 4.0),
				"chest": Vector3(-4.0, -10.0, 4.0),
				"head": Vector3(2.0, 10.0, -8.0),
				"shoulderR": Vector3(-52.0, 18.0, -10.0),
				"elbowR": Vector3(-70.0, 0.0, 18.0),
				"shoulderL": Vector3(-14.0, -18.0, -14.0),
				"elbowL": Vector3(-22.0, 0.0, -8.0),
			}
		4:
			# 4 莉莎 — Playful Glamorous VIP Showgirl hip-pop presenting Royal Flush cards forward!
			return {
				"hips": Vector3(0.0, -14.0, 6.0),
				"spine": Vector3(4.0, 6.0, -3.0),
				"chest": Vector3(4.0, 8.0, -3.0),
				"head": Vector3(-2.0, -6.0, 10.0),
				"shoulderR": Vector3(-38.0, 18.0, -8.0),
				"elbowR": Vector3(-54.0, 0.0, 20.0),
				"shoulderL": Vector3(14.0, -10.0, 22.0),
				"elbowL": Vector3(-44.0, 0.0, -32.0),
			}
		5:
			# 5 白石 — Polite Japanese OL composure
			return {
				"hips": Vector3(0.0, -10.0, 4.0),
				"spine": Vector3(2.0, 4.0, -2.0),
				"chest": Vector3(2.0, 6.0, -2.0),
				"head": Vector3(2.0, -4.0, 6.0),
				"shoulderR": Vector3(-30.0, 14.0, -8.0),
				"elbowR": Vector3(-52.0, 0.0, 18.0),
				"shoulderL": Vector3(-22.0, -12.0, 10.0),
				"elbowL": Vector3(-46.0, 0.0, -18.0),
			}
		6:
			# 6 浅田美 — Energetic bold S-type dominant stance
			return {
				"hips": Vector3(0.0, 14.0, -6.0),
				"spine": Vector3(4.0, -6.0, 3.0),
				"chest": Vector3(4.0, -8.0, 3.0),
				"head": Vector3(-3.0, 6.0, -8.0),
				"shoulderR": Vector3(-42.0, 18.0, -10.0),
				"elbowR": Vector3(-66.0, 0.0, 20.0),
				"shoulderL": Vector3(12.0, -10.0, 20.0),
				"elbowL": Vector3(-40.0, 0.0, -28.0),
			}
		7:
			# 7 银成文 — Introverted aloof Korean student composure
			return {
				"hips": Vector3(0.0, -8.0, 1.5),
				"spine": Vector3(1.5, 2.5, -0.8),
				"chest": Vector3(1.0, 4.0, -0.8),
				"head": Vector3(2.5, -4.0, 1.5),
				"shoulderR": Vector3(-14.0, 6.0, -8.0),
				"elbowR": Vector3(-28.0, 0.0, 8.0),
				"shoulderL": Vector3(6.0, -4.0, 12.0),
				"elbowL": Vector3(-18.0, 0.0, -10.0),
			}
		_:
			# 99 首席荷官 莉莎 — Regal Grand Lisboa Empress Gala Hostess poise!
			return {
				"hips": Vector3(0.0, 12.0, -5.0),
				"spine": Vector3(0.0, -4.0, 3.0),
				"chest": Vector3(-2.0, -6.0, 3.0),
				"head": Vector3(2.0, 6.0, -6.0),
				"shoulderR": Vector3(-28.0, 14.0, -8.0),
				"elbowR": Vector3(-46.0, 0.0, 16.0),
				"shoulderL": Vector3(12.0, -8.0, 16.0),
				"elbowL": Vector3(-38.0, 0.0, -24.0),
			}


func _get_skeleton_pose_euler(pose_name: String) -> Dictionary:
	if _is_pbr_hero:
		match pose_name:
			"allin":
				var sgn := 1.0 if character_id in [0, 3, 6] else -1.0
				return {
					"hips": Vector3(2.0, 12.0 * sgn, -1.8 * sgn),
					"thighL": Vector3(0.0, -6.0 * sgn, 1.8 * sgn),
					"thighR": Vector3(0.0, -6.0 * sgn, 1.8 * sgn),
					"spine": Vector3(5.0, -4.0 * sgn, 0.8 * sgn),
					"chest": Vector3(5.0, -6.0 * sgn, 0.8 * sgn),
					"neck": Vector3(-2.0, 2.5 * sgn, -0.8 * sgn),
					"head": Vector3(-3.0, 4.5 * sgn, -1.4 * sgn),
					"shoulderR": Vector3(-26.0, 6.0, -6.0),
					"elbowR": Vector3(-26.0, 0.0, -6.0),
					"handR": Vector3(8.0, 0.0, -4.0),
					"shoulderL": Vector3(-16.0, -6.0, 8.0),
					"elbowL": Vector3(-20.0, 0.0, 6.0),
					"handL": Vector3(6.0, 0.0, 4.0),
				}
			"win", "win2", "celebrate":
				return {
					"hips": Vector3(0.0, -10.0, 2.4),
					"thighL": Vector3(0.0, 5.0, -2.4),
					"thighR": Vector3(0.0, 5.0, -2.4),
					"spine": Vector3(-4.0, 3.5, -1.2),
					"chest": Vector3(-4.5, 4.5, -1.2),
					"neck": Vector3(-1.5, -2.0, 1.5),
					"head": Vector3(-2.5, -3.5, 2.5),
					"shoulderL": Vector3(-20.0, -6.0, 8.0),
					"elbowL": Vector3(-24.0, 0.0, 8.0),
					"handL": Vector3(8.0, 0.0, 6.0),
					"shoulderR": Vector3(-28.0, 6.0, -8.0),
					"elbowR": Vector3(-28.0, 0.0, -8.0),
					"handR": Vector3(10.0, 0.0, -6.0),
				}
			"deal", "reveal":
				return {
					"hips": Vector3(0.0, 8.0, -2.0),
					"thighL": Vector3(0.0, -4.0, 2.0),
					"thighR": Vector3(0.0, -4.0, 2.0),
					"spine": Vector3(3.5, -3.5, 1.0),
					"chest": Vector3(3.0, -5.0, 1.0),
					"neck": Vector3(1.0, 2.0, -1.2),
					"head": Vector3(2.0, 3.5, -2.0),
					"shoulderR": Vector3(-24.0, 6.0, -6.0),
					"elbowR": Vector3(-24.0, 0.0, -6.0),
					"handR": Vector3(8.0, 0.0, -4.0),
					"shoulderL": Vector3(-8.0, -4.0, 10.0),
					"elbowL": Vector3(-16.0, 0.0, 6.0),
				}
			"gasp":
				return {
					"spine": Vector3(-4.0, 0.0, 0.0),
					"neck": Vector3(-2.0, 0.0, 1.2),
					"head": Vector3(-3.5, 0.0, 2.0),
					"shoulderL": Vector3(-16.0, 4.0, 8.0),
					"elbowL": Vector3(-26.0, 0.0, 8.0),
					"shoulderR": Vector3(-16.0, -4.0, -8.0),
					"elbowR": Vector3(-26.0, 0.0, -8.0),
				}
			"wink", "point":
				return {
					"hips": Vector3(0.0, -9.0, 2.5),
					"thighL": Vector3(0.0, 4.5, -2.5),
					"thighR": Vector3(0.0, 4.5, -2.5),
					"spine": Vector3(2.0, 3.5, -1.2),
					"neck": Vector3(0.8, -2.0, 1.8),
					"head": Vector3(1.2, -3.5, 3.2),
					"shoulderR": Vector3(-22.0, 6.0, -8.0),
					"elbowR": Vector3(-24.0, 0.0, -6.0),
					"shoulderL": Vector3(4.0, -3.0, 12.0),
					"elbowL": Vector3(-16.0, 0.0, 6.0),
				}
			_:
				return _get_signature_idle_pose()

	# Character-specific action & idle bone delta angles (degrees) for Skeleton3D
	match pose_name:
		"allin":
			if character_id == 1:
				return {
					"hips": Vector3(6.0, -22.0, 0.0),
					"spine": Vector3(10.0, 12.0, 0.0),
					"chest": Vector3(8.0, 14.0, 0.0),
					"head": Vector3(-8.0, 8.0, -5.0),
					"shoulderL": Vector3(-42.0, -22.0, 20.0),
					"elbowL": Vector3(-62.0, 0.0, -28.0),
					"shoulderR": Vector3(-48.0, 24.0, -18.0),
					"elbowR": Vector3(-34.0, 0.0, 16.0),
				}
			elif character_id == 3:
				return {
					"hips": Vector3(4.0, 14.0, -6.0),
					"spine": Vector3(8.0, -10.0, 4.0),
					"chest": Vector3(6.0, -10.0, 4.0),
					"head": Vector3(-6.0, 12.0, -6.0),
					"shoulderR": Vector3(-66.0, 20.0, -8.0),
					"elbowR": Vector3(-38.0, 0.0, 14.0),
					"shoulderL": Vector3(-56.0, -18.0, 10.0),
					"elbowL": Vector3(-32.0, 0.0, -12.0),
				}
			return {
				"hips": Vector3(4.0, 10.0, -3.0),
				"spine": Vector3(8.0, -8.0, 0.0),
				"chest": Vector3(6.0, -10.0, 0.0),
				"head": Vector3(-5.0, 10.0, -4.0),
				"shoulderR": Vector3(-52.0, 18.0, -12.0),
				"elbowR": Vector3(-42.0, 0.0, 16.0),
				"shoulderL": Vector3(14.0, -8.0, 16.0),
				"elbowL": Vector3(-28.0, 0.0, -18.0),
			}
		"win", "win2", "celebrate":
			if character_id == 0:
				return {
					"hips": Vector3(0.0, 10.0, 0.0),
					"spine": Vector3(-8.0, -4.0, 0.0),
					"chest": Vector3(-8.0, -6.0, 0.0),
					"head": Vector3(-10.0, -6.0, 4.0),
					"shoulderL": Vector3(-46.0, -24.0, -24.0),
					"elbowL": Vector3(-30.0, 0.0, -14.0),
					"shoulderR": Vector3(-52.0, 22.0, 20.0),
					"elbowR": Vector3(-36.0, 0.0, 14.0),
				}
			return {
				"hips": Vector3(0.0, -12.0, 6.0),
				"spine": Vector3(-6.0, 4.0, -3.0),
				"chest": Vector3(-6.0, 6.0, -3.0),
				"head": Vector3(-6.0, -6.0, 8.0),
				"shoulderL": Vector3(-44.0, -18.0, -18.0),
				"elbowL": Vector3(-34.0, 0.0, -14.0),
				"shoulderR": Vector3(-56.0, 20.0, 16.0),
				"elbowR": Vector3(-44.0, 0.0, 18.0),
			}
		"deal", "reveal":
			return {
				"hips": Vector3(0.0, 10.0, -4.0),
				"spine": Vector3(5.0, -6.0, 2.0),
				"chest": Vector3(4.0, -8.0, 2.0),
				"head": Vector3(4.0, 8.0, -5.0),
				"shoulderR": Vector3(-42.0, 18.0, -10.0),
				"elbowR": Vector3(-36.0, 0.0, 16.0),
				"shoulderL": Vector3(-14.0, -8.0, 14.0),
				"elbowL": Vector3(-24.0, 0.0, -16.0),
			}
		"gasp":
			return {
				"spine": Vector3(-8.0, 0.0, 0.0),
				"head": Vector3(-10.0, 0.0, 6.0),
				"shoulderL": Vector3(-32.0, 10.0, 12.0),
				"elbowL": Vector3(-52.0, 0.0, -22.0),
				"shoulderR": Vector3(-32.0, -10.0, -12.0),
				"elbowR": Vector3(-52.0, 0.0, 22.0),
			}
		"wink", "point":
			return {
				"hips": Vector3(0.0, -14.0, 6.0),
				"spine": Vector3(3.0, 6.0, -3.0),
				"head": Vector3(2.0, -8.0, 10.0),
				"shoulderR": Vector3(-44.0, 16.0, -10.0),
				"elbowR": Vector3(-36.0, 0.0, 14.0),
				"shoulderL": Vector3(12.0, -8.0, 20.0),
				"elbowL": Vector3(-40.0, 0.0, -28.0),
			}
		_:
			return _get_signature_idle_pose()


func _apply_blended_pose(pose_a_name: String, pose_b_name: String, k: float) -> void:
	if _skeleton != null:
		var pa := _get_skeleton_pose_euler(pose_a_name)
		var pb := _get_skeleton_pose_euler(pose_b_name)

		var is_female: bool = character_id in [2, 3, 4, 5, 6, 99]
		if _is_pbr_hero:
			# Evaluate active stance OR multi-keyframe expression/ultimate choreography!
			var st := _get_active_idle_stance()
			var idle_bones := _get_active_idle_bones()
			var active_bones := idle_bones
			var acting := _choreo_duration > 0.0 and not _choreo_keys.is_empty()
			if acting:
				var u := clampf(_choreo_timer / _choreo_duration, 0.0, 1.0)
				active_bones = _eval_choreo_bones(idle_bones, u)

			# Fluid, multi-harmonic, phase-lagged living breathing & follow-through (softened slightly during peaks)
			var t := _time
			var live_k := 0.45 if acting else 1.0
			var table_boost := 1.42 if dealer_table_mode else 1.0
			var breath_spd := float(st.get("breath_spd", 1.85 if is_female else 1.55))
			var sway_amp := float(st.get("sway_amp", 1.45 if is_female else 0.85)) * live_k * table_boost
			var twist_amp := float(st.get("twist_amp", 2.2 if is_female else 1.6)) * live_k * table_boost

			var breath := sin(t * breath_spd) * (1.45 if is_female else 1.15) * (1.28 if dealer_table_mode else 1.0)
			var breath_sh := sin(t * breath_spd - 0.55) * (1.7 if is_female else 1.35) * live_k * table_boost
			var breath_el := sin(t * breath_spd - 1.15) * (2.3 if is_female else 1.75) * live_k * table_boost
			var breath_ha := sin(t * breath_spd - 1.75) * (2.6 if is_female else 1.9) * live_k * table_boost

			var sway_spd := 0.94 if dealer_table_mode else (0.88 if is_female else 0.64)
			var sway := (sin(t * sway_spd) + 0.34 * sin(t * sway_spd * 1.73 + 0.8)) * sway_amp
			var torso_twist := sin(t * 0.58 + 0.4) * twist_amp
			var head_turn := (sin(t * 0.54) + 0.38 * sin(t * 1.07 + 1.3)) * (5.2 if dealer_table_mode else 3.2) * live_k
			var head_tilt := (sin(t * 0.72 + 0.9) + 0.28 * sin(t * 1.32)) * (3.6 if dealer_table_mode else (2.1 if is_female else 1.15)) * live_k
			var head_nod := sin(t * breath_spd - 0.7) * (1.35 if dealer_table_mode else 0.85)
			if dealer_table_mode and AudioManager.is_char_speaking(character_id):
				head_nod += sin(t * 6.8) * 1.8

			# Smooth gaze tracking overlay (blended down slightly during big choreographies)
			var gaze_k := 0.45 if acting else 1.0
			var gy := _gaze_yaw * gaze_k
			var gp := _gaze_pitch * gaze_k

			# High-frequency action rhythm envelope (deal flick, shuffle cadence, clap, beckon, hurry tap)
			var r_env := 0.0
			if acting and not _choreo_rhythm.is_empty():
				var ru := clampf(_choreo_timer / maxf(0.001, _choreo_duration), 0.0, 1.0)
				r_env = clampf(ru / 0.16, 0.0, 1.0) * (1.0 - clampf((ru - 0.80) / 0.20, 0.0, 1.0))

			for bname in _bone_indices.keys():
				var idx: int = int(_bone_indices[bname])
				var rest_q: Quaternion = _bone_rest_quats[bname]
				var deg: Vector3 = active_bones.get(bname, Vector3.ZERO)

				match bname:
					"hips":
						deg.z += sway
						deg.y += torso_twist * 0.35
					"thighL", "thighR":
						deg.z -= sway
						deg.y -= torso_twist * 0.35
					"spine":
						deg.z -= sway * 0.45
						deg.x += breath * 0.45
						deg.y += torso_twist * 0.35 + gy * 0.12
					"chest":
						deg.z -= sway * 0.45
						deg.x += breath * 0.95
						deg.y += torso_twist * 0.45 + gy * 0.20
					"neck":
						deg.y += head_turn * 0.38 + gy * 0.28
						deg.z += head_tilt * 0.35
						deg.x += head_nod * 0.40 + gp * 0.38
					"head":
						deg.y += head_turn * 0.62 + gy * 0.44
						deg.z += head_tilt * 0.65
						deg.x += head_nod * 0.60 + gp * 0.62
					"shoulderL":
						deg.z -= breath_sh * 0.85
						deg.x += breath_sh * 0.45
					"shoulderR":
						deg.z += breath_sh * 0.85
						deg.x += breath_sh * 0.45
					"elbowL":
						deg.x -= breath_el
						deg.z += breath_el * 0.35
					"elbowR":
						deg.x -= breath_el
						deg.z -= breath_el * 0.35
					"handL":
						deg.x += breath_ha * 0.7
						deg.z += breath_ha * 0.5
					"handR":
						deg.x += breath_ha * 0.7
						deg.z -= breath_ha * 0.5

				if r_env > 0.01:
					var rt := _choreo_timer
					match _choreo_rhythm:
						"deal":
							var flick := maxf(0.0, sin(rt * 19.0))
							if bname == "shoulderR":
								deg.x -= flick * 8.5 * r_env
								deg.y += sin(rt * 6.5) * 6.0 * r_env
							elif bname == "elbowR":
								deg.x += flick * 11.0 * r_env
							elif bname == "handR":
								deg.x -= flick * 14.0 * r_env
								deg.z += sin(rt * 19.0) * 8.0 * r_env
						"shuffle":
							var shf := sin(rt * 15.0)
							if bname == "elbowL":
								deg.x += shf * 7.0 * r_env
							elif bname == "elbowR":
								deg.x -= shf * 7.0 * r_env
							elif bname == "handL":
								deg.z += shf * 10.0 * r_env
							elif bname == "handR":
								deg.z += shf * 10.0 * r_env
						"celebrate":
							var clap := absf(sin(rt * 13.0))
							if bname == "shoulderL":
								deg.y -= clap * 6.5 * r_env
							elif bname == "shoulderR":
								deg.y += clap * 6.5 * r_env
							elif bname == "elbowL" or bname == "elbowR":
								deg.x -= clap * 6.0 * r_env
						"beckon":
							var wv := sin(rt * 10.5)
							if bname == "handR":
								deg.x += wv * 14.0 * r_env
							elif bname == "elbowR":
								deg.x += wv * 5.0 * r_env
						"hurry":
							var tap := sin(rt * 14.0)
							if bname == "handR":
								deg.x += tap * 10.0 * r_env
							elif bname == "head":
								deg.z += sin(rt * 5.0) * 3.0 * r_env

				var delta_q := Quaternion.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z)))
				_skeleton.set_bone_pose_rotation(idx, rest_q * delta_q)
			return

		var breath := sin(_time * (2.2 if is_female else 1.7)) * (1.8 if is_female else 1.4)
		var sway := sin(_time * (1.15 if is_female else 0.72)) * (2.4 if is_female else 1.0)
		var head_tilt := sin(_time * 0.68 + 1.0) * (2.6 if is_female else 1.5)
		var head_turn := sin(_time * 0.45) * 3.8
		var prop_wave := sin(_time * 1.9) * 3.5

		for bname in _bone_indices.keys():
			var idx: int = int(_bone_indices[bname])
			var rest_q: Quaternion = _bone_rest_quats[bname]
			var va: Vector3 = pa.get(bname, Vector3.ZERO)
			var vb: Vector3 = pb.get(bname, Vector3.ZERO)
			var deg := va.lerp(vb, k)

			if bname == "chest":
				deg.x += breath
			elif bname == "hips":
				deg.z += sway
			elif bname == "head":
				deg.z += head_tilt
				deg.y += head_turn
			elif bname == "elbowR" and (character_id == 2 or character_id == 4):
				# Subtle butterfly-fan flutter (蝶姐) & Royal-Flush flourish (莉莎)!
				deg.x += prop_wave
			elif bname == "elbowR" and character_id == 3:
				# Subtle confident gun-barrel poise pulse (红玫)
				deg.x += sin(_time * 1.5) * 2.2
			elif not _action_pose.is_empty():
				if _action_pose == "deal" and bname == "shoulderR":
					deg.x -= maxf(0.0, sin(_action_timer * 18.0)) * 18.0 * k
				elif _action_pose == "celebrate" and (bname == "shoulderL" or bname == "shoulderR"):
					deg.x -= absf(sin(_action_timer * 12.0)) * 14.0 * k
				elif _action_pose == "reveal" and bname == "shoulderR":
					deg.y += (smoothstep(0.0, 0.6, _action_timer) - 0.5) * 26.0 * k

			var delta_q := Quaternion.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z)))
			_skeleton.set_bone_pose_rotation(idx, rest_q * delta_q)
		return

	# Legacy fallback if a non-skinned joint_* GLB is ever loaded
	var pa_j: Dictionary = _poses.get(pose_a_name, {})
	var pb_j: Dictionary = _poses.get(pose_b_name, {})
	for jname in _joints.keys():
		if jname == "root":
			continue
		var a_arr: Array = pa_j.get(jname, [0.0, 0.0, 0.0])
		var b_arr: Array = pb_j.get(jname, [0.0, 0.0, 0.0])
		var rx := lerpf(float(a_arr[0]), float(b_arr[0]), k)
		var ry := lerpf(float(a_arr[1]), float(b_arr[1]), k)
		var rz := lerpf(float(a_arr[2]), float(b_arr[2]), k)
		if String(jname).ends_with("R"):
			ry = -ry
			rz = -rz
		var node: Node3D = _joints[jname]
		node.rotation = Vector3(deg_to_rad(rx), deg_to_rad(ry), deg_to_rad(rz))


## Builds a balanced Macau VIP studio lighting rig tuned for mobile OLED (zero face wash-out!)
static func setup_cinematic_stage(vp: SubViewport, rim_color: Color, cam_pos: Vector3, look_target: Vector3, fov: float = 26.0) -> Dictionary:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#efe0d8")
	env.ambient_light_energy = 0.24
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.12
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.45
	var we := WorldEnvironment.new()
	we.name = "StageWorldEnv"
	we.environment = env
	vp.add_child(we)

	# Balanced 3/4 Macau VIP portrait studio rig (zero face/white-coat wash-out + crisp dark velvet readability!)
	var key := DirectionalLight3D.new()
	key.name = "StageKeyLight"
	key.rotation_degrees = Vector3(-24, 34, 0)
	key.light_color = Color("#fff4ea")
	key.light_energy = 0.54
	key.set_meta("base_energy", key.light_energy)
	key.set_meta("base_color", key.light_color)
	vp.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.name = "StageFillLight"
	fill.rotation_degrees = Vector3(-10, -44, 0)
	fill.light_color = Color("#dfd4f0")
	fill.light_energy = 0.26
	vp.add_child(fill)

	var rim := OmniLight3D.new()
	rim.name = "StageRimLight"
	rim.position = Vector3(-1.25, 1.85, -1.45)
	rim.light_color = rim_color
	rim.light_energy = 1.65
	rim.omni_range = 6.5
	rim.set_meta("base_color", rim_color)
	rim.set_meta("base_energy", rim.light_energy)
	vp.add_child(rim)

	var cam := Camera3D.new()
	cam.name = "StageCamera"
	cam.fov = fov
	cam.current = true
	cam.set_meta("base_pos", cam_pos)
	cam.set_meta("base_look", look_target)
	cam.set_meta("base_fov", fov)
	vp.add_child(cam)
	cam.look_at_from_position(cam_pos, look_target, Vector3.UP)

	return {"camera": cam, "rim": rim, "key": key}


## Creates a crisp HiDPI 3D SubViewport + TextureRect display with bounded resolution so 3D heroes
## stay sharp on phones without overheating high-DPI iPads, and auto-pauses when hidden in tree.
static func create_hidpi_viewport(
	parent: Control,
	full_rect: bool = true,
	msaa: Viewport.MSAA = Viewport.MSAA_2X,
	auto_pause: bool = true
) -> Dictionary:
	var display := TextureRect.new()
	if full_rect:
		display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_SCALE
	display.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(display)

	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = msaa
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 1.0
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if auto_pause else SubViewport.UPDATE_DISABLED
	display.add_child(vp)

	display.texture = vp.get_texture()

	var sync_size := func() -> void:
		if not is_instance_valid(display) or not is_instance_valid(vp):
			return
		var sz := display.size
		if sz.x < 2.0 or sz.y < 2.0:
			return
		var win := display.get_window()
		var dpr := 2.0
		if win != null:
			var win_px := Vector2(win.size)
			var root_sz := display.get_viewport_rect().size
			if root_sz.x > 1.0 and root_sz.y > 1.0 and win_px.x > 1.0 and win_px.y > 1.0:
				dpr = clampf(maxf(win_px.x / root_sz.x, win_px.y / root_sz.y), 1.0, 2.0)
		var tw := sz.x * dpr
		var th := sz.y * dpr
		var max_side := maxf(tw, th)
		if max_side > 1024.0:
			var k := 1024.0 / max_side
			tw *= k
			th *= k
		var target := Vector2i(
			maxi(64, int(round(tw))),
			maxi(64, int(round(th)))
		)
		if vp.size != target:
			vp.size = target

	var sync_vis := func() -> void:
		if not auto_pause or not is_instance_valid(display) or not is_instance_valid(vp):
			return
		if display.is_visible_in_tree():
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			sync_size.call()
		else:
			vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

	display.resized.connect(sync_size)
	if auto_pause:
		display.visibility_changed.connect(sync_vis)
		display.tree_entered.connect(func(): sync_vis.call_deferred())
		sync_vis.call_deferred()
	else:
		display.tree_entered.connect(func(): sync_size.call_deferred())
		sync_size.call_deferred()

	return {"display": display, "viewport": vp}


# =============================================================================
# Next-Gen Humanoid AnimationTree + Detached Props + Live Gaze & Spring Layer
# =============================================================================

func _setup_humanoid_pipeline(hid: int) -> void:
	_setup_humanoid_animation_tree(hid)
	_setup_humanoid_props(hid)
	_setup_humanoid_eye_catchlights(hid)
	_setup_humanoid_live_modifier()
	_setup_humanoid_spring_physics()


func _setup_humanoid_animation_tree(hid: int) -> void:
	if _model_root == null or _skeleton == null:
		return

	_anim_player = AnimationPlayer.new()
	_anim_player.name = "HeroAnimPlayer"
	_model_root.add_child(_anim_player)
	_anim_player.root_node = NodePath("..")

	var lib := AnimationLibrary.new()
	var skel_rel := String(_model_root.get_path_to(_skeleton))
	var face_rel := String(_model_root.get_path_to(_face_mesh)) if _face_mesh != null else ""

	# 1. Load character's primary Humanoid Animation Library (4-Limb IK + Facial BlendShapes)
	var anim_paths: Array[String] = []
	var primary_path := "res://assets/animations/hero_%d_anims.glb" % hid
	if ResourceLoader.exists(primary_path):
		anim_paths.append(primary_path)

	# 2. Auto-discover any retargeted AI Mocap / Mixamo clips dropped in res://assets/animations/
	var dir := DirAccess.open("res://assets/animations")
	if dir != null:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while not fname.is_empty():
			if not dir.current_is_dir() and fname.ends_with(".glb"):
				if fname.begins_with("mocap_hero_%d_" % hid) or fname.begins_with("shared_"):
					anim_paths.append("res://assets/animations/" + fname)
			fname = dir.get_next()
		dir.list_dir_end()

	for apath in anim_paths:
		var packed := load(apath) as PackedScene
		if packed == null:
			continue
		var inst := packed.instantiate()
		var src_ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if src_ap != null:
			for aname in src_ap.get_animation_list():
				var src_anim := src_ap.get_animation(aname)
				if src_anim == null:
					continue
				var dup := src_anim.duplicate() as Animation
				_remap_animation_tracks(dup, skel_rel, face_rel)
				var sname := String(aname)
				if sname.begins_with("idle_"):
					dup.loop_mode = Animation.LOOP_LINEAR
				else:
					dup.loop_mode = Animation.LOOP_NONE
				if not lib.has_animation(sname):
					lib.add_animation(sname, dup)
					_humanoid_avail_clips[sname] = true
		inst.free()

	if _humanoid_avail_clips.is_empty():
		return

	_anim_player.add_animation_library("", lib)

	# Ordered idle & ultimate lists (supports Hero 2 named clips AND universal idle_0..2 / ult_0..2!)
	for cname in ["idle_femme_fatale", "idle_fan_tease", "idle_queen_gaze"]:
		if _humanoid_avail_clips.has(cname):
			_humanoid_idle_clips.append(cname)
	if _humanoid_idle_clips.is_empty():
		var found_idles: Array[String] = []
		for k in _humanoid_avail_clips.keys():
			if String(k).begins_with("idle_"):
				found_idles.append(String(k))
		found_idles.sort()
		_humanoid_idle_clips = found_idles

	for uclean in ["ult_blood_flutter", "ult_thousand_butterflies", "ult_spider_lily"]:
		if _humanoid_avail_clips.has(uclean):
			_humanoid_ult_clips.append(uclean)
	if _humanoid_ult_clips.is_empty():
		var found_ults: Array[String] = []
		for k in _humanoid_avail_clips.keys():
			if String(k).begins_with("ult_"):
				found_ults.append(String(k))
		found_ults.sort()
		_humanoid_ult_clips = found_ults

	# Build AnimationTree (BlendTree: IdleTransition -> ActionOneShot(ActionAnim -> ActionTimeScale) -> Output)
	# Uses smooth cubic S-curves on every transition/fade so stance switches & actions glide weightlessly!
	_anim_tree = AnimationTree.new()
	_anim_tree.name = "HeroAnimTree"
	_model_root.add_child(_anim_tree)

	var s_curve := _make_smooth_s_curve()
	var bt := AnimationNodeBlendTree.new()
	var trans := AnimationNodeTransition.new()
	trans.xfade_time = 0.45
	trans.xfade_curve = s_curve
	trans.allow_transition_to_self = false
	trans.input_count = maxi(1, _humanoid_idle_clips.size())
	bt.add_node(&"IdleTransition", trans, Vector2(220, 80))

	for i in range(_humanoid_idle_clips.size()):
		var slot_name := "idle_%d" % i
		trans.set_input_name(i, slot_name)
		var an := AnimationNodeAnimation.new()
		an.animation = StringName(_humanoid_idle_clips[i])
		bt.add_node(StringName(slot_name), an, Vector2(0, i * 110))
		bt.connect_node(&"IdleTransition", i, StringName(slot_name))

	_action_anim_node = AnimationNodeAnimation.new()
	var default_act := "expr_smug_0" if _humanoid_avail_clips.has("expr_smug_0") else ("expr_smug" if _humanoid_avail_clips.has("expr_smug") else String(_humanoid_avail_clips.keys()[0]))
	_action_anim_node.animation = StringName(default_act)
	bt.add_node(&"ActionAnim", _action_anim_node, Vector2(120, 320))

	var tscale := AnimationNodeTimeScale.new()
	bt.add_node(&"ActionTimeScale", tscale, Vector2(300, 320))
	bt.connect_node(&"ActionTimeScale", 0, &"ActionAnim")

	var oneshot := AnimationNodeOneShot.new()
	oneshot.fadein_time = 0.20
	oneshot.fadein_curve = s_curve
	oneshot.fadeout_time = 0.34
	oneshot.fadeout_curve = s_curve
	oneshot.autorestart = false
	bt.add_node(&"ActionOneShot", oneshot, Vector2(490, 140))

	bt.connect_node(&"ActionOneShot", 0, &"IdleTransition")
	bt.connect_node(&"ActionOneShot", 1, &"ActionTimeScale")
	bt.connect_node(&"output", 0, &"ActionOneShot")

	_anim_tree.tree_root = bt
	_anim_tree.anim_player = _anim_tree.get_path_to(_anim_player)
	_anim_tree.active = true
	_anim_tree.set("parameters/ActionTimeScale/scale", 1.0)
	if not _humanoid_idle_clips.is_empty():
		_anim_tree.set("parameters/IdleTransition/transition_request", "idle_0")


static func _make_smooth_s_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.0), 0.0, 0.0)
	c.add_point(Vector2(0.5, 0.5), 1.5, 1.5)
	c.add_point(Vector2(1.0, 1.0), 0.0, 0.0)
	return c


func _remap_animation_tracks(anim: Animation, skel_rel: String, face_rel: String) -> void:
	for i in range(anim.get_track_count()):
		var np := anim.track_get_path(i)
		var sub := np.get_concatenated_subnames()
		var t := anim.track_get_type(i)
		if t == Animation.TYPE_BLEND_SHAPE:
			if not face_rel.is_empty() and not sub.is_empty():
				anim.track_set_path(i, NodePath("%s:%s" % [face_rel, sub]))
		elif t in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			if not sub.is_empty() and _bone_indices.has(String(sub)):
				anim.track_set_path(i, NodePath("%s:%s" % [skel_rel, sub]))


func _setup_humanoid_props(hid: int) -> void:
	var grip_bone := "RightHandGrip" if _bone_indices.has("RightHandGrip") else ("RightHand" if _bone_indices.has("RightHand") else "")
	if _skeleton == null or grip_bone.is_empty():
		return
	if hid == 2 and ResourceLoader.exists("res://assets/models/prop_butterfly_fan.glb"):
		_prop_attach_r = BoneAttachment3D.new()
		_prop_attach_r.name = "RightHandPropAttach"
		_prop_attach_r.bone_name = grip_bone
		_skeleton.add_child(_prop_attach_r)

		var fan_packed := load("res://assets/models/prop_butterfly_fan.glb") as PackedScene
		if fan_packed != null:
			_prop_fan_node = fan_packed.instantiate() as Node3D
			if _prop_fan_node != null:
				# Analytically calibrated to seat the golden rivet cleanly inside her curled
				# thumb/index/middle fingers (0 knuckle & 0 sleeve clipping even at macro zoom!)
				# while blooming the blood-butterfly silk fan upright beside her cheek!
				_prop_fan_node.position = Vector3(0.039, -0.011, 0.042)
				_prop_fan_node.rotation_degrees = Vector3(-28.84, -157.95, -114.17)
				# Micro-nudge along the fan's own +Y (up clear of sleeve rim) & +Z (front of palm, clear of knuckles)
				_prop_fan_node.position += _prop_fan_node.basis.y * 0.022 + _prop_fan_node.basis.z * 0.016
				_prop_fan_node.scale = Vector3.ONE * 0.90
				_prop_attach_r.add_child(_prop_fan_node)

				# Speed-reactive crimson-gold silk-sparkle shimmer emitter along outer fan rim!
				_fan_trail_fx = GPUParticles3D.new()
				_fan_trail_fx.name = "FanSilkShimmer"
				_fan_trail_fx.position = Vector3(0.0, 0.22, 0.0)
				_fan_trail_fx.amount = 28
				_fan_trail_fx.lifetime = 0.42
				_fan_trail_fx.emitting = false
				_fan_trail_fx.local_coords = false
				var pm := ParticleProcessMaterial.new()
				pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
				pm.emission_box_extents = Vector3(0.09, 0.02, 0.01)
				pm.gravity = Vector3(0.0, -0.22, 0.0)
				pm.initial_velocity_min = 0.04
				pm.initial_velocity_max = 0.14
				pm.scale_min = 0.008
				pm.scale_max = 0.020
				pm.color = Color(1.0, 0.72, 0.36, 0.85)
				_fan_trail_fx.process_material = pm
				var pquad := QuadMesh.new()
				pquad.size = Vector2(0.032, 0.032)
				var qmat := StandardMaterial3D.new()
				qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				qmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
				qmat.albedo_texture = _get_star_flare_tex()
				qmat.albedo_color = Color(1.0, 0.56, 0.44, 0.92)
				pquad.material = qmat
				_fan_trail_fx.draw_pass_1 = pquad
				_prop_fan_node.add_child(_fan_trail_fx)
		return

	# Direction A: Universal Signature Detached 3D PBR Props + Speed-Reactive Particle Trails for Heroes 0,1,3,4,5,6,7,99!
	# Every prop is authored in canonical grip space (+Y forward out of fist, +X up on RightHandGrip, flip Y 180° on LeftHandGrip).
	var prop_defs: Dictionary = {
		0: {
			"path": "res://assets/models/prop_cigar_chip.glb", "scale": 1.0, "dual": false,
			"pos": Vector3(0.004, 0.006, 0.0), "rot": Vector3(0.0, 0.0, 0.0),
			"trail_off": Vector3(0.0, 0.146, 0.0), "trail_col": Color(1.0, 0.68, 0.34, 0.65),
			"trail_grav": Vector3(0.0, 0.35, 0.0), "trail_always": true, "trail_thresh": 0.40, "trail_sz": 0.022,
		},
		1: {
			"path": "res://assets/models/prop_katana.glb", "scale": 1.0, "dual": false,
			"pos": Vector3(0.0, 0.008, 0.0), "rot": Vector3(0.0, 0.0, 0.0),
			"trail_off": Vector3(-0.012, 0.70, 0.0), "trail_col": Color(1.0, 0.22, 0.34, 0.94),
			"trail_grav": Vector3(0.0, -0.10, 0.0), "trail_always": false, "trail_thresh": 0.62, "trail_sz": 0.044,
		},
		3: {
			"path": "res://assets/models/prop_revolver.glb", "scale": 0.78, "dual": true,
			"pos": Vector3(-0.010, 0.004, -0.018), "rot": Vector3(0.0, 0.0, 68.0),
			"pos_l": Vector3(0.010, 0.004, -0.018), "rot_l": Vector3(0.0, 180.0, 68.0),
			"trail_off": Vector3(0.060, 0.224, 0.0), "trail_col": Color(1.0, 0.64, 0.44, 0.95),
			"trail_grav": Vector3(0.0, -0.15, 0.0), "trail_always": false, "trail_thresh": 0.58, "trail_sz": 0.036,
		},
		4: {
			"path": "res://assets/models/prop_card_fan.glb", "scale": 0.96, "dual": false,
			"pos": Vector3(0.006, 0.010, -0.006), "rot": Vector3(0.0, -18.0, 0.0),
			"trail_off": Vector3(0.0, 0.105, 0.0), "trail_col": Color(1.0, 0.84, 0.38, 0.90),
			"trail_grav": Vector3(0.0, -0.18, 0.0), "trail_always": false, "trail_thresh": 0.55, "trail_sz": 0.028,
		},
		5: {
			"path": "res://assets/models/prop_sakura_card.glb", "scale": 0.90, "dual": false,
			"pos": Vector3(0.014, 0.026, -0.026), "rot": Vector3(0.0, -24.0, -16.0),
			"trail_off": Vector3(0.0, 0.098, 0.0), "trail_col": Color(1.0, 0.72, 0.84, 0.92),
			"trail_grav": Vector3(0.0, -0.14, 0.0), "trail_always": false, "trail_thresh": 0.52, "trail_sz": 0.028,
		},
		6: {
			"path": "res://assets/models/prop_red_pen.glb", "scale": 0.98, "dual": false,
			"pos": Vector3(0.004, 0.006, 0.0), "rot": Vector3(0.0, 0.0, 0.0),
			"trail_off": Vector3(0.0, 0.126, 0.0), "trail_col": Color(1.0, 0.32, 0.48, 0.90),
			"trail_grav": Vector3(0.0, -0.10, 0.0), "trail_always": false, "trail_thresh": 0.55, "trail_sz": 0.024,
		},
		7: {
			"path": "res://assets/models/prop_pocket_watch.glb", "scale": 0.96, "dual": false,
			"pos": Vector3(0.004, 0.010, -0.006), "rot": Vector3(0.0, -12.0, 0.0),
			"trail_off": Vector3(0.0, 0.068, 0.0), "trail_col": Color(0.55, 0.86, 1.0, 0.90),
			"trail_grav": Vector3(0.0, 0.12, 0.0), "trail_always": false, "trail_thresh": 0.50, "trail_sz": 0.026,
		},
		99: {
			"path": "res://assets/models/prop_card_fan.glb", "scale": 0.96, "dual": false,
			"pos": Vector3(0.006, 0.010, -0.006), "rot": Vector3(0.0, -18.0, 0.0),
			"trail_off": Vector3(0.0, 0.105, 0.0), "trail_col": Color(1.0, 0.85, 0.42, 0.90),
			"trail_grav": Vector3(0.0, -0.18, 0.0), "trail_always": false, "trail_thresh": 0.55, "trail_sz": 0.028,
		},
	}
	if not prop_defs.has(hid):
		return
	var spec: Dictionary = prop_defs[hid]
	var prop_path := String(spec["path"])
	if not ResourceLoader.exists(prop_path):
		return
	var packed := load(prop_path) as PackedScene
	if packed == null:
		return

	var hands: Array[String] = [grip_bone]
	if bool(spec.get("dual", false)):
		var grip_l := "LeftHandGrip" if _bone_indices.has("LeftHandGrip") else ("LeftHand" if _bone_indices.has("LeftHand") else "")
		if not grip_l.is_empty():
			hands.append(grip_l)

	for hi in range(hands.size()):
		var bname := hands[hi]
		var is_left := (hi == 1)
		var att := BoneAttachment3D.new()
		att.name = "LeftHandPropAttach" if is_left else "RightHandPropAttach"
		att.bone_name = bname
		_skeleton.add_child(att)
		if is_left:
			_prop_attach_l = att
		else:
			_prop_attach_r = att

		var pnode := packed.instantiate() as Node3D
		if pnode == null:
			continue
		var p_pos: Vector3 = spec["pos_l"] if (is_left and spec.has("pos_l")) else (Vector3(-spec["pos"].x, spec["pos"].y, spec["pos"].z) if is_left else spec["pos"])
		var p_rot: Vector3 = spec["rot_l"] if (is_left and spec.has("rot_l")) else (Vector3(spec["rot"].x, spec["rot"].y + 180.0, spec["rot"].z) if is_left else spec["rot"])
		var p_sc: float = float(spec["scale"])
		pnode.position = p_pos
		pnode.rotation_degrees = p_rot
		pnode.scale = Vector3.ONE * p_sc
		att.add_child(pnode)
		_prop_nodes.append(pnode)
		_prop_base_scales.append(p_sc)

		# Speed-reactive signature particle trail!
		var fx := GPUParticles3D.new()
		fx.name = "PropTrailFX_%d" % hi
		fx.position = spec["trail_off"]
		fx.amount = 14 if bool(spec["trail_always"]) else 26
		fx.lifetime = 0.55 if bool(spec["trail_always"]) else 0.36
		fx.emitting = bool(spec["trail_always"])
		fx.local_coords = false
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.008 if bool(spec["trail_always"]) else 0.018
		pm.gravity = spec["trail_grav"]
		pm.initial_velocity_min = 0.03
		pm.initial_velocity_max = 0.14
		pm.scale_min = 0.007
		pm.scale_max = 0.018
		var tcol: Color = spec["trail_col"]
		pm.color = tcol
		fx.process_material = pm
		var pquad := QuadMesh.new()
		var qsz: float = float(spec["trail_sz"])
		pquad.size = Vector2(qsz, qsz)
		var qmat := StandardMaterial3D.new()
		qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		qmat.albedo_texture = _get_star_flare_tex()
		qmat.albedo_color = tcol
		pquad.material = qmat
		fx.draw_pass_1 = pquad
		pnode.add_child(fx)

		_prop_trails.append(fx)
		_prop_trail_prev_pos.append(Vector3.ZERO)
		_prop_trail_has_prev.append(false)
		_prop_trail_always.append(bool(spec["trail_always"]))
		_prop_trail_thresh.append(float(spec["trail_thresh"]))


func _setup_humanoid_eye_catchlights(hid: int) -> void:
	if _skeleton == null or not (_bone_indices.has("EyeL") and _bone_indices.has("EyeR")):
		return
	# Subtle studio softbox wet-cornea catchlight that visibly darts ahead of Head/Neck turns!
	# Per-hero anime-eye vertical micro-calibration so catchlights land dead-center inside every iris!
	var eye_y_cal := {3: -0.042, 4: -0.048, 5: -0.044, 6: -0.032, 99: -0.034}
	_eye_catch_base_y = float(eye_y_cal.get(hid, 0.0))
	_eye_catch_base_alpha = 0.24 if hid == 6 else (0.36 if hid in [0, 1, 7] else 0.44)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.0082, 0.0082) if hid in [0, 1, 7] else Vector2(0.0096, 0.0096)

	for side in ["L", "R"]:
		var att := BoneAttachment3D.new()
		att.name = "EyeCatchAttach" + side
		att.bone_name = "Eye" + side
		_skeleton.add_child(att)

		var mi := MeshInstance3D.new()
		mi.name = "EyeCatchlight" + side
		mi.mesh = qm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.albedo_texture = _get_eye_catchlight_tex()
		mat.albedo_color = Color(1.0, 0.98, 0.94, _eye_catch_base_alpha)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		att.add_child(mi)
		if side == "L":
			_eye_attach_l = att
			_eye_catch_l = mi
		else:
			_eye_attach_r = att
			_eye_catch_r = mi


func _setup_humanoid_live_modifier() -> void:
	if _skeleton == null:
		return
	_live_modifier = _HumanoidLiveModifier.new()
	_live_modifier.name = "HumanoidLiveModifier"
	_live_modifier.setup(_bone_indices, _bone_rest_quats)
	_skeleton.add_child(_live_modifier)


func _setup_humanoid_spring_physics() -> void:
	if _skeleton == null:
		return
	# Build native Godot 4.8 C++ SpringBoneSimulator3D chains for any secondary physics bones present on this rig!
	# Runs AFTER AnimationTree & _HumanoidLiveModifier so real-time Gaze turns, Lobby drag-spins,
	# and Mixamo 360° Butterfly_Twirl generate true inertia, gravity, drag & collider deflection!
	var chain_specs: Array[Dictionary] = [
		# Head: 5-strand silky flowing hair curtains, cheek locks, bangs, earrings & hairpin ornaments
		# Enhanced silky-responsive tuning: clearly visible 10°–28° multi-strand wave follow-through!
		{"root": "HairLockR",      "end": "HairLockR_02",      "stiff": 0.88, "drag": 0.38, "grav": 0.44, "rad": 0.013, "ext": 0.058},
		{"root": "HairBackL_01",   "end": "HairBackL_02",      "stiff": 0.98, "drag": 0.40, "grav": 0.46, "rad": 0.020, "ext": 0.105},
		{"root": "HairBack_01",    "end": "HairBack_02",       "stiff": 1.05, "drag": 0.42, "grav": 0.46, "rad": 0.022, "ext": 0.110},
		{"root": "HairBackR_01",   "end": "HairBackR_02",      "stiff": 0.98, "drag": 0.40, "grav": 0.46, "rad": 0.020, "ext": 0.105},
		{"root": "HairBackL",      "end": "HairBackL",         "stiff": 1.12, "drag": 0.40, "grav": 0.40, "rad": 0.016, "ext": 0.072},
		{"root": "HairBackR",      "end": "HairBackR",         "stiff": 1.12, "drag": 0.40, "grav": 0.40, "rad": 0.016, "ext": 0.072},
		{"root": "HairSideL_01",   "end": "HairSideL_02",      "stiff": 0.94, "drag": 0.38, "grav": 0.44, "rad": 0.016, "ext": 0.082},
		{"root": "HairSideR_01",   "end": "HairSideR_02",      "stiff": 0.94, "drag": 0.38, "grav": 0.44, "rad": 0.016, "ext": 0.082},
		{"root": "HairSideL",      "end": "HairSideL",         "stiff": 1.02, "drag": 0.40, "grav": 0.42, "rad": 0.016, "ext": 0.076},
		{"root": "HairSideR",      "end": "HairSideR",         "stiff": 1.02, "drag": 0.40, "grav": 0.42, "rad": 0.016, "ext": 0.076},
		{"root": "HairBangL",      "end": "HairBangL",         "stiff": 1.55, "drag": 0.48, "grav": 0.28, "rad": 0.012, "ext": 0.052},
		{"root": "HairBangR",      "end": "HairBangR",         "stiff": 1.55, "drag": 0.48, "grav": 0.28, "rad": 0.012, "ext": 0.052},
		{"root": "EarringL",       "end": "EarringL_02",       "stiff": 0.56, "drag": 0.32, "grav": 0.65, "rad": 0.010, "ext": 0.036},
		{"root": "EarringR",       "end": "EarringR_02",       "stiff": 0.56, "drag": 0.32, "grav": 0.65, "rad": 0.010, "ext": 0.036},
		{"root": "HairpinTasselR", "end": "HairpinTasselR_02", "stiff": 0.50, "drag": 0.30, "grav": 0.68, "rad": 0.010, "ext": 0.052},
		{"root": "HairpinWingR",   "end": "HairpinWingR",      "stiff": 1.75, "drag": 0.36, "grav": 0.16, "rad": 0.012, "ext": 0.046},
		# Accessories: shoulder epaulettes, waist obi tassels, hip chains & chest necklaces
		{"root": "EpauletteL",     "end": "EpauletteL",        "stiff": 1.18, "drag": 0.38, "grav": 0.52, "rad": 0.016, "ext": 0.058},
		{"root": "EpauletteR",     "end": "EpauletteR",        "stiff": 1.18, "drag": 0.38, "grav": 0.52, "rad": 0.016, "ext": 0.058},
		{"root": "ObiTasselL",     "end": "ObiTasselL",        "stiff": 0.72, "drag": 0.34, "grav": 0.66, "rad": 0.014, "ext": 0.098},
		{"root": "ObiTasselR",     "end": "ObiTasselR",        "stiff": 0.72, "drag": 0.34, "grav": 0.66, "rad": 0.014, "ext": 0.098},
		{"root": "HipChainL",      "end": "HipChainL",         "stiff": 1.08, "drag": 0.38, "grav": 0.56, "rad": 0.014, "ext": 0.082},
		{"root": "Necklace_01",    "end": "Necklace_01",       "stiff": 1.45, "drag": 0.44, "grav": 0.50, "rad": 0.012, "ext": 0.052},
		# Sleeves: flared crimson silk bell-sleeve & wide haori cuffs
		{"root": "SleeveCuffL",    "end": "SleeveCuffL",       "stiff": 2.25, "drag": 0.54, "grav": 0.28, "rad": 0.022, "ext": 0.088},
		{"root": "SleeveCuffR",    "end": "SleeveCuffR",       "stiff": 2.25, "drag": 0.54, "grav": 0.28, "rad": 0.022, "ext": 0.088},
		# Coats: 6-panel 360° rippling mafia coats, haori, tailored suits & OL blazers
		{"root": "CoatFrontL_01",  "end": "CoatFrontL_02",     "stiff": 2.05, "drag": 0.52, "grav": 0.38, "rad": 0.026, "ext": 0.125},
		{"root": "CoatFrontR_01",  "end": "CoatFrontR_02",     "stiff": 2.05, "drag": 0.52, "grav": 0.38, "rad": 0.026, "ext": 0.125},
		{"root": "CoatFrontL",     "end": "CoatFrontL",        "stiff": 2.15, "drag": 0.54, "grav": 0.34, "rad": 0.024, "ext": 0.105},
		{"root": "CoatFrontR",     "end": "CoatFrontR",        "stiff": 2.15, "drag": 0.54, "grav": 0.34, "rad": 0.024, "ext": 0.105},
		{"root": "CoatSideL",      "end": "CoatSideL",         "stiff": 2.05, "drag": 0.52, "grav": 0.38, "rad": 0.026, "ext": 0.125},
		{"root": "CoatSideR",      "end": "CoatSideR",         "stiff": 2.05, "drag": 0.52, "grav": 0.38, "rad": 0.026, "ext": 0.125},
		{"root": "CoatBackL_01",   "end": "CoatBackL_02",      "stiff": 1.90, "drag": 0.50, "grav": 0.40, "rad": 0.028, "ext": 0.140},
		{"root": "CoatBackR_01",   "end": "CoatBackR_02",      "stiff": 1.90, "drag": 0.50, "grav": 0.40, "rad": 0.028, "ext": 0.140},
		{"root": "CoatBack_01",    "end": "CoatBack_02",       "stiff": 2.05, "drag": 0.52, "grav": 0.38, "rad": 0.028, "ext": 0.120},
		# Skirts: 4-to-6 panel rippling qipao, mermaid evening gown, bustle skirt & mini-skirt lace hem
		{"root": "SkirtFrontL_01", "end": "SkirtFrontL_02",    "stiff": 1.85, "drag": 0.50, "grav": 0.38, "rad": 0.026, "ext": 0.150},
		{"root": "SkirtFrontR_01", "end": "SkirtFrontR_02",    "stiff": 1.85, "drag": 0.50, "grav": 0.38, "rad": 0.026, "ext": 0.150},
		{"root": "SkirtFrontL",    "end": "SkirtFrontL",       "stiff": 1.72, "drag": 0.48, "grav": 0.36, "rad": 0.024, "ext": 0.115},
		{"root": "SkirtFrontR",    "end": "SkirtFrontR",       "stiff": 1.72, "drag": 0.48, "grav": 0.36, "rad": 0.024, "ext": 0.115},
		{"root": "SkirtFront_01",  "end": "SkirtFront_02",     "stiff": 2.00, "drag": 0.52, "grav": 0.36, "rad": 0.026, "ext": 0.125},
		{"root": "SkirtSideL_01",  "end": "SkirtSideL_02",     "stiff": 1.78, "drag": 0.48, "grav": 0.38, "rad": 0.026, "ext": 0.145},
		{"root": "SkirtSideR_01",  "end": "SkirtSideR_02",     "stiff": 1.78, "drag": 0.48, "grav": 0.38, "rad": 0.026, "ext": 0.145},
		{"root": "SkirtSideL",     "end": "SkirtSideL",        "stiff": 1.65, "drag": 0.46, "grav": 0.36, "rad": 0.024, "ext": 0.115},
		{"root": "SkirtSideR",     "end": "SkirtSideR",        "stiff": 1.65, "drag": 0.46, "grav": 0.36, "rad": 0.024, "ext": 0.115},
		{"root": "SkirtBackL_01",  "end": "SkirtBackL_02",     "stiff": 1.72, "drag": 0.48, "grav": 0.38, "rad": 0.026, "ext": 0.150},
		{"root": "SkirtBackR_01",  "end": "SkirtBackR_02",     "stiff": 1.72, "drag": 0.48, "grav": 0.38, "rad": 0.026, "ext": 0.150},
		{"root": "SkirtBack_01",   "end": "SkirtBack_02",      "stiff": 1.95, "drag": 0.50, "grav": 0.38, "rad": 0.026, "ext": 0.125},
	]

	var active_chains: Array[Dictionary] = []
	for spec in chain_specs:
		var rname := String(spec["root"])
		var ename := String(spec["end"])
		if _bone_indices.has(rname):
			if not _bone_indices.has(ename):
				ename = rname
			var copy := spec.duplicate()
			copy["end"] = ename
			active_chains.append(copy)

	if active_chains.is_empty():
		return

	_spring_sim = SpringBoneSimulator3D.new()
	_spring_sim.name = "HumanoidSpringPhysics"
	_spring_sim.set_mutable_bone_axes(true)
	_skeleton.add_child(_spring_sim)

	# Body, head & leg colliders prevent hair/earrings from clipping cheeks and skirt aprons from clipping legs!
	var sphere_defs := [
		{"name": "ColHead",  "bone": "Head",       "rad": 0.076, "off": Vector3(0.0, 0.068, 0.004)},
		{"name": "ColNeck",  "bone": "Neck",       "rad": 0.046, "off": Vector3(0.0, 0.012, 0.0)},
		{"name": "ColChest", "bone": "UpperChest", "rad": 0.102, "off": Vector3(0.0, 0.020, 0.008)},
	]
	for sd in sphere_defs:
		if _bone_indices.has(String(sd["bone"])):
			var col := SpringBoneCollisionSphere3D.new()
			col.name = String(sd["name"])
			col.set_bone_name(String(sd["bone"]))
			col.set_radius(float(sd["rad"]))
			col.set_position_offset(sd["off"])
			_spring_sim.add_child(col)

	var cap_defs := [
		{"name": "ColThighL", "bone": "LeftUpperLeg",  "rad": 0.070, "h": 0.38, "off": Vector3(0.0, 0.21, 0.0)},
		{"name": "ColThighR", "bone": "RightUpperLeg", "rad": 0.070, "h": 0.38, "off": Vector3(0.0, 0.21, 0.0)},
		{"name": "ColCalfL",  "bone": "LeftLowerLeg",  "rad": 0.054, "h": 0.34, "off": Vector3(0.0, 0.18, 0.0)},
		{"name": "ColCalfR",  "bone": "RightLowerLeg", "rad": 0.054, "h": 0.34, "off": Vector3(0.0, 0.18, 0.0)},
	]
	for cd in cap_defs:
		if _bone_indices.has(String(cd["bone"])):
			var cap := SpringBoneCollisionCapsule3D.new()
			cap.name = String(cd["name"])
			cap.set_bone_name(String(cd["bone"]))
			cap.set_radius(float(cd["rad"]))
			cap.set_height(float(cd["h"]))
			cap.set_position_offset(cd["off"])
			_spring_sim.add_child(cap)

	_spring_sim.set_setting_count(active_chains.size())
	for idx in range(active_chains.size()):
		var c: Dictionary = active_chains[idx]
		_spring_sim.set_root_bone_name(idx, String(c["root"]))
		_spring_sim.set_end_bone_name(idx, String(c["end"]))
		_spring_sim.set_extend_end_bone(idx, true)
		_spring_sim.set_end_bone_direction(idx, SkeletonModifier3D.BONE_DIRECTION_PLUS_Y)
		_spring_sim.set_end_bone_length(idx, float(c["ext"]))
		_spring_sim.set_center_from(idx, SpringBoneSimulator3D.CENTER_FROM_WORLD_ORIGIN)
		_spring_sim.set_rotation_axis(idx, SkeletonModifier3D.ROTATION_AXIS_ALL)
		_spring_sim.set_radius(idx, float(c["rad"]))
		_spring_sim.set_stiffness(idx, float(c["stiff"]))
		_spring_sim.set_drag(idx, float(c["drag"]))
		_spring_sim.set_gravity(idx, float(c["grav"]))
		_spring_sim.set_gravity_direction(idx, Vector3.DOWN)
		_spring_sim.set_enable_all_child_collisions(idx, true)

	_spring_sim.reset()
	# Hand off secondary bone sway exclusively to native SpringBoneSimulator3D!
	if _live_modifier != null:
		_live_modifier.use_native_spring = true


func _trigger_spring_gust(strength: float) -> void:
	_spring_gust_strength = maxf(_spring_gust_strength, strength)
	var ang := randf_range(-0.65, 0.65)
	_spring_gust_dir = Vector3(sin(ang) * 0.72 + 0.45, 0.18, -cos(ang) * 0.68).normalized()


func _ensure_stage_refs() -> void:
	if _stage_scanned:
		return
	_stage_scanned = true
	var p := get_parent()
	if p == null:
		return
	_stage_cam = p.get_node_or_null("StageCamera") as Camera3D
	_stage_rim = p.get_node_or_null("StageRimLight") as OmniLight3D
	_stage_key = p.get_node_or_null("StageKeyLight") as DirectionalLight3D


func _trigger_cinematic_cue(
	mood_color: Color, dur: float, fov_delta: float,
	pan_x: float, pan_y: float, shake_amp: float,
	rim_boost: float, key_boost: float
) -> void:
	_ensure_stage_refs()
	_cine_rim_color = mood_color
	_cine_dur = maxf(0.5, dur)
	_cine_timer = 0.0
	_cine_fov_delta = fov_delta
	_cine_pan_x = pan_x
	_cine_pan_y = pan_y
	_cine_shake = shake_amp
	_cine_rim_boost = rim_boost
	_cine_key_boost = key_boost


func _update_cinematic_stage(delta: float) -> void:
	_ensure_stage_refs()
	var env_k := 0.0
	var shake_k := 0.0
	if _cine_dur > 0.0:
		_cine_timer += delta
		if _cine_timer >= _cine_dur:
			_cine_dur = 0.0
			_cine_timer = 0.0
		else:
			var u := clampf(_cine_timer / _cine_dur, 0.0, 1.0)
			# Snappy dramatic ease-in (0..0.22) -> hold (0.22..0.68) -> silky ease-out (0.68..1.0)
			var ein := smoothstep(0.0, 0.22, u)
			var eout := 1.0 - smoothstep(0.68, 1.0, u)
			env_k = ein * eout
			if _cine_shake > 0.0005 and u >= 0.16 and u <= 0.44:
				shake_k = sin(((u - 0.16) / 0.28) * PI)

	var target_fov := _cine_fov_delta * env_k
	var target_pan := Vector2(_cine_pan_x, _cine_pan_y) * env_k
	_cine_fov_cur = lerpf(_cine_fov_cur, target_fov, minf(1.0, delta * 7.5))
	_cine_pan_cur = _cine_pan_cur.lerp(target_pan, minf(1.0, delta * 7.5))
	_cine_rim_k = lerpf(_cine_rim_k, env_k, minf(1.0, delta * 7.0))

	# 1. Action Camera Rig (active in Lobby / Home / Cut-In; stays rock-steady on TableView dealer!)
	if not dealer_table_mode and _stage_cam != null and is_instance_valid(_stage_cam) and _stage_cam.has_meta("base_pos"):
		var base_pos: Vector3 = _stage_cam.get_meta("base_pos")
		var base_look: Vector3 = _stage_cam.get_meta("base_look")
		var base_fov: float = float(_stage_cam.get_meta("base_fov"))
		# Subtle cinema handheld / dolly breathing so the 3D viewport feels alive even in idle!
		var idle_dx := sin(_time * 0.55) * 0.011
		var idle_dy := sin(_time * 0.85 + 0.6) * 0.0055
		var idle_fov := sin(_time * 0.70) * 0.22
		var shk_x := sin(_time * 48.0) * _cine_shake * shake_k
		var shk_y := cos(_time * 57.0) * _cine_shake * 0.7 * shake_k
		var new_pos := base_pos + Vector3(idle_dx + _cine_pan_cur.x + shk_x, idle_dy + _cine_pan_cur.y + shk_y, 0.0)
		var new_look := base_look + Vector3(_cine_pan_cur.x * 0.35 + shk_x * 0.4, _cine_pan_cur.y * 0.65 + shk_y * 0.4, 0.0)
		_stage_cam.fov = clampf(base_fov + idle_fov + _cine_fov_cur, 17.5, 42.0)
		_stage_cam.look_at_from_position(new_pos, new_look, Vector3.UP)

	# 2. Dynamic Mood Lighting (Rim energy surge + emotion/ultimate color tint + Key spotlight lift)
	if _stage_rim != null and is_instance_valid(_stage_rim) and _stage_rim.has_meta("base_color"):
		var bcol: Color = _stage_rim.get_meta("base_color")
		var bener: float = float(_stage_rim.get_meta("base_energy"))
		var idle_pulse := sin(_time * 1.1) * 0.08
		_stage_rim.light_color = bcol.lerp(_cine_rim_color, clampf(_cine_rim_k * 0.72, 0.0, 0.78))
		_stage_rim.light_energy = bener * (1.0 + idle_pulse + _cine_rim_boost * _cine_rim_k)

	if _stage_key != null and is_instance_valid(_stage_key) and _stage_key.has_meta("base_energy"):
		var kener: float = float(_stage_key.get_meta("base_energy"))
		_stage_key.light_energy = kener * (1.0 + _cine_key_boost * _cine_rim_k)


func _fire_humanoid_oneshot(clip_name: String, dur: float, dramatic: bool = false) -> void:
	if _anim_tree == null or _action_anim_node == null or not _humanoid_avail_clips.has(clip_name):
		return
	_action_anim_node.animation = StringName(clip_name)
	_anim_tree.set("parameters/ActionTimeScale/scale", 1.12 if dramatic else 1.0)
	_anim_tree.set("parameters/ActionOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	var clip_len := dur
	if _anim_player != null and _anim_player.has_animation(clip_name):
		var anim := _anim_player.get_animation(clip_name)
		if anim != null and anim.length > 0.2:
			clip_len = maxf(dur, anim.length)
	_hum_action_dur = maxf(0.6, clip_len)
	_hum_action_timer = 0.0
	_hum_action_dramatic = dramatic


## Public helper: play any retargeted custom mocap clip loaded into the Humanoid library!
func play_humanoid_clip(clip_name: String, duration: float = 2.0) -> bool:
	if not _is_humanoid_hero or not _humanoid_avail_clips.has(clip_name):
		return false
	_fire_humanoid_oneshot(clip_name, duration)
	return true


func _update_humanoid_live_layer(delta: float) -> void:
	# 1. Track OneShot action timer, cinematic TimeScale pacing & spontaneous Lobby/Home living fidgets
	if _hum_action_dur > 0.0:
		_hum_action_timer += delta
		# Hollywood/Hoyoverse Action Pacing on Ultimates & dramatic expressions:
		# snappy burst into pose (1.12x) -> subtle climax slow-mo savor (0.84x) -> silky recovery (1.02x)
		if _anim_tree != null and _hum_action_dramatic:
			var u := clampf(_hum_action_timer / maxf(0.2, _hum_action_dur), 0.0, 1.0)
			var ts := 1.0
			if u < 0.24:
				ts = lerpf(1.14, 1.04, u / 0.24)
			elif u < 0.58:
				var p := sin(((u - 0.24) / 0.34) * PI)
				ts = lerpf(1.02, 0.84, p)
			else:
				ts = 1.02
			_anim_tree.set("parameters/ActionTimeScale/scale", ts)
		if _hum_action_timer >= _hum_action_dur:
			_hum_action_dur = 0.0
			_hum_action_timer = 0.0
			_hum_action_dramatic = false
			if _anim_tree != null:
				_anim_tree.set("parameters/ActionTimeScale/scale", 1.0)
			_fan_vis_target = 0.0 if (character_id == 2 and posmod(_stance_idx, 3) == 2) else 1.0
			_fan_open_target = 1.0
			_fidget_cooldown = randf_range(7.0, 11.5)
	elif enable_auto_fidget:
		_fidget_cooldown -= delta
		if _fidget_cooldown <= 0.0:
			_fidget_cooldown = randf_range(8.5, 13.0)
			var pool := ["smug", "think", "happy"]
			var pick: String = pool[randi() % pool.size()]
			play_expression(pick, randi() % 3, 1.85)

	# 2. Smooth Prop Summon/Stow + Speed-Reactive Particle Trails (Hero 2 Fan + Universal Props for all 9 heroes!)
	_fan_vis_cur = lerpf(_fan_vis_cur, _fan_vis_target, minf(1.0, delta * 9.0))
	_fan_open_cur = lerpf(_fan_open_cur, _fan_open_target, minf(1.0, delta * 7.5))
	var v_sc_smooth := smoothstep(0.0, 1.0, _fan_vis_cur)

	if _prop_fan_node != null and is_instance_valid(_prop_fan_node):
		_prop_fan_node.visible = _fan_vis_cur > 0.04
		if _prop_fan_node.visible:
			var flutter := sin(_time * 2.4) * 0.022
			_prop_fan_node.scale = Vector3(
				0.92 * clampf(_fan_open_cur + flutter, 0.20, 1.12) * v_sc_smooth,
				0.92 * v_sc_smooth,
				0.92 * v_sc_smooth
			)
		if _fan_trail_fx != null and is_instance_valid(_fan_trail_fx):
			var cur_tip := _fan_trail_fx.global_position
			var tip_spd := 0.0
			if _fan_tip_has_prev and delta > 0.0001:
				tip_spd = cur_tip.distance_to(_fan_tip_prev_pos) / delta
			_fan_tip_prev_pos = cur_tip
			_fan_tip_has_prev = true
			_fan_trail_fx.emitting = _prop_fan_node.visible and _fan_vis_cur > 0.65 and tip_spd > 0.72

	for pi in range(_prop_nodes.size()):
		var pn := _prop_nodes[pi]
		if pn == null or not is_instance_valid(pn):
			continue
		pn.visible = _fan_vis_cur > 0.04
		if pn.visible:
			pn.scale = Vector3.ONE * (_prop_base_scales[pi] * v_sc_smooth)
		if pi < _prop_trails.size():
			var fx := _prop_trails[pi]
			if fx != null and is_instance_valid(fx):
				var cur_p := fx.global_position
				var spd := 0.0
				if _prop_trail_has_prev[pi] and delta > 0.0001:
					spd = cur_p.distance_to(_prop_trail_prev_pos[pi]) / delta
				_prop_trail_prev_pos[pi] = cur_p
				_prop_trail_has_prev[pi] = true
				var always_on: bool = _prop_trail_always[pi]
				fx.emitting = pn.visible and _fan_vis_cur > 0.65 and (always_on or spd > _prop_trail_thresh[pi])

	# 2b. Direction A: Live Action Camera Rig & Dynamic Mood Lighting
	_update_cinematic_stage(delta)

	# 3. Spontaneous Living Eye-Saccades + 3-Tier Lead-and-Follow Gaze (Head -> Neck -> UpperChest) + Breathing
	var yaw_vel := 0.0
	if delta > 0.0001:
		yaw_vel = wrapf(rotation.y - _prev_rig_yaw, -PI, PI) / delta
	_prev_rig_yaw = rotation.y

	_hum_saccade_timer -= delta
	if _hum_saccade_timer <= 0.0:
		_hum_saccade_timer = randf_range(1.4, 3.1)
		_hum_saccade_yaw = randf_range(-2.8, 2.8)
		_hum_saccade_pitch = randf_range(-1.4, 1.4)

	var speaking := AudioManager.is_char_speaking(character_id)
	var voice_amp := 0.0
	if speaking:
		_speak_phase += delta * 14.5
		var vbus := AudioServer.get_bus_index("Voice")
		var db := -60.0
		if vbus >= 0:
			db = maxf(
				AudioServer.get_bus_peak_volume_left_db(vbus, 0),
				AudioServer.get_bus_peak_volume_right_db(vbus, 0)
			)
		var bus_norm := clampf((db + 42.0) / 34.0, 0.0, 1.0)
		var syl := 0.30 + 0.70 * absf(sin(_speak_phase) * cos(_speak_phase * 0.41 + 0.6))
		voice_amp = bus_norm if bus_norm > 0.06 else (syl * 0.62)
	_hum_lip_open = lerpf(_hum_lip_open, voice_amp, minf(1.0, delta * (22.0 if voice_amp > _hum_lip_open else 12.0)))

	if _live_modifier != null and is_instance_valid(_live_modifier):
		var gaze_w := 0.24 if _hum_action_dur > 0.0 else 1.0
		var rig_yaw_deg := rad_to_deg(wrapf(rotation.y, -PI, PI))
		var counter_yaw := clampf(-rig_yaw_deg * 0.45, -24.0, 24.0) if absf(rig_yaw_deg) < 62.0 else 0.0
		var ambient_gaze_yaw := (sin(_time * 0.52) * 3.2 + _hum_saccade_yaw + counter_yaw + _gaze_yaw) * gaze_w
		var ambient_gaze_pitch := (sin(_time * 0.40 + 0.7) * 1.6 + _hum_saccade_pitch + _gaze_pitch) * gaze_w
		var breath_w := 0.45 if _hum_action_dur > 0.0 else 1.0
		_live_modifier.feed_live_state(delta, ambient_gaze_yaw, ambient_gaze_pitch, yaw_vel, _time, breath_w, _hum_lip_open)

	# 3b. Dynamic Macau VIP Lounge Breeze + Cinematic Action Wind Gusts on native SpringBoneSimulator3D!
	if _spring_sim != null and is_instance_valid(_spring_sim):
		if _spring_gust_strength > 0.005:
			_spring_gust_strength = maxf(0.0, _spring_gust_strength * exp(-delta * 2.1))
		var swell := 0.65 + 0.35 * sin(_time * 0.45)
		var breeze := Vector3(
			(sin(_time * 1.18) * 0.20 + sin(_time * 2.75) * 0.07) * swell,
			sin(_time * 1.6) * 0.03,
			(cos(_time * 0.85) * 0.16 + sin(_time * 1.95) * 0.05) * swell
		)
		_spring_sim.set_external_force(breeze + _spring_gust_dir * _spring_gust_strength)

	# 4. Asymmetric Realistic Human Auto-Blink (60ms fast shut -> 150ms soft open + 20% double-blink)
	#    + Live Audio-Driven Voice Lip-Sync on MouthOpen & subtle BrowUp!
	if _face_mesh != null and is_instance_valid(_face_mesh):
		if _bs_indices.has("Blink_L") and _bs_indices.has("Blink_R"):
			var idx_l: int = int(_bs_indices["Blink_L"])
			var idx_r: int = int(_bs_indices["Blink_R"])
			var anim_bl := _face_mesh.get_blend_shape_value(idx_l)
			var anim_br := _face_mesh.get_blend_shape_value(idx_r)
			if _hum_blink_phase >= 0.0:
				_hum_blink_phase += delta * 4.8  # ~210ms total human blink
				if _hum_blink_phase >= 1.0:
					_hum_blink_phase = -1.0
					if _hum_double_blink:
						_hum_double_blink = false
						_hum_blink_timer = randf_range(0.08, 0.16)
					else:
						_hum_double_blink = randf() < 0.22
						_hum_blink_timer = randf_range(2.6, 5.2)
				else:
					# Asymmetric human eyelid velocity: fast snap shut (0..0.28), silky soft open (0.28..1.0)!
					var bv: float
					if _hum_blink_phase < 0.28:
						var t_in := _hum_blink_phase / 0.28
						bv = (1.0 - pow(1.0 - t_in, 2.2)) * 0.94
					else:
						var t_out := (_hum_blink_phase - 0.28) / 0.72
						bv = pow(1.0 - t_out, 1.8) * 0.94
					if anim_bl < 0.12 and anim_br < 0.12:
						_face_mesh.set_blend_shape_value(idx_l, maxf(anim_bl, bv))
						_face_mesh.set_blend_shape_value(idx_r, maxf(anim_br, bv))
			else:
				_hum_blink_timer -= delta
				if _hum_blink_timer <= 0.0:
					_hum_blink_phase = 0.0

		if _hum_lip_open > 0.02 and _bs_indices.has("MouthOpen"):
			var idx_m: int = int(_bs_indices["MouthOpen"])
			var cur_m := _face_mesh.get_blend_shape_value(idx_m)
			_face_mesh.set_blend_shape_value(idx_m, clampf(maxf(cur_m, _hum_lip_open * 0.72), 0.0, 0.85))
			if _bs_indices.has("BrowUp"):
				var idx_b: int = int(_bs_indices["BrowUp"])
				var cur_b := _face_mesh.get_blend_shape_value(idx_b)
				_face_mesh.set_blend_shape_value(idx_b, clampf(maxf(cur_b, _hum_lip_open * 0.18), 0.0, 0.95))

	# 5. Direction B: Independent Fast-Darting 3D Wet-Eye Catchlights (dart ahead of Head turns + auto-hide on blinks!)
	if _eye_catch_l != null and _eye_catch_r != null:
		var dart_tx := clampf((_hum_saccade_yaw + _gaze_yaw * 0.35) * 0.00068, -0.0042, 0.0042)
		var dart_ty := clampf((-_hum_saccade_pitch - _gaze_pitch * 0.30) * 0.00055, -0.0022, 0.0022)
		_eye_dart_x = lerpf(_eye_dart_x, dart_tx, minf(1.0, delta * 18.0))
		_eye_dart_y = lerpf(_eye_dart_y, dart_ty, minf(1.0, delta * 18.0))
		var bl_l := 0.0
		var bl_r := 0.0
		if _face_mesh != null and is_instance_valid(_face_mesh):
			if _bs_indices.has("Blink_L"):
				bl_l = _face_mesh.get_blend_shape_value(int(_bs_indices["Blink_L"]))
			if _bs_indices.has("Blink_R"):
				bl_r = _face_mesh.get_blend_shape_value(int(_bs_indices["Blink_R"]))
		var shimmer := 0.88 + 0.12 * sin(_time * 3.1) + _cine_rim_k * 0.25
		var a_l := _eye_catch_base_alpha * shimmer * clampf(1.0 - bl_l * 1.65, 0.0, 1.0)
		var a_r := _eye_catch_base_alpha * shimmer * clampf(1.0 - bl_r * 1.65, 0.0, 1.0)
		_eye_catch_l.position = Vector3(_eye_dart_x, _eye_catch_base_y + _eye_dart_y, 0.003)
		_eye_catch_r.position = Vector3(_eye_dart_x, _eye_catch_base_y + _eye_dart_y, 0.003)
		_eye_catch_l.visible = a_l > 0.03
		_eye_catch_r.visible = a_r > 0.03
		if _eye_catch_l.visible and _eye_catch_l.material_override is StandardMaterial3D:
			(_eye_catch_l.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.98, 0.94, a_l)
		if _eye_catch_r.visible and _eye_catch_r.material_override is StandardMaterial3D:
			(_eye_catch_r.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.98, 0.94, a_r)


## Post-AnimationTree SkeletonModifier3D: applies 3-tier Lead-and-Follow Gaze Look-At
## (Head leads fast -> Neck eases in -> UpperChest subtly follows), continuous organic thoracic
## breathing + shoulder micro-poise, and conversational head emphasis while speaking!
class _HumanoidLiveModifier extends SkeletonModifier3D:
	var _idx_spine: int = -1
	var _idx_chest: int = -1
	var _idx_uchest: int = -1
	var _idx_neck: int = -1
	var _idx_head: int = -1
	var _idx_sh_l: int = -1
	var _idx_sh_r: int = -1
	# Direction B: Forearm & Upper-Arm Twist Bone Solver indices + rest poses
	var _idx_ua_l: int = -1
	var _idx_ua_tw_l: int = -1
	var _idx_la_tw_l: int = -1
	var _idx_hand_l: int = -1
	var _idx_ua_r: int = -1
	var _idx_ua_tw_r: int = -1
	var _idx_la_tw_r: int = -1
	var _idx_hand_r: int = -1
	var _rest_ua_l: Quaternion = Quaternion.IDENTITY
	var _rest_ua_tw_l: Quaternion = Quaternion.IDENTITY
	var _rest_la_tw_l: Quaternion = Quaternion.IDENTITY
	var _rest_hand_l: Quaternion = Quaternion.IDENTITY
	var _rest_ua_r: Quaternion = Quaternion.IDENTITY
	var _rest_ua_tw_r: Quaternion = Quaternion.IDENTITY
	var _rest_la_tw_r: Quaternion = Quaternion.IDENTITY
	var _rest_hand_r: Quaternion = Quaternion.IDENTITY
	var _sec_indices: Array[int] = []
	var use_native_spring: bool = false
	var _head_yaw: float = 0.0
	var _neck_yaw: float = 0.0
	var _chest_yaw: float = 0.0
	var _head_pitch: float = 0.0
	var _neck_pitch: float = 0.0
	var _breath_w: float = 1.0
	var _voice_amp: float = 0.0
	var _sway_angle: float = 0.0
	var _sway_vel: float = 0.0
	var _sway_pitch: float = 0.0
	var _time: float = 0.0

	func setup(bone_indices: Dictionary, bone_rest_quats: Dictionary = {}) -> void:
		_idx_spine = int(bone_indices.get("Spine", -1))
		_idx_chest = int(bone_indices.get("Chest", -1))
		_idx_uchest = int(bone_indices.get("UpperChest", -1))
		_idx_neck = int(bone_indices.get("Neck", -1))
		_idx_head = int(bone_indices.get("Head", -1))
		_idx_sh_l = int(bone_indices.get("LeftShoulder", -1))
		_idx_sh_r = int(bone_indices.get("RightShoulder", -1))
		_idx_ua_l = int(bone_indices.get("LeftUpperArm", -1))
		_idx_ua_tw_l = int(bone_indices.get("LeftUpperArmTwist", -1))
		_idx_la_tw_l = int(bone_indices.get("LeftLowerArmTwist", -1))
		_idx_hand_l = int(bone_indices.get("LeftHand", -1))
		_idx_ua_r = int(bone_indices.get("RightUpperArm", -1))
		_idx_ua_tw_r = int(bone_indices.get("RightUpperArmTwist", -1))
		_idx_la_tw_r = int(bone_indices.get("RightLowerArmTwist", -1))
		_idx_hand_r = int(bone_indices.get("RightHand", -1))
		_rest_ua_l = bone_rest_quats.get("LeftUpperArm", Quaternion.IDENTITY)
		_rest_ua_tw_l = bone_rest_quats.get("LeftUpperArmTwist", Quaternion.IDENTITY)
		_rest_la_tw_l = bone_rest_quats.get("LeftLowerArmTwist", Quaternion.IDENTITY)
		_rest_hand_l = bone_rest_quats.get("LeftHand", Quaternion.IDENTITY)
		_rest_ua_r = bone_rest_quats.get("RightUpperArm", Quaternion.IDENTITY)
		_rest_ua_tw_r = bone_rest_quats.get("RightUpperArmTwist", Quaternion.IDENTITY)
		_rest_la_tw_r = bone_rest_quats.get("RightLowerArmTwist", Quaternion.IDENTITY)
		_rest_hand_r = bone_rest_quats.get("RightHand", Quaternion.IDENTITY)
		_sec_indices.clear()
		for bname in ["HairLockR", "EarringL", "EarringR"]:
			if bone_indices.has(bname):
				_sec_indices.append(int(bone_indices[bname]))

	static func _extract_twist_y(q: Quaternion) -> Quaternion:
		var t := Quaternion(0.0, q.y, 0.0, q.w)
		if t.length_squared() < 0.000001:
			return Quaternion.IDENTITY
		t = t.normalized()
		if t.w < 0.0:
			t = -t
		return t

	func feed_live_state(
		delta: float, target_yaw: float, target_pitch: float, yaw_vel: float,
		t: float, breath_weight: float = 1.0, voice_amp: float = 0.0
	) -> void:
		_time = t
		_breath_w = lerpf(_breath_w, breath_weight, minf(1.0, delta * 4.0))
		_voice_amp = voice_amp
		# 3-Tier Lead-and-Follow: Head snaps smoothly first (9.5), Neck catches up second (5.2), Chest third (2.5)!
		_head_yaw = lerpf(_head_yaw, target_yaw, minf(1.0, delta * 9.5))
		_neck_yaw = lerpf(_neck_yaw, target_yaw, minf(1.0, delta * 5.2))
		_chest_yaw = lerpf(_chest_yaw, target_yaw, minf(1.0, delta * 2.5))
		_head_pitch = lerpf(_head_pitch, target_pitch, minf(1.0, delta * 8.5))
		_neck_pitch = lerpf(_neck_pitch, target_pitch, minf(1.0, delta * 4.8))
		# Fallback spring-damper pendulum
		var force := clampf(-yaw_vel * 5.2, -26.0, 26.0) + sin(t * 2.1) * 1.4
		var acc := force - 42.0 * _sway_angle - 5.8 * _sway_vel
		_sway_vel += acc * minf(delta, 0.05)
		_sway_angle = clampf(_sway_angle + _sway_vel * minf(delta, 0.05), -24.0, 24.0)
		_sway_pitch = sin(t * 1.65 + 0.5) * 2.5

	func _process_modification() -> void:
		var skel := get_skeleton()
		if skel == null:
			return
		# 1. Always-on organic thoracic breathing & subtle clavicle rise/fall
		var br := sin(_time * 1.65) * _breath_w
		var br_slow := sin(_time * 0.72 + 0.9) * _breath_w
		if _idx_spine >= 0:
			var q_sp := skel.get_bone_pose_rotation(_idx_spine)
			skel.set_bone_pose_rotation(_idx_spine, q_sp * Quaternion.from_euler(Vector3(deg_to_rad(br * 0.45), 0.0, deg_to_rad(br_slow * 0.35))))
		if _idx_chest >= 0:
			var q_ch := skel.get_bone_pose_rotation(_idx_chest)
			skel.set_bone_pose_rotation(_idx_chest, q_ch * Quaternion.from_euler(Vector3(deg_to_rad(-br * 0.75), 0.0, 0.0)))
		if _idx_uchest >= 0:
			var q_uc := skel.get_bone_pose_rotation(_idx_uchest)
			var add_uc := Quaternion.from_euler(Vector3(
				deg_to_rad(-br * 0.65),
				deg_to_rad(_chest_yaw * 0.18),
				deg_to_rad(-br_slow * 0.25)
			))
			skel.set_bone_pose_rotation(_idx_uchest, q_uc * add_uc)
		if _idx_sh_l >= 0:
			var q_sl := skel.get_bone_pose_rotation(_idx_sh_l)
			skel.set_bone_pose_rotation(_idx_sh_l, q_sl * Quaternion.from_euler(Vector3(0.0, 0.0, deg_to_rad(br * 0.85))))
		if _idx_sh_r >= 0:
			var q_sr := skel.get_bone_pose_rotation(_idx_sh_r)
			skel.set_bone_pose_rotation(_idx_sh_r, q_sr * Quaternion.from_euler(Vector3(0.0, 0.0, deg_to_rad(-br * 0.85))))

		# 2. Lead-and-Follow Gaze + conversational speaking micro-nod
		var speak_nod := sin(_time * 8.5) * _voice_amp * 2.2
		if _idx_neck >= 0:
			var q_n := skel.get_bone_pose_rotation(_idx_neck)
			var add_n := Quaternion.from_euler(Vector3(
				deg_to_rad(_neck_pitch * 0.35 + speak_nod * 0.35),
				deg_to_rad(_neck_yaw * 0.32),
				0.0
			))
			skel.set_bone_pose_rotation(_idx_neck, q_n * add_n)
		if _idx_head >= 0:
			var q_h := skel.get_bone_pose_rotation(_idx_head)
			var add_h := Quaternion.from_euler(Vector3(
				deg_to_rad(_head_pitch * 0.65 + speak_nod * 0.65),
				deg_to_rad(_head_yaw * 0.56),
				deg_to_rad(_head_yaw * 0.08)
			))
			skel.set_bone_pose_rotation(_idx_head, q_h * add_h)

		# 3. Direction B: Live Forearm Axial Twist Distribution (eliminates wrist/sleeve candy-wrapper pinching!)
		# Clamped cleanly to ±55° so extreme hand flips never invert; UpperArmTwist rides smoothly with UpperArm (zero bare-shoulder seam!)
		if _idx_la_tw_l >= 0 and _idx_hand_l >= 0:
			var q_hl := _rest_hand_l.inverse() * skel.get_bone_pose_rotation(_idx_hand_l)
			var tw_hl := _extract_twist_y(q_hl)
			var ang_l := clampf(2.0 * atan2(tw_hl.y, tw_hl.w), deg_to_rad(-55.0), deg_to_rad(55.0))
			skel.set_bone_pose_rotation(_idx_la_tw_l, _rest_la_tw_l * Quaternion(Vector3.UP, ang_l * 0.52))
		if _idx_la_tw_r >= 0 and _idx_hand_r >= 0:
			var q_hr := _rest_hand_r.inverse() * skel.get_bone_pose_rotation(_idx_hand_r)
			var tw_hr := _extract_twist_y(q_hr)
			var ang_r := clampf(2.0 * atan2(tw_hr.y, tw_hr.w), deg_to_rad(-55.0), deg_to_rad(55.0))
			skel.set_bone_pose_rotation(_idx_la_tw_r, _rest_la_tw_r * Quaternion(Vector3.UP, ang_r * 0.52))
		if _idx_ua_tw_l >= 0:
			skel.set_bone_pose_rotation(_idx_ua_tw_l, _rest_ua_tw_l)
		if _idx_ua_tw_r >= 0:
			skel.set_bone_pose_rotation(_idx_ua_tw_r, _rest_ua_tw_r)

		# Fallback procedural sway ONLY if native SpringBoneSimulator3D is not active
		if not use_native_spring:
			for i in range(_sec_indices.size()):
				var bidx := _sec_indices[i]
				var q_s := skel.get_bone_pose_rotation(bidx)
				var phase := float(i) * 0.65
				var add_s := Quaternion.from_euler(Vector3(
					deg_to_rad(_sway_pitch + sin(_time * 2.3 + phase) * 1.6),
					0.0,
					deg_to_rad(_sway_angle * (1.15 if i == 0 else 0.95))
				))
				skel.set_bone_pose_rotation(bidx, q_s * add_s)

class_name HeroCutInStage
extends Control

## Full-Screen 3D Character Cut-In Stage (faithful & upgraded port of cutin.ts + abilities.ts):
## - Queued cinematic playback so "开牌！" -> Winner Cut-In -> Money Explosion -> "恭喜发财" play smoothly!
## - Full-screen / diagonal-band comic panel wipe with character Macau neon night palette,
##   animated racing neon beams, radial speedlines, halftone vignette, giant calligraphy watermark & ink borders
## - Live 3D Hero + 1.32x glowing Spirit Stand behind hero + dramatic camera dolly & roll + eye glint flash
## - ALL 9 Character-Specific Real 3D Abilities (0..7 + 99 Chief Dealer):
##   0 龙哥: 3D Coiling Golden Dragon (28 glowing segments + horned jaw head) + bursting chips & bills!
##   1 刃  : Katana Crimson/Indigo Ink Slash Arcs + flying ink drops & chips!
##   2 蝶姐: Blood Butterfly Tornado (3D flapping wing.png butterflies) + crimson sparks!
##   3 红玫: Rose Petal & Gunfire Tracer Barrage (golden bullet streaks, swirling petals, chips & bills!)
##   4 莉莎: Orbiting 3D Playing Cards Vortex (spinning card_back.png cards) + golden rings!
##   5 白石: Night Sakura Petal Storm + Ice-Blue Neon Orbit + chips & bills!
##   6 浅田美: Flying Resume Sheets + Red-Pen Neon Slashes + Amber Sparks + chips & bills!
##   7 银成文: Cold Nocturnal Rain Streaks + Quiet Ice-Cyan Ripple Rings + Silver Sparks + chips & bills!
##   99 荷官: Macau Spotlight Glam (golden god-rays + sparkling 3D gold coins + starburst!)
## - Giant slam-in gold-stroke calligraphy titles (Move Name / Caption / Player / rolling +Amount / ゴゴゴゴ)

## Dual-track Cut-In switch:
## - ENABLE_VIDEO_CUTIN = true enables video cut-ins globally;
## - VIDEO_CUTIN_HEROES opts in specific pilot heroes (e.g. Hero 2 蝶姐): if `hero_2_ult.ogv` exists,
##   plays the cinematic AI I2V video seamlessly; otherwise auto-falls back to the live 3D Humanoid stage!
const ENABLE_VIDEO_CUTIN: bool = false
const VIDEO_CUTIN_HEROES: Array[int] = [2]

signal shake_requested(strength: float)
signal cutin_finished(meta: Dictionary)
signal queue_drained()

const PALETTES := {
	0: {
		"win": {"b0": Color("#1a0306"), "b1": Color("#6e0a12"), "na": Color("#ffcf3a"), "nb": Color("#ff2a3c"), "ink": Color("#0a0102")},
		"allin": {"b0": Color("#ff7a1a"), "b1": Color("#ffe14d"), "na": Color("#c8102e"), "nb": Color("#ffffff"), "ink": Color("#1a0204")},
	},
	1: {
		"win": {"b0": Color("#05071a"), "b1": Color("#1a2470"), "na": Color("#e0162f"), "nb": Color("#6a84ff"), "ink": Color("#020308")},
		"allin": {"b0": Color("#5a0614"), "b1": Color("#e0162f"), "na": Color("#6a84ff"), "nb": Color("#ffffff"), "ink": Color("#05071a")},
	},
	2: {
		"win": {"b0": Color("#14010a"), "b1": Color("#5a0618"), "na": Color("#ff2a4c"), "nb": Color("#ffcf3a"), "ink": Color("#080104")},
		"allin": {"b0": Color("#c8102e"), "b1": Color("#ffcf3a"), "na": Color("#14010a"), "nb": Color("#ffffff"), "ink": Color("#14010a")},
	},
	3: {
		"win": {"b0": Color("#1a0104"), "b1": Color("#8a0a16"), "na": Color("#ffd34d"), "nb": Color("#ff2a3c"), "ink": Color("#0a0002")},
		"allin": {"b0": Color("#ff2a3c"), "b1": Color("#ffcf3a"), "na": Color("#1a0104"), "nb": Color("#ffffff"), "ink": Color("#1a0104")},
	},
	4: {
		"win": {"b0": Color("#12010a"), "b1": Color("#6a0820"), "na": Color("#ffd34d"), "nb": Color("#ff4d6d"), "ink": Color("#060104")},
		"allin": {"b0": Color("#e8243f"), "b1": Color("#fff1b0"), "na": Color("#12010a"), "nb": Color("#ffffff"), "ink": Color("#12010a")},
	},
	5: {
		"win": {"b0": Color("#070b1c"), "b1": Color("#1e3570"), "na": Color("#ff4d7d"), "nb": Color("#8fb4ff"), "ink": Color("#040712")},
		"allin": {"b0": Color("#243c7a"), "b1": Color("#ff4d7d"), "na": Color("#ffe5ee"), "nb": Color("#ffffff"), "ink": Color("#090e22")},
	},
	6: {
		"win": {"b0": Color("#1e0412"), "b1": Color("#7e1428"), "na": Color("#ff3b8d"), "nb": Color("#ff9e3d"), "ink": Color("#12020a")},
		"allin": {"b0": Color("#7e1428"), "b1": Color("#ff3b8d"), "na": Color("#ffe29a"), "nb": Color("#ffffff"), "ink": Color("#200614")},
	},
	7: {
		"win": {"b0": Color("#070d14"), "b1": Color("#162838"), "na": Color("#5fa8c4"), "nb": Color("#dce7f2"), "ink": Color("#04080e")},
		"allin": {"b0": Color("#1d3548"), "b1": Color("#5fa8c4"), "na": Color("#dce7f2"), "nb": Color("#ffffff"), "ink": Color("#0b1018")},
	},
	99: {
		"win": {"b0": Color("#140106"), "b1": Color("#5a0a18"), "na": Color("#ffcf3a"), "nb": Color("#ff4d6d"), "ink": Color("#080102")},
		"allin": {"b0": Color("#140106"), "b1": Color("#5a0a18"), "na": Color("#ffcf3a"), "nb": Color("#ff4d6d"), "ink": Color("#080102")},
	},
}

var _panel_bg: _CutInBgCanvas
var _video_clip: Control
var _video_bg: ColorRect
var _video_player: VideoStreamPlayer
var _video_cache: Dictionary = {}
var _video_mode: bool = false
var _video_done: bool = false
var _video_tex_sized: bool = false
var _video_fade_start: float = -1.0
var _min_video_dur: float = 1.6
var _vpc: Control
var _vp: SubViewport
var _cam: Camera3D
var _rim: OmniLight3D
var _hero_rig: HeroRig3D
var _spirit_rig: HeroRig3D
var _ability_root: Node3D
var _eye_streak: MeshInstance3D

var _overlay_canvas: _CutInOverlayCanvas
var _title_ribbon: PanelContainer
var _titles_box: VBoxContainer
var _title_sub: Label
var _title_main: Label
var _title_cap: Label
var _title_amt: Label
var _flash_rect: ColorRect

var _queue: Array[Dictionary] = []
var _playing: bool = false
var _transitioning: bool = false
var _cur: Dictionary = {}
var _t: float = 0.0
var _dur: float = 2.0
var _voice_char: int = -1
var _band_mode: bool = false
var _ability_parts: Array[Dictionary] = []
var _dragon_segs: Array[MeshInstance3D] = []
var _dragon_head: Node3D = null
var _roared: bool = false
var _flashed: bool = false
var _titled: bool = false
var _amount_shown: int = 0

var _bill_tex: Texture2D
var _wing_tex: Texture2D
var _card_tex: Texture2D
var _chip_tex: Texture2D


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_bill_tex = load("res://assets/textures/bill.png") as Texture2D
	_wing_tex = load("res://assets/textures/wing.png") as Texture2D
	_card_tex = load("res://assets/textures/card_back.png") as Texture2D
	_chip_tex = load("res://assets/textures/chip.png") as Texture2D
	_build_ui()


func _build_ui() -> void:
	# 1. Fullscreen / Diagonal-band Macau Comic Background Canvas
	_panel_bg = _CutInBgCanvas.new()
	_panel_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel_bg)

	# 1.5. Fullscreen Pre-Rendered Cut-In Video Layer (Cover aspect-fill; auto-fallback to 3D when absent)
	_video_clip = Control.new()
	_video_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_clip.clip_contents = true
	_video_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_clip.visible = false
	_video_clip.resized.connect(_layout_video_cover)
	add_child(_video_clip)

	_video_bg = ColorRect.new()
	_video_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_bg.color = Color("#0a0205")
	_video_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_clip.add_child(_video_bg)

	_video_player = VideoStreamPlayer.new()
	_video_player.expand = true
	_video_player.autoplay = false
	_video_player.loop = false
	_video_player.volume_db = -80.0
	_video_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_player.finished.connect(_on_video_finished)
	_video_clip.add_child(_video_player)

	# 2. Live 3D Hero + Spirit Stand + Character Signature Ability HiDPI SubViewport
	var cut_bundle := HeroRig3D.create_hidpi_viewport(self, true, Viewport.MSAA_2X, false)
	_vpc = cut_bundle["display"] as Control
	_vp = cut_bundle["viewport"] as SubViewport
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

	var rig_info := HeroRig3D.setup_cinematic_stage(
		_vp,
		UiTheme.GOLD,
		Vector3(0.0, 1.38, 3.6),
		Vector3(0.0, 1.32, 0.0),
		32.0
	)
	_cam = rig_info["camera"]
	_rim = rig_info["rim"]
	# CutInStage drives its own custom low-angle Dutch-roll dolly camera in _process;
	# clear base_pos metadata so HeroRig3D's idle camera rig never overrides it!
	_cam.remove_meta("base_pos")

	_spirit_rig = HeroRig3D.new()
	_spirit_rig.visible = false
	_vp.add_child(_spirit_rig)

	_hero_rig = HeroRig3D.new()
	_hero_rig.visible = false
	_vp.add_child(_hero_rig)

	_ability_root = Node3D.new()
	_vp.add_child(_ability_root)

	# Anime eye-flash horizontal laser glint
	_eye_streak = MeshInstance3D.new()
	var eq := QuadMesh.new()
	eq.size = Vector2(2.4, 0.08)
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	em.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	em.cull_mode = BaseMaterial3D.CULL_DISABLED
	em.albedo_color = Color("#fff4c8")
	_eye_streak.mesh = eq
	_eye_streak.material_override = em
	_eye_streak.visible = false
	_vp.add_child(_eye_streak)

	# 3. Comic Ink Border + Jitter SFX Overlay
	_overlay_canvas = _CutInOverlayCanvas.new()
	_overlay_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay_canvas)

	# 4. Bottom Floating Transparent Calligraphy Title Plaque (unobstructed view of the 3D hero!)
	_title_ribbon = PanelContainer.new()
	_title_ribbon.anchor_left = 0.04
	_title_ribbon.anchor_right = 0.96
	_title_ribbon.anchor_top = 0.78
	_title_ribbon.anchor_bottom = 0.97
	_title_ribbon.offset_left = 0.0
	_title_ribbon.offset_right = 0.0
	_title_ribbon.offset_top = 0.0
	_title_ribbon.offset_bottom = 0.0
	_title_ribbon.z_index = 20
	_title_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_ribbon.visible = false
	_title_ribbon.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(_title_ribbon)

	_titles_box = VBoxContainer.new()
	_titles_box.alignment = BoxContainer.ALIGNMENT_END
	_titles_box.add_theme_constant_override("separation", 1)
	_titles_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_ribbon.add_child(_titles_box)

	_title_sub = Label.new()
	_title_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_titles_box.add_child(_title_sub)

	_title_main = Label.new()
	_title_main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_titles_box.add_child(_title_main)

	_title_cap = Label.new()
	_title_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_titles_box.add_child(_title_cap)

	_title_amt = Label.new()
	_title_amt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_amt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_titles_box.add_child(_title_amt)

	# 5. Impact Flash layer
	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_rect.color = Color(1, 1, 1, 0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash_rect)


func is_playing_or_queued() -> bool:
	return _playing or _transitioning or not _queue.is_empty()


func trim_pending() -> void:
	_queue.clear()


func enqueue_cutin(opts: Dictionary) -> void:
	# opts: { character_id, kind ("allin"|"win"|"dealer"|"lose"), tier (1..4), player_name, caption, move_name,
	#         amount, voice_char, voice_cue, on_start (Callable), callback (Callable) }
	if _queue.size() >= 6:
		_queue.pop_front()
	_queue.append(opts)
	if not _playing and not _transitioning:
		_start_next()


func clear_all() -> void:
	_queue.clear()
	_stop_current(false)
	AudioManager.stop_all_voices()


func _start_next() -> void:
	if _queue.is_empty():
		_playing = false
		_voice_char = -1
		visible = false
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		queue_drained.emit()
		return
	_cur = _queue.pop_front()
	_playing = true
	_t = 0.0
	_roared = false
	_flashed = false
	_titled = false
	_amount_shown = int(_cur.get("amount", 0))

	var kind := str(_cur.get("kind", "win"))
	var dealer_mood := str(_cur.get("dealer_mood", "announce")) if kind == "dealer" else ""
	var cid := int(_cur.get("character_id", 0))
	if kind == "dealer":
		cid = Characters.DEALER_ID
	var tier := clampi(int(_cur.get("tier", 2)), 1, 4)
	var dealer_grand := (kind == "dealer" and dealer_mood == "fortune")
	_band_mode = ((kind == "dealer") and not dealer_grand) or (kind == "lose") or (kind == "win" and tier == 1)
	var base_dur := 1.95 if kind == "allin" else (
		(2.15 if dealer_grand else 1.55) if kind == "dealer" else (
			1.60 if kind == "lose" else float([1.65, 2.25, 2.75, 3.15][tier - 1])
		)
	)

	# Fire stage-specific start callback (e.g. Dealer animation, gong SFX, or shatter FX) right when THIS stage starts!
	var on_start_cb: Variant = _cur.get("on_start", null)
	if on_start_cb is Callable and (on_start_cb as Callable).is_valid():
		(on_start_cb as Callable).call()

	# Play this stage's exclusive voice (interrupting any lingering voice) and sync duration so voice finishes before next stage!
	var voice_dur := 0.0
	_voice_char = -1
	var v_cue := str(_cur.get("voice_cue", ""))
	if not v_cue.is_empty():
		var v_cid := int(_cur.get("voice_char", cid))
		var v_variant := int(_cur.get("voice_variant", -1))
		voice_dur = AudioManager.play_voice(v_cid, v_cue, 1.0, true, v_variant)
		if voice_dur > 0.0:
			_voice_char = v_cid
	_dur = maxf(base_dur, voice_dur + 0.22) if voice_dur > 0.0 else base_dur

	var pal: Dictionary
	if kind == "lose":
		pal = {
			"b0": Color("#080714"),
			"b1": Color("#2c0a18"),
			"na": Color("#ff3b5c"),
			"nb": Color("#7c90ff"),
			"ink": Color("#04040a"),
		}
	elif kind == "dealer":
		pal = _dealer_palette(dealer_mood)
	else:
		var p_entry: Dictionary = PALETTES.get(cid, PALETTES[0])
		pal = p_entry["allin" if kind == "allin" else "win"]
	var fighter := Characters.get_fighter(cid)

	_panel_bg.setup(pal, str(fighter["glyph"]), _band_mode)
	_overlay_canvas.setup(pal, _band_mode)

	# Dual-track Cut-In: check per-hero opt-in (or global flag) and gracefully fall back to 3D stage if absent
	var allow_video := ENABLE_VIDEO_CUTIN or (cid in VIDEO_CUTIN_HEROES)
	var video_path := _resolve_cutin_video_path(cid, kind, tier, dealer_mood) if allow_video else ""
	var vstream := _load_cutin_video(video_path) if not video_path.is_empty() else null
	_video_mode = (vstream != null)
	_video_done = false
	_video_tex_sized = false
	_video_fade_start = -1.0

	if _video_mode:
		_clear_ability()
		_hero_rig.visible = false
		_spirit_rig.visible = false
		_eye_streak.visible = false
		_panel_bg.visible = false
		_vpc.visible = false
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

		_min_video_dur = maxf(1.45, voice_dur + 0.18)
		_dur = maxf(6.5, voice_dur + 0.6)
		_video_clip.visible = true
		_video_clip.modulate.a = 1.0
		_video_bg.color = pal["ink"]
		_video_player.stop()
		_video_player.stream = vstream
		_layout_video_cover()
		_video_player.play()
	else:
		_video_player.stop()
		_video_clip.visible = false
		_panel_bg.visible = true
		_vpc.visible = true

		# Load 3D Hero + Spirit Stand (for full-screen cut-ins)
		_hero_rig.enable_auto_fidget = false
		_hero_rig.load_hero(cid)
		_hero_rig.visible = true
		_hero_rig.position = Vector3(0.0, 0.0, 0.0)
		_hero_rig.scale = Vector3.ONE
		var ult_variant := (randi() % 3) if kind == "allin" else clampi(tier - 2, 0, 2)
		var pose_name := "allin" if kind == "allin" else ("celebrate" if kind == "dealer" else ("gasp" if kind == "lose" else ("win2" if tier == 2 else "win")))
		if kind == "dealer":
			match dealer_mood:
				"fortune":
					_hero_rig.play_action("excited", _dur)
				"wink":
					_hero_rig.play_action("kiss" if randf() < 0.35 else "wink", _dur)
				"win", "split":
					_hero_rig.play_action("celebrate", _dur)
				"consolation", "bust_consolation":
					_hero_rig.play_action("pity", _dur)
				_:
					_hero_rig.play_action("announce", _dur)
		elif kind == "lose":
			_hero_rig.play_action("gasp", _dur)
		else:
			_hero_rig.play_ultimate(ult_variant, _dur)

		if not _band_mode:
			_spirit_rig.enable_auto_fidget = false
			_spirit_rig.load_hero(cid)
			_spirit_rig.visible = true
			_spirit_rig.position = Vector3(0.0, -0.22, -0.95)
			_spirit_rig.scale = Vector3.ONE * 1.32
			if kind == "dealer" and dealer_mood == "fortune":
				_spirit_rig.play_action("excited", _dur)
			elif kind == "dealer" or kind == "lose":
				_spirit_rig.play_action(pose_name, _dur)
			else:
				_spirit_rig.play_ultimate(ult_variant, _dur)
			_tint_spirit(_spirit_rig, pal["na"])
		else:
			_spirit_rig.visible = false

		_rim.light_color = pal["na"]
		if kind == "lose":
			_build_lose_shatter_ability(pal)
		elif kind == "dealer":
			_build_dealer_mood_ability(dealer_mood, pal)
		else:
			_build_signature_ability(cid, pal, tier)
			AudioManager.play_hero_sfx(cid, -1.5 if _band_mode else 0.5)

	_setup_titles(fighter, pal, kind, tier, dealer_mood)

	visible = true
	_title_ribbon.visible = false
	if not _video_mode:
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var is_dealer_soft := (kind == "dealer" and dealer_mood in ["consolation", "bust_consolation"])
	shake_requested.emit(
		3.0 if is_dealer_soft else (
			12.0 if (kind == "allin" or tier >= 3 or dealer_grand) else (8.0 if kind == "lose" else 5.5)
		)
	)
	var flash_col := Color(0.32, 0.42, 0.78, 0.28) if is_dealer_soft else (
		Color(0.65, 0.12, 0.22, 0.55) if kind == "lose" else Color(1, 0.96, 0.85, 0.65)
	)
	_trigger_flash(flash_col, 0.14)


func _tint_spirit(node: Node, col: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			var sm := StandardMaterial3D.new()
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			sm.cull_mode = BaseMaterial3D.CULL_DISABLED
			sm.albedo_color = Color(col.r, col.g, col.b, 0.24)
			for s in range(mi.mesh.get_surface_count()):
				mi.set_surface_override_material(s, sm)
	for c in node.get_children():
		_tint_spirit(c, col)


func _dealer_palette(dealer_mood: String) -> Dictionary:
	match dealer_mood:
		"fortune":
			return {"b0": Color("#240506"), "b1": Color("#8c1d08"), "na": Color("#ffe14d"), "nb": Color("#fff2b0"), "ink": Color("#0c0102")}
		"wink":
			return {"b0": Color("#1e0410"), "b1": Color("#6e1238"), "na": Color("#ffd966"), "nb": Color("#ff7aa8"), "ink": Color("#090106")}
		"win":
			return {"b0": Color("#180408"), "b1": Color("#640e1e"), "na": Color("#ffcf3a"), "nb": Color("#ff4d6d"), "ink": Color("#080102")}
		"split":
			return {"b0": Color("#061a18"), "b1": Color("#124a44"), "na": Color("#3df5d8"), "nb": Color("#ffcf3a"), "ink": Color("#020c0a")}
		"consolation":
			return {"b0": Color("#0a0a1c"), "b1": Color("#24183a"), "na": Color("#8fb4ff"), "nb": Color("#f5bc78"), "ink": Color("#04040c")}
		"bust_consolation":
			return {"b0": Color("#070816"), "b1": Color("#220e28"), "na": Color("#7aa4ff"), "nb": Color("#ff6b8a"), "ink": Color("#03030a")}
		_:
			return {"b0": Color("#14040a"), "b1": Color("#4a0c1c"), "na": Color("#ffcf3a"), "nb": Color("#ff6b8a"), "ink": Color("#080102")}


func _setup_titles(fighter: Dictionary, pal: Dictionary, kind: String, tier: int, dealer_mood: String = "") -> void:
	var pname := str(_cur.get("player_name", fighter["name"]))
	var cap := str(_cur.get("caption", ""))
	var move_name := str(_cur.get("move_name", ""))
	if move_name.is_empty():
		if kind == "allin":
			move_name = "ALL IN!!"
		elif kind == "dealer":
			move_name = cap if not cap.is_empty() else "开牌！"
		else:
			var moves: Array = fighter["moves"]
			move_name = str(moves[clampi(tier - 1, 0, moves.size() - 1)])

	_title_sub.visible = not pname.is_empty()
	_title_sub.text = pname
	UiTheme.style_manga_label(_title_sub, UiTheme.font_ui(), 15 if kind == "dealer" else 17, Color.WHITE, 6, Vector2(2, 3))

	_title_main.text = move_name
	var main_col := UiTheme.GOLD_HI
	if kind == "lose":
		main_col = Color("#ff687c")
	elif kind == "dealer":
		match dealer_mood:
			"consolation":
				main_col = Color("#b8d4ff")
			"bust_consolation":
				main_col = Color("#ff8da8")
			"split":
				main_col = Color("#7efae0")
			"wink":
				main_col = Color("#ffe38f")
			_:
				main_col = UiTheme.GOLD_HI
	UiTheme.style_manga_label(_title_main, UiTheme.font_brush(), 48 if not _band_mode else 42, main_col, 9, Vector2(3, 5))

	var cap_txt := ""
	if kind == "allin":
		cap_txt = "「%s」" % str(fighter["allin_line"])
	elif (kind == "win" or kind == "lose" or kind == "dealer") and not cap.is_empty():
		cap_txt = cap
	_title_cap.visible = not cap_txt.is_empty()
	_title_cap.text = cap_txt
	UiTheme.style_manga_label(_title_cap, UiTheme.font_ui(), 15 if kind == "dealer" else 17, pal["na"].lightened(0.32), 6, Vector2(2, 3))

	_title_amt.visible = _amount_shown > 0 and (kind == "win" or (kind == "dealer" and dealer_mood == "fortune"))
	_title_amt.text = ""
	if _title_amt.visible:
		UiTheme.style_manga_label(_title_amt, UiTheme.font_num(), 34, UiTheme.GOLD, 8, Vector2(2, 4))

	if _band_mode:
		_title_ribbon.anchor_top = 0.68
		_title_ribbon.anchor_bottom = 0.86
	else:
		_title_ribbon.anchor_top = 0.78
		_title_ribbon.anchor_bottom = 0.97
	_title_ribbon.offset_top = 0.0
	_title_ribbon.offset_bottom = 0.0
	_title_ribbon.add_theme_stylebox_override("panel", StyleBoxEmpty.new())


func _clear_ability() -> void:
	for c in _ability_root.get_children():
		c.queue_free()
	_ability_parts.clear()
	_dragon_segs.clear()
	_dragon_head = null


func _build_dealer_mood_ability(dealer_mood: String, pal: Dictionary) -> void:
	_clear_ability()
	match dealer_mood:
		"consolation", "bust_consolation":
			# Gentle drifting twilight starlight & warm-amber motes — comforting, NEVER celebratory coins!
			var mote_mesh := QuadMesh.new()
			mote_mesh.size = Vector2(0.11, 0.11)
			var mat_a := StandardMaterial3D.new()
			mat_a.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat_a.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat_a.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat_a.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat_a.albedo_color = Color(pal["na"].r, pal["na"].g, pal["na"].b, 0.75)
			var mat_b := StandardMaterial3D.new()
			mat_b.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat_b.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat_b.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat_b.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat_b.albedo_color = Color(pal["nb"].r, pal["nb"].g, pal["nb"].b, 0.65)
			for i in range(26):
				var mi := MeshInstance3D.new()
				mi.mesh = mote_mesh
				mi.material_override = mat_a if i % 2 == 0 else mat_b
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "orbit",
					"node": mi,
					"ang0": randf_range(0, TAU),
					"rad": randf_range(0.75, 1.85),
					"y0": randf_range(0.55, 2.25),
					"spd": randf_range(0.7, 1.45),
					"sc": randf_range(0.55, 1.15),
				})
			AudioManager.play_sfx("win_chime", -7.0, 0.78)
		"fortune":
			_build_signature_ability(Characters.DEALER_ID, pal, 4)
			AudioManager.play_hero_sfx(Characters.DEALER_ID, 1.0)
		"split":
			var ring_mesh := TorusMesh.new()
			ring_mesh.inner_radius = 0.96
			ring_mesh.outer_radius = 1.08
			for k in range(3):
				var mi := MeshInstance3D.new()
				mi.mesh = ring_mesh
				var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				var rcol: Color = pal["na"] if k % 2 == 0 else pal["nb"]
				mat.albedo_color = rcol
				mi.material_override = mat
				mi.position = Vector3(0.0, 1.2 + float(k) * 0.2, 0.35)
				mi.rotation_degrees = Vector3(72.0, randf_range(-14, 14), randf_range(-14, 14))
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "slash",
					"node": mi,
					"mat": mat,
					"t0": 0.12 + float(k) * 0.14,
					"col": rcol,
				})
			_spawn_cutin_chips_and_bills(22, 8, 0.20, false)
			AudioManager.play_hero_sfx(Characters.DEALER_ID, -1.0)
		"announce":
			# Neutral third-person broadcast: sleek Macau spotlight rings without personal jackpot shower
			var spot_ring := TorusMesh.new()
			spot_ring.inner_radius = 0.98
			spot_ring.outer_radius = 1.08
			for k in range(2):
				var mi := MeshInstance3D.new()
				mi.mesh = spot_ring
				var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				var gcol: Color = pal["na"] if k == 0 else pal["nb"]
				mat.albedo_color = gcol
				mi.material_override = mat
				mi.position = Vector3(0.0, 1.25 + float(k) * 0.22, 0.35)
				mi.rotation_degrees = Vector3(72.0, randf_range(-12, 12), randf_range(-12, 12))
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "slash",
					"node": mi,
					"mat": mat,
					"t0": 0.12 + float(k) * 0.16,
					"col": gcol,
				})
			AudioManager.play_hero_sfx(Characters.DEALER_ID, -2.5)
		"wink":
			_build_signature_ability(Characters.DEALER_ID, pal, 1)
			AudioManager.play_hero_sfx(Characters.DEALER_ID, -1.0)
		_:
			# "win"
			_build_signature_ability(Characters.DEALER_ID, pal, 2)
			AudioManager.play_hero_sfx(Characters.DEALER_ID, 0.0)


func _build_lose_shatter_ability(pal: Dictionary) -> void:
	_clear_ability()
	var shard_mesh := PrismMesh.new()
	shard_mesh.size = Vector3(0.18, 0.24, 0.03)
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color("#1d1930")
	dark_mat.metallic = 0.55
	dark_mat.roughness = 0.24
	dark_mat.emission_enabled = true
	dark_mat.emission = pal["na"]
	dark_mat.emission_energy_multiplier = 0.45
	for _i in range(28):
		var mi := MeshInstance3D.new()
		mi.mesh = shard_mesh
		mi.material_override = dark_mat
		mi.visible = false
		_ability_root.add_child(mi)
		_ability_parts.append({
			"type": "ballistic",
			"node": mi,
			"t0": randf_range(0.02, 0.22),
			"pos": Vector3(randf_range(-0.75, 0.75), randf_range(0.95, 1.95), randf_range(-0.4, 0.45)),
			"vel": Vector3(randf_range(-2.1, 2.1), randf_range(0.2, 1.6), randf_range(-0.5, 0.5)),
			"spin": Vector3(randf_range(-10, 10), randf_range(-12, 12), randf_range(-10, 10)),
			"grav": -3.8,
			"sc": randf_range(0.65, 1.35),
		})


func _build_signature_ability(cid: int, pal: Dictionary, tier: int) -> void:
	_clear_ability()
	var n_scale := 1.0 + 0.3 * float(tier - 1)

	match cid:
		0:
			# 0 龙哥 — 3D COILING GOLDEN DRAGON + CHIP & BANKNOTE ROAR EXPLOSION!
			var seg_mesh := SphereMesh.new()
			seg_mesh.radius = 0.105
			seg_mesh.height = 0.21
			var seg_mat := StandardMaterial3D.new()
			seg_mat.albedo_color = Color("#f5c238")
			seg_mat.metallic = 0.88
			seg_mat.roughness = 0.18
			seg_mat.emission_enabled = true
			seg_mat.emission = Color("#ff9810")
			seg_mat.emission_energy_multiplier = 0.85
			for _i in range(28):
				var sm := MeshInstance3D.new()
				sm.mesh = seg_mesh
				sm.material_override = seg_mat
				sm.visible = false
				_ability_root.add_child(sm)
				_dragon_segs.append(sm)

			# Horned dragon head with glowing eyes & tusks
			_dragon_head = Node3D.new()
			var skull := MeshInstance3D.new()
			var sb := BoxMesh.new()
			sb.size = Vector3(0.32, 0.26, 0.56)
			skull.mesh = sb
			skull.material_override = seg_mat
			_dragon_head.add_child(skull)
			var horn_m := CylinderMesh.new()
			horn_m.top_radius = 0.015
			horn_m.bottom_radius = 0.045
			horn_m.height = 0.45
			var ivory := StandardMaterial3D.new()
			ivory.albedo_color = Color("#fff3cc")
			ivory.emission_enabled = true
			ivory.emission = Color("#ffe082")
			ivory.emission_energy_multiplier = 0.5
			for s in [-1.0, 1.0]:
				var h := MeshInstance3D.new()
				h.mesh = horn_m
				h.material_override = ivory
				h.position = Vector3(0.13 * s, 0.22, -0.14)
				h.rotation_degrees = Vector3(-55, 0, -22 * s)
				_dragon_head.add_child(h)
				var eye := MeshInstance3D.new()
				var es := SphereMesh.new()
				es.radius = 0.045
				eye.mesh = es
				var em := StandardMaterial3D.new()
				em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				em.albedo_color = Color("#ff3b14")
				eye.material_override = em
				eye.position = Vector3(0.14 * s, 0.07, 0.16)
				_dragon_head.add_child(eye)
			_dragon_head.visible = false
			_ability_root.add_child(_dragon_head)
			_spawn_cutin_chips_and_bills(int(44 * n_scale), int(30 * n_scale), 0.16, true)

		1:
			# 1 刃 — KATANA CRIMSON/INDIGO INK SLASH ARCS + INK DROPS + CHIPS!
			var slash_mesh := TorusMesh.new()
			slash_mesh.inner_radius = 1.05
			slash_mesh.outer_radius = 1.28
			for k in range(4):
				var mi := MeshInstance3D.new()
				mi.mesh = slash_mesh
				var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				mat.albedo_color = pal["na"] if k % 2 == 0 else pal["nb"]
				mi.material_override = mat
				mi.position = Vector3(0, 1.25 + randf_range(-0.2, 0.2), 0.45)
				mi.rotation_degrees = Vector3(randf_range(-35, 35), randf_range(-35, 35), randf_range(0, 180))
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "slash",
					"node": mi,
					"mat": mat,
					"t0": 0.15 + float(k) * 0.16,
					"col": pal["na"] if k % 2 == 0 else pal["nb"],
				})
			_spawn_cutin_chips_and_bills(int(28 * n_scale), int(14 * n_scale), 0.35)

		2:
			# 2 蝶姐 — BLOOD BUTTERFLY TORNADO (3D flapping wing.png swarms!)
			var b_mesh := QuadMesh.new()
			b_mesh.size = Vector2(0.32, 0.28)
			var b_mat := StandardMaterial3D.new()
			b_mat.albedo_texture = _wing_tex
			b_mat.albedo_color = Color("#ff4d6d")
			b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			b_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			b_mat.emission_enabled = true
			b_mat.emission = Color("#ff2a55")
			b_mat.emission_energy_multiplier = 1.2
			for i in range(int(36 * n_scale)):
				var mi := MeshInstance3D.new()
				mi.mesh = b_mesh
				mi.material_override = b_mat
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "orbit",
					"node": mi,
					"ang0": randf_range(0, TAU),
					"rad": randf_range(0.55, 1.95),
					"y0": randf_range(0.45, 2.2),
					"spd": randf_range(2.2, 4.4),
					"sc": randf_range(0.75, 1.45),
				})
			_spawn_cutin_chips_and_bills(int(24 * n_scale), int(18 * n_scale), 0.42)

		3:
			# 3 红玫 — ROSE PETALS WIND + GUNFIRE TRACER BARRAGE + CHIPS & BILLS!
			var p_mesh := QuadMesh.new()
			p_mesh.size = Vector2(0.14, 0.18)
			var p_mat := StandardMaterial3D.new()
			p_mat.albedo_color = Color("#ff2a4c")
			p_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			p_mat.emission_enabled = true
			p_mat.emission = Color("#c8102e")
			p_mat.emission_energy_multiplier = 0.8
			for _i in range(int(48 * n_scale)):
				var mi := MeshInstance3D.new()
				mi.mesh = p_mesh
				mi.material_override = p_mat
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "wind",
					"node": mi,
					"pos": Vector3(randf_range(-2.6, 0.8), randf_range(0.2, 2.5), randf_range(-0.6, 1.2)),
					"vel": Vector3(randf_range(1.6, 3.4), randf_range(-0.4, 0.35), 0.0),
					"ph": randf_range(0, TAU),
					"sc": randf_range(0.7, 1.5),
				})
			var tracer_mesh := QuadMesh.new()
			tracer_mesh.size = Vector2(1.45, 0.065)
			for k in range(5):
				var mi := MeshInstance3D.new()
				mi.mesh = tracer_mesh
				var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				var tcol := Color("#ffd34d") if k % 2 == 0 else Color("#ff4058")
				mat.albedo_color = tcol
				mi.material_override = mat
				mi.position = Vector3(randf_range(-0.45, 0.45), 1.05 + randf_range(-0.32, 0.48), 0.55)
				mi.rotation_degrees = Vector3(0.0, randf_range(-16, 16), randf_range(-28, 28))
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "slash",
					"node": mi,
					"mat": mat,
					"t0": 0.12 + float(k) * 0.11,
					"col": tcol,
				})
			_spawn_cutin_chips_and_bills(int(34 * n_scale), int(24 * n_scale), 0.32)

		4:
			# 4 莉莎 — ORBITING 3D PLAYING CARDS CYCLONE + GOLDEN RINGS + GOLD CHIPS!
			var c_mesh := QuadMesh.new()
			c_mesh.size = Vector2(0.24, 0.34)
			var c_mat := StandardMaterial3D.new()
			c_mat.albedo_texture = _card_tex
			c_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			c_mat.roughness = 0.3
			for _i in range(int(32 * n_scale)):
				var mi := MeshInstance3D.new()
				mi.mesh = c_mesh
				mi.material_override = c_mat
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "orbit",
					"node": mi,
					"ang0": randf_range(0, TAU),
					"rad": randf_range(0.7, 1.85),
					"y0": randf_range(0.5, 2.2),
					"spd": randf_range(2.8, 5.2),
					"sc": randf_range(0.85, 1.35),
				})
			var ring_mesh := TorusMesh.new()
			ring_mesh.inner_radius = 0.92
			ring_mesh.outer_radius = 1.04
			for k in range(3):
				var mi := MeshInstance3D.new()
				mi.mesh = ring_mesh
				var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				var rcol := Color("#ffd34d") if k % 2 == 0 else Color("#ff4d6d")
				mat.albedo_color = rcol
				mi.material_override = mat
				mi.position = Vector3(0.0, 1.15 + float(k) * 0.22, 0.35)
				mi.rotation_degrees = Vector3(68.0 + randf_range(-12, 12), randf_range(-20, 20), randf_range(-18, 18))
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "slash",
					"node": mi,
					"mat": mat,
					"t0": 0.14 + float(k) * 0.16,
					"col": rcol,
				})
			_spawn_cutin_chips_and_bills(int(26 * n_scale), int(18 * n_scale), 0.4)

		5:
			# 5 白石 — NIGHT SAKURA PETAL STORM + ICE-BLUE NEON ORBIT + CHIPS & BILLS!
			var sakura_mesh := QuadMesh.new()
			sakura_mesh.size = Vector2(0.11, 0.16)
			var sakura_soft := StandardMaterial3D.new()
			sakura_soft.albedo_color = Color("#ffb7cf")
			sakura_soft.cull_mode = BaseMaterial3D.CULL_DISABLED
			sakura_soft.emission_enabled = true
			sakura_soft.emission = Color("#ff5c8a")
			sakura_soft.emission_energy_multiplier = 0.85
			var sakura_neon := StandardMaterial3D.new()
			sakura_neon.albedo_color = Color("#ff4d7d")
			sakura_neon.cull_mode = BaseMaterial3D.CULL_DISABLED
			sakura_neon.emission_enabled = true
			sakura_neon.emission = Color("#ff2a68")
			sakura_neon.emission_energy_multiplier = 1.15
			for i in range(int(44 * n_scale)):
				var mi := MeshInstance3D.new()
				mi.mesh = sakura_mesh
				mi.material_override = sakura_soft if i % 2 == 0 else sakura_neon
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "wind",
					"node": mi,
					"pos": Vector3(randf_range(-2.6, 0.9), randf_range(0.15, 2.6), randf_range(-0.7, 1.2)),
					"vel": Vector3(randf_range(1.4, 3.0), randf_range(-0.45, 0.25), 0.0),
					"ph": randf_range(0, TAU),
					"sc": randf_range(0.65, 1.45),
				})
			var ice_mesh := QuadMesh.new()
			ice_mesh.size = Vector2(0.13, 0.22)
			var ice_mat := StandardMaterial3D.new()
			ice_mat.albedo_color = Color("#b8d4ff")
			ice_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			ice_mat.emission_enabled = true
			ice_mat.emission = Color("#5d8eff")
			ice_mat.emission_energy_multiplier = 1.05
			for _i in range(int(20 * n_scale)):
				var mi := MeshInstance3D.new()
				mi.mesh = ice_mesh
				mi.material_override = ice_mat
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "orbit",
					"node": mi,
					"ang0": randf_range(0, TAU),
					"rad": randf_range(0.65, 1.75),
					"y0": randf_range(0.4, 2.2),
					"spd": randf_range(2.2, 4.4),
					"sc": randf_range(0.75, 1.3),
				})
			_spawn_cutin_chips_and_bills(int(30 * n_scale), int(20 * n_scale), 0.34)

		6:
			# 6 浅田美 — FLYING RESUME SHEETS + RED-PEN NEON SLASHES + AMBER SPARKS + CHIPS & BILLS!
			var page_mesh := QuadMesh.new()
			page_mesh.size = Vector2(0.22, 0.30)
			var page_mat := StandardMaterial3D.new()
			page_mat.albedo_color = Color("#fff6fa")
			page_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			page_mat.emission_enabled = true
			page_mat.emission = Color("#ff3b8d")
			page_mat.emission_energy_multiplier = 0.45
			for _i in range(int(26 * n_scale)):
				var mi := MeshInstance3D.new()
				mi.mesh = page_mesh
				mi.material_override = page_mat
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "wind",
					"node": mi,
					"pos": Vector3(randf_range(-2.6, 0.9), randf_range(0.2, 2.5), randf_range(-0.6, 1.1)),
					"vel": Vector3(randf_range(1.8, 3.6), randf_range(-0.35, 0.45), 0.0),
					"ph": randf_range(0, TAU),
					"sc": randf_range(0.75, 1.35),
				})
			var mark_mesh := TorusMesh.new()
			mark_mesh.inner_radius = 1.02
			mark_mesh.outer_radius = 1.24
			for k in range(3):
				var mi := MeshInstance3D.new()
				mi.mesh = mark_mesh
				var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				mat.albedo_color = pal["na"] if k % 2 == 0 else pal["nb"]
				mi.material_override = mat
				mi.position = Vector3(0, 1.25 + randf_range(-0.18, 0.18), 0.45)
				mi.rotation_degrees = Vector3(randf_range(-30, 30), randf_range(-30, 30), 45.0 if k % 2 == 0 else -45.0)
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "slash",
					"node": mi,
					"mat": mat,
					"t0": 0.14 + float(k) * 0.15,
					"col": pal["na"] if k % 2 == 0 else pal["nb"],
				})
			var spark_mesh := QuadMesh.new()
			spark_mesh.size = Vector2(0.14, 0.14)
			var spark_mat := StandardMaterial3D.new()
			spark_mat.albedo_color = Color("#ff9e3d")
			spark_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			spark_mat.emission_enabled = true
			spark_mat.emission = Color("#ff5b2e")
			spark_mat.emission_energy_multiplier = 1.2
			for _i in range(int(22 * n_scale)):
				var mi := MeshInstance3D.new()
				mi.mesh = spark_mesh
				mi.material_override = spark_mat
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "orbit",
					"node": mi,
					"ang0": randf_range(0, TAU),
					"rad": randf_range(0.65, 1.85),
					"y0": randf_range(0.4, 2.2),
					"spd": randf_range(2.8, 5.2),
					"sc": randf_range(0.7, 1.35),
				})
			_spawn_cutin_chips_and_bills(int(34 * n_scale), int(22 * n_scale), 0.30)

		7:
			# 7 银成文 — COLD NOCTURNAL RAIN STREAKS + ICE-CYAN RIPPLE RINGS + SILVER SPARKS + CHIPS & BILLS!
			var rain_mesh := QuadMesh.new()
			rain_mesh.size = Vector2(0.022, 0.44)
			var rain_mat := StandardMaterial3D.new()
			rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			rain_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			rain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			rain_mat.albedo_color = Color("#9bd4ea", 0.72)
			for _i in range(int(38 * n_scale)):
				var mi := MeshInstance3D.new()
				mi.mesh = rain_mesh
				mi.material_override = rain_mat
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "wind",
					"node": mi,
					"pos": Vector3(randf_range(-2.6, 2.6), randf_range(0.3, 2.9), randf_range(-0.7, 1.2)),
					"vel": Vector3(randf_range(-0.9, -0.45), randf_range(-3.8, -2.4), 0.0),
					"ph": randf_range(0, TAU),
					"sc": randf_range(0.7, 1.3),
				})
			var ripple_mesh := TorusMesh.new()
			ripple_mesh.inner_radius = 0.96
			ripple_mesh.outer_radius = 1.04
			for k in range(3):
				var mi := MeshInstance3D.new()
				mi.mesh = ripple_mesh
				var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				mat.albedo_color = pal["na"] if k % 2 == 0 else pal["nb"]
				mi.material_override = mat
				mi.position = Vector3(0.0, 0.25 + float(k) * 0.45, 0.35)
				mi.rotation_degrees = Vector3(78.0, randf_range(-8, 8), randf_range(-8, 8))
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "slash",
					"node": mi,
					"mat": mat,
					"t0": 0.14 + float(k) * 0.17,
					"col": pal["na"] if k % 2 == 0 else pal["nb"],
				})
			var drop_mesh := QuadMesh.new()
			drop_mesh.size = Vector2(0.09, 0.09)
			var drop_mat := StandardMaterial3D.new()
			drop_mat.albedo_color = Color("#dce7f2")
			drop_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			drop_mat.emission_enabled = true
			drop_mat.emission = Color("#5fa8c4")
			drop_mat.emission_energy_multiplier = 0.95
			for _i in range(int(18 * n_scale)):
				var mi := MeshInstance3D.new()
				mi.mesh = drop_mesh
				mi.material_override = drop_mat
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "orbit",
					"node": mi,
					"ang0": randf_range(0, TAU),
					"rad": randf_range(0.75, 1.85),
					"y0": randf_range(0.35, 2.2),
					"spd": randf_range(1.4, 2.6),
					"sc": randf_range(0.65, 1.15),
				})
			_spawn_cutin_chips_and_bills(int(26 * n_scale), int(16 * n_scale), 0.34)

		_:
			# 99 首席荷官 — MACAU SPOTLIGHT GOLD RINGS + GOLD COIN SHOWER & CHAMPAGNE GLAM!
			var glam_ring := TorusMesh.new()
			glam_ring.inner_radius = 1.0
			glam_ring.outer_radius = 1.12
			for k in range(3):
				var mi := MeshInstance3D.new()
				mi.mesh = glam_ring
				var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				var gcol := Color("#ffd954") if k % 2 == 0 else Color("#ff4d6d")
				mat.albedo_color = gcol
				mi.material_override = mat
				mi.position = Vector3(0.0, 1.2 + float(k) * 0.2, 0.35)
				mi.rotation_degrees = Vector3(72.0, randf_range(-15, 15), randf_range(-15, 15))
				_ability_root.add_child(mi)
				_ability_parts.append({
					"type": "slash",
					"node": mi,
					"mat": mat,
					"t0": 0.12 + float(k) * 0.14,
					"col": gcol,
				})
			_spawn_cutin_chips_and_bills(int(42 * n_scale), int(22 * n_scale), 0.18, true)


func _spawn_cutin_chips_and_bills(n_chips: int, n_bills: int, delay_base: float, gold_coins: bool = false) -> void:
	var coin_mesh := CylinderMesh.new()
	coin_mesh.top_radius = 0.085
	coin_mesh.bottom_radius = 0.085
	coin_mesh.height = 0.022
	coin_mesh.radial_segments = 14

	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color("#ffd954")
	gold_mat.metallic = 0.92
	gold_mat.roughness = 0.16
	gold_mat.emission_enabled = true
	gold_mat.emission = Color("#e09112")
	gold_mat.emission_energy_multiplier = 0.65

	var chip_cols := [Color("#e61c34"), Color("#ffd040"), Color("#19c39a"), Color("#2988ff")]
	var chip_mats: Array[StandardMaterial3D] = []
	for c in chip_cols:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		if _chip_tex:
			m.albedo_texture = _chip_tex
		m.metallic = 0.25
		m.roughness = 0.3
		chip_mats.append(m)

	for i in range(n_chips):
		var mi := MeshInstance3D.new()
		mi.mesh = coin_mesh
		mi.material_override = gold_mat if (gold_coins or i % 2 == 0) else chip_mats[i % chip_mats.size()]
		mi.visible = false
		_ability_root.add_child(mi)
		_ability_parts.append({
			"type": "ballistic",
			"node": mi,
			"t0": delay_base + randf_range(0.0, 0.28),
			"pos": Vector3(randf_range(-0.65, 0.65), randf_range(0.85, 1.65), randf_range(-0.55, 0.25)),
			"vel": Vector3(randf_range(-2.3, 2.3), randf_range(1.4, 4.0), randf_range(-0.65, 0.28)),
			"spin": Vector3(randf_range(-14, 14), randf_range(-12, 12), randf_range(-14, 14)),
			"grav": -4.2,
			"sc": randf_range(0.75, 1.15),
		})

	var bill_mesh := QuadMesh.new()
	bill_mesh.size = Vector2(0.28, 0.14)
	var bill_mat := StandardMaterial3D.new()
	bill_mat.albedo_texture = _bill_tex
	bill_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bill_mat.roughness = 0.45
	for _j in range(n_bills):
		var mi := MeshInstance3D.new()
		mi.mesh = bill_mesh
		mi.material_override = bill_mat
		mi.visible = false
		_ability_root.add_child(mi)
		_ability_parts.append({
			"type": "ballistic",
			"node": mi,
			"t0": delay_base + randf_range(0.0, 0.34),
			"pos": Vector3(randf_range(-0.85, 0.85), randf_range(1.15, 2.10), randf_range(-0.65, 0.25)),
			"vel": Vector3(randf_range(-1.9, 1.9), randf_range(0.4, 2.2), randf_range(-0.45, 0.22)),
			"spin": Vector3(randf_range(-7, 7), randf_range(-9, 9), randf_range(-7, 7)),
			"grav": -1.35,
			"sc": randf_range(0.8, 1.2),
		})


func _trigger_flash(col: Color, dur: float) -> void:
	_flash_rect.color = col
	var tw := create_tween()
	tw.tween_property(_flash_rect, "color:a", 0.0, dur)


func _stop_current(emit_done: bool) -> void:
	if not _playing:
		return
	_transitioning = true
	var finished_meta := _cur
	_clear_ability()
	if _video_player:
		_video_player.stop()
	if _video_clip:
		_video_clip.visible = false
	_video_mode = false
	_video_done = false
	_hero_rig.visible = false
	_spirit_rig.visible = false
	_eye_streak.visible = false
	_title_ribbon.visible = false
	_playing = false
	_voice_char = -1
	if not emit_done:
		AudioManager.stop_hero_sfx()
	if emit_done:
		var cb: Variant = finished_meta.get("callback", null)
		if cb is Callable and (cb as Callable).is_valid():
			(cb as Callable).call()
		cutin_finished.emit(finished_meta)
	_transitioning = false
	_start_next()


func _resolve_cutin_video_path(cid: int, kind: String, tier: int, dealer_mood: String = "") -> String:
	var candidates: Array[String] = []
	if kind == "win":
		candidates.append("res://assets/videos/cutin/hero_%d_win%d.ogv" % [cid, tier])
		candidates.append("res://assets/videos/cutin/hero_%d_win.ogv" % cid)
	elif kind == "dealer":
		if not dealer_mood.is_empty():
			candidates.append("res://assets/videos/cutin/hero_%d_dealer_%s.ogv" % [cid, dealer_mood])
		# Never fall back to a generic celebratory clip when comforting a losing player!
		if not (dealer_mood in ["consolation", "bust_consolation"]):
			candidates.append("res://assets/videos/cutin/hero_%d_dealer.ogv" % cid)
	else:
		candidates.append("res://assets/videos/cutin/hero_%d_%s.ogv" % [cid, kind])
	# Full-screen high-impact cut-ins can share a single signature ultimate clip (hero_<id>_ult.ogv)
	if (kind == "allin") or (kind == "win" and tier >= 2):
		candidates.append("res://assets/videos/cutin/hero_%d_ult.ogv" % cid)
	for path in candidates:
		if ResourceLoader.exists(path):
			return path
	return ""


func _load_cutin_video(path: String) -> VideoStream:
	if _video_cache.has(path):
		return _video_cache[path] as VideoStream
	var res := ResourceLoader.load(path)
	if res is VideoStream:
		_video_cache[path] = res
		return res as VideoStream
	return null


func _on_video_finished() -> void:
	_video_done = true


func _layout_video_cover() -> void:
	if _video_clip == null or _video_player == null:
		return
	var box := _video_clip.size
	if box.x < 1.0 or box.y < 1.0:
		return
	var tex := _video_player.get_video_texture()
	var ts := Vector2(720.0, 1280.0)
	if tex != null:
		var raw_sz := tex.get_size()
		if raw_sz.x > 1.0 and raw_sz.y > 1.0:
			ts = raw_sz
			_video_tex_sized = true
	var sc := maxf(box.x / ts.x, box.y / ts.y)
	var dst := ts * sc
	_video_player.position = (box - dst) * 0.5
	_video_player.size = dst


func _process(delta: float) -> void:
	if not _playing:
		return
	_t += delta

	if _video_mode:
		if not _video_tex_sized:
			_layout_video_cover()
		var ended := _video_done or (_t > 0.45 and not _video_player.is_playing())
		if ended and _t >= _min_video_dur and _video_fade_start < 0.0:
			_video_fade_start = _t
			_dur = _t + 0.24
		if _t >= _dur:
			_stop_current(true)
			return

		var open_k := 1.0 - pow(1.0 - clampf(_t / 0.14, 0.0, 1.0), 3.0)
		var out_k := clampf((_t - (_dur - 0.24)) / 0.24, 0.0, 1.0) if (_video_fade_start >= 0.0 or _t >= _dur - 0.24) else 0.0
		var vis_k := open_k * (1.0 - out_k)
		_video_clip.modulate.a = clampf(vis_k, 0.0, 1.0)
		_overlay_canvas.update_anim(_t, vis_k)

		var title_at := 0.14
		if not _titled and _t >= title_at:
			_titled = true
			_title_ribbon.visible = true
			var sz := _title_ribbon.size
			if sz.x > 10.0:
				_title_ribbon.pivot_offset = sz * 0.5
			_title_ribbon.scale = Vector2(1.24, 0.80)
			var tw := create_tween()
			tw.tween_property(_title_ribbon, "scale", Vector2.ONE, 0.20).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		if _titled:
			_title_ribbon.modulate.a = clampf(1.0 - out_k, 0.0, 1.0)
			if _amount_shown > 0 and _title_amt.visible:
				var ak := clampf((_t - title_at) / 0.72, 0.0, 1.0)
				var shown := int(round(float(_amount_shown) * (1.0 - pow(1.0 - ak, 3.0))))
				_title_amt.text = "+ %s" % UiTheme.format_chips(shown)
		return

	if _t >= _dur:
		var voice_still_on := _voice_char >= 0 and AudioManager.is_char_speaking(_voice_char)
		if not voice_still_on or _t >= _dur + 1.2:
			_stop_current(true)
			return

	# 1. Panel wipe open / close
	var open_k := 1.0 - pow(1.0 - clampf(_t / 0.18, 0.0, 1.0), 3.0)
	var out_k := clampf((_t - (_dur - 0.24)) / 0.24, 0.0, 1.0)
	var vis_k := open_k * (1.0 - out_k)
	_panel_bg.update_anim(_t, vis_k)
	_overlay_canvas.update_anim(_t, vis_k)
	_vpc.modulate.a = clampf(vis_k * 1.4, 0.0, 1.0)

	# 2. Dramatic low-angle camera dolly + Dutch roll
	var ce := 1.0 - pow(1.0 - clampf(_t / 0.36, 0.0, 1.0), 3.0)
	var base_d := 2.95 if _band_mode else 3.35
	var d := base_d * (1.55 - 0.55 * ce) * (1.0 - 0.07 * clampf((_t - 0.36) / maxf(0.1, _dur - 0.36), 0.0, 1.0))
	var target_y := 1.52 if _band_mode else 1.24
	_cam.look_at_from_position(Vector3(0.0, target_y - 0.22 * (1.0 - 0.4 * ce), d), Vector3(0.0, target_y + 0.04, 0.0), Vector3.UP)
	_cam.rotate_z(deg_to_rad(lerpf(10.0, 3.5, ce)))

	# Hero spin-in whip
	var rot_k := 1.0 - pow(1.0 - clampf(_t / 0.38, 0.0, 1.0), 3.0)
	_hero_rig.rotation_degrees.y = (1.0 - rot_k) * 58.0
	if _spirit_rig.visible:
		_spirit_rig.rotation_degrees.y = _hero_rig.rotation_degrees.y * 0.75

	# 3. Anime eye glint flash at t ~ 0.36s (suppressed on gentle consolation / defeat so tone stays coherent)
	var cur_kind := str(_cur.get("kind", "win"))
	var cur_dmood := str(_cur.get("dealer_mood", ""))
	var soft_tone := cur_kind == "lose" or (cur_kind == "dealer" and cur_dmood in ["consolation", "bust_consolation"])
	if soft_tone:
		_eye_streak.visible = false
	else:
		var ef := clampf(1.0 - absf(_t - 0.38) / 0.15, 0.0, 1.0)
		_eye_streak.visible = ef > 0.02
		if _eye_streak.visible:
			_eye_streak.position = Vector3(0.0, 1.62, 0.45)
			_eye_streak.scale = Vector3(0.25 + ef * 1.4, 0.6 + ef * 0.8, 1.0)
		if not _flashed and _t > 0.32:
			_flashed = true
			AudioManager.play_sfx("win_chime", -4.0, 1.35)

	# 4. Animate 3D Coiling Golden Dragon (for 0 龙哥 — visible immediately from t=0!)
	if not _dragon_segs.is_empty():
		var h := minf(1.02, 0.24 + clampf(_t / (_dur * 0.68), 0.0, 1.0) * 0.78)
		for i in range(_dragon_segs.size()):
			var u := h - float(i + 1) * 0.028
			var sm := _dragon_segs[i]
			if u < 0.0:
				sm.visible = false
				continue
			sm.visible = true
			sm.position = _dragon_path(u)
			var r := (1.10 - float(i) / float(_dragon_segs.size()) * 0.68) * (1.0 - out_k)
			sm.scale = Vector3(r, r, r * 1.35)
		if _dragon_head:
			_dragon_head.visible = h > 0.02 and out_k < 0.9
			if _dragon_head.visible:
				var p_cur := _dragon_path(h)
				var p_next := _dragon_path(minf(1.05, h + 0.03))
				_dragon_head.position = p_cur
				_dragon_head.scale = Vector3.ONE * 1.15
				if p_cur.distance_to(p_next) > 0.001:
					_dragon_head.look_at(p_next, Vector3.UP)
		if not _roared and _t > 0.36:
			_roared = true
			shake_requested.emit(14.0)
			_trigger_flash(Color("#ffe9a0cc"), 0.18)
			AudioManager.play_sfx("allin_gong", 1.5)

	# 5. Animate other 3D signature ability parts
	for pt in _ability_parts:
		var node: MeshInstance3D = pt["node"]
		match str(pt["type"]):
			"slash":
				var age := _t - float(pt["t0"])
				if age < 0.0 or age > 0.55:
					node.visible = false
				else:
					node.visible = true
					var k := age / 0.55
					node.scale = Vector3.ONE * lerpf(0.25, 1.65, 1.0 - pow(1.0 - k, 3.0))
					node.rotation.z += delta * 5.5
					var mat: StandardMaterial3D = pt["mat"]
					var col: Color = pt["col"]
					mat.albedo_color = Color(col.r, col.g, col.b, (1.0 - k) * 0.95)
			"orbit":
				var ang := float(pt["ang0"]) + _t * float(pt["spd"])
				var rad := float(pt["rad"]) * (0.4 + 0.6 * clampf(_t / 0.35, 0.0, 1.0))
				node.position = Vector3(cos(ang) * rad, float(pt["y0"]) + sin(ang * 2.0) * 0.25, sin(ang) * rad * 0.65)
				node.rotation = Vector3(_t * 4.0 + ang, _t * 6.0, sin(_t * 14.0 + ang) * 0.6)
				node.scale = Vector3.ONE * (float(pt["sc"]) * (1.0 - out_k))
			"wind":
				var pos: Vector3 = pt["pos"] + (pt["vel"] as Vector3) * delta
				if pos.x > 2.6:
					pos.x = -2.4
				pt["pos"] = pos
				node.position = pos + Vector3(0, sin(_t * 3.0 + float(pt["ph"])) * 0.12, 0)
				node.rotation = Vector3(_t * 3.5 + float(pt["ph"]), _t * 2.5, sin(_t * 4.0))
				node.scale = Vector3.ONE * (float(pt["sc"]) * (1.0 - out_k))
			"ballistic":
				var age := _t - float(pt["t0"])
				if age < 0.0:
					node.visible = false
				else:
					node.visible = true
					var vel: Vector3 = pt["vel"]
					vel.y += float(pt["grav"]) * delta
					pt["vel"] = vel
					var pos: Vector3 = pt["pos"] + vel * delta
					pt["pos"] = pos
					node.position = pos
					node.rotation += (pt["spin"] as Vector3) * delta
					node.scale = Vector3.ONE * (float(pt["sc"]) * minf(1.0, age * 8.0) * (1.0 - out_k))

	# 6. Slam-in Gilded Manga Title Ribbon + rolling +Amount counter (instant impact!)
	var title_at := 0.08 if _band_mode else 0.12
	if not _titled and _t >= title_at:
		_titled = true
		_title_ribbon.visible = true
		var sz := _title_ribbon.size
		if sz.x > 10.0:
			_title_ribbon.pivot_offset = sz * 0.5
		_title_ribbon.scale = Vector2(1.24, 0.80)
		var tw := create_tween()
		tw.tween_property(_title_ribbon, "scale", Vector2.ONE, 0.20).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	if _titled:
		_title_ribbon.modulate.a = clampf(1.0 - out_k, 0.0, 1.0)
		if _amount_shown > 0 and _title_amt.visible:
			var ak := clampf((_t - title_at) / 0.72, 0.0, 1.0)
			var shown := int(round(float(_amount_shown) * (1.0 - pow(1.0 - ak, 3.0))))
			_title_amt.text = "+ %s" % UiTheme.format_chips(shown)


func _dragon_path(u: float) -> Vector3:
	var th := u * PI * 3.0
	var r := 1.25 - u * 0.35
	return Vector3(cos(th) * r, 0.15 + u * 2.45, sin(th) * r * 0.62 - 0.18)


## Procedural Macau Neon Comic Cut-In Backdrop (radial speedlines, neon streaks, glyph watermark)
class _CutInBgCanvas extends Control:
	var _pal: Dictionary = {}
	var _glyph: String = "龙"
	var _band: bool = false
	var _t: float = 0.0
	var _open_k: float = 0.0

	func setup(pal: Dictionary, glyph: String, band: bool) -> void:
		_pal = pal
		_glyph = glyph
		_band = band
		queue_redraw()

	func update_anim(t: float, open_k: float) -> void:
		_t = t
		_open_k = open_k
		queue_redraw()

	func _draw() -> void:
		if _pal.is_empty() or _open_k <= 0.01:
			return
		var w := size.x
		var h := size.y
		var b0: Color = _pal["b0"]
		var b1: Color = _pal["b1"]
		var na: Color = _pal["na"]
		var nb: Color = _pal["nb"]
		var ink: Color = _pal["ink"]

		var half := (h * 0.24 if _band else h * 0.64) * _open_k
		var tilt := h * (0.05 if _band else 0.12)
		var cy := h * 0.48
		var poly := PackedVector2Array([
			Vector2(0, cy - half + tilt),
			Vector2(w, cy - half - tilt),
			Vector2(w, cy + half - tilt),
			Vector2(0, cy + half + tilt),
		])
		draw_polygon(poly, PackedColorArray([b0, b1, b0, b1]))

		# Giant faded calligraphy watermark
		var f := UiTheme.font_brush()
		var fsz := int(minf(w, h) * 0.72)
		var tw := f.get_string_size(_glyph, HORIZONTAL_ALIGNMENT_CENTER, -1, fsz).x
		draw_string(f, Vector2((w - tw) * 0.5, cy + fsz * 0.34), _glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(na.r, na.g, na.b, 0.15 * _open_k))

		# Racing diagonal neon streaks
		for i in range(5):
			var col := nb if i % 2 == 1 else na
			var sy := cy - half * 0.8 + float(i) * (half * 0.4)
			var slide := sin(_t * 6.0 + float(i) * 1.4) * w * 0.15
			draw_line(
				Vector2(-40 + slide, sy + 55),
				Vector2(w + 40 + slide, sy - 55),
				Color(col.r, col.g, col.b, 0.55 * _open_k),
				4.5,
				true
			)

		# Radial focus speedlines
		var cx := w * 0.5
		var r_in := minf(w, h) * 0.28
		var r_out := maxf(w, h) * 0.85
		var jitter_step := int(_t * 18.0) % 3
		for i in range(44):
			var a := TAU * float(i) / 44.0 + float(jitter_step) * 0.04
			var r0 := r_in * (0.85 + 0.3 * sin(float(i * 7)))
			draw_line(
				Vector2(cx + cos(a) * r0, cy + sin(a) * r0),
				Vector2(cx + cos(a) * r_out, cy + sin(a) * r_out),
				Color(na.r, na.g, na.b, 0.24 * _open_k),
				2.2,
				true
			)

		# Thick ink comic borders along top & bottom edges
		draw_line(poly[0], poly[1], ink, 10.0, true)
		draw_line(poly[3], poly[2], ink, 10.0, true)
		draw_line(poly[0] + Vector2(0, 5), poly[1] + Vector2(0, 5), Color(na.r, na.g, na.b, 0.85 * _open_k), 2.5, true)
		draw_line(poly[3] - Vector2(0, 5), poly[2] - Vector2(0, 5), Color(na.r, na.g, na.b, 0.85 * _open_k), 2.5, true)


## Jittering Japanese Manga SFX ("ゴゴゴゴ") on Cut-In Foreground
class _CutInOverlayCanvas extends Control:
	var _pal: Dictionary = {}
	var _band: bool = false
	var _t: float = 0.0
	var _open_k: float = 0.0

	func setup(pal: Dictionary, band: bool) -> void:
		_pal = pal
		_band = band

	func update_anim(t: float, open_k: float) -> void:
		_t = t
		_open_k = open_k
		queue_redraw()

	func _draw() -> void:
		if _pal.is_empty() or _open_k < 0.2 or _band:
			return
		var na: Color = _pal["na"]
		var jx := sin(_t * 42.0) * 3.0
		var jy := cos(_t * 36.0) * 2.5
		var f := UiTheme.font_display()
		draw_string_outline(f, Vector2(size.x * 0.66 + jx, size.y * 0.28 + jy), "ゴゴゴ", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, 8, UiTheme.INK)
		draw_string(f, Vector2(size.x * 0.66 + jx, size.y * 0.28 + jy), "ゴゴゴ", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(na.r, na.g, na.b, _open_k))

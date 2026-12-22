class_name SeatPodView
extends Control

## Responsive Mobile SeatPod (zero stray hit-blocking + crisp NotoSansSC-Bold):
## - Root node is MOUSE_FILTER_IGNORE with size (0,0) — ONLY _plate_btn and _empty_btn accept touches!
## - Circular 12-crest AvatarBadge + live color-shifting TimerRing + last-10s countdown + last-5s tick SFX
## - Smart side-aware positioning so hole cards & action bubbles NEVER clip off phone edges

signal sit_requested(seat_index: int)
signal add_bot_requested(seat_index: int)
signal bot_clicked(seat_view: Dictionary)
signal hero_chips_clicked

var seat_index: int = 0
var _seat_data: Dictionary = {}
var _is_hero: bool = false
var _is_acting: bool = false
var _is_winner: bool = false
var _turn_deadline_ms: int = 0
var _turn_duration_ms: int = 0
var _avatar_px: float = 48.0
var _last_tick_sec: int = -1

var _occupied_root: Control
var _avatar_wrap: Control
var _avatar_badge: AvatarBadge
var _timer_ring: _TimerRingView
var _sec_lbl: Label
var _host_crown: PanelContainer
var _bot_badge: PanelContainer
var _bot_badge_lbl: Label

var _plate_btn: Button
var _name_lbl: Label
var _chips_lbl: Label

var _cards_wrap: Control
var _card_a: PlayingCardView
var _card_b: PlayingCardView
var _hand_pill: PanelContainer
var _hand_pill_lbl: Label

var _bubble: PanelContainer
var _bubble_lbl: Label
var _win_lbl: Label
var _role_pill: PanelContainer
var _role_lbl: Label

var _empty_btn: Button


func _init(idx: int = 0) -> void:
	seat_index = idx
	size = Vector2.ZERO
	custom_minimum_size = Vector2.ZERO
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()


func _build_ui() -> void:
	# Empty seat circular button (strictly centered on anchor)
	_empty_btn = Button.new()
	_empty_btn.focus_mode = Control.FOCUS_NONE
	_empty_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_empty_btn.custom_minimum_size = Vector2(44, 44)
	_empty_btn.size = Vector2(44, 44)
	_empty_btn.position = Vector2(-22, -22)
	_empty_btn.pressed.connect(func():
		AudioManager.play_sfx("click")
		if _empty_btn.text == "+":
			sit_requested.emit(seat_index)
		else:
			add_bot_requested.emit(seat_index)
	)
	add_child(_empty_btn)

	_occupied_root = Control.new()
	_occupied_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_occupied_root)

	# Avatar & countdown ring
	_avatar_wrap = Control.new()
	_avatar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_occupied_root.add_child(_avatar_wrap)

	_timer_ring = _TimerRingView.new()
	_avatar_wrap.add_child(_timer_ring)

	_avatar_badge = AvatarBadge.new(0, 48.0)
	_avatar_wrap.add_child(_avatar_badge)

	_sec_lbl = Label.new()
	_sec_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sec_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sec_lbl.visible = false
	_sec_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_avatar_wrap.add_child(_sec_lbl)

	# Host crown badge (top-left of avatar)
	_host_crown = PanelContainer.new()
	_host_crown.visible = false
	_host_crown.add_theme_stylebox_override("panel", UiTheme.make_panel(UiTheme.GOLD, UiTheme.INK, 99, 2, 4, 1))
	_host_crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var crown_l := Label.new()
	crown_l.text = "主"
	crown_l.add_theme_font_override("font", UiTheme.font_ui())
	crown_l.add_theme_font_size_override("font_size", 10)
	crown_l.add_theme_color_override("font_color", UiTheme.INK)
	crown_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host_crown.add_child(crown_l)
	_avatar_wrap.add_child(_host_crown)

	# Bot level badge (bottom-right of avatar)
	_bot_badge = PanelContainer.new()
	_bot_badge.visible = false
	_bot_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bot_badge_lbl = Label.new()
	_bot_badge_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_bot_badge_lbl.add_theme_font_size_override("font_size", 9)
	_bot_badge_lbl.add_theme_color_override("font_color", UiTheme.INK)
	_bot_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bot_badge.add_child(_bot_badge_lbl)
	_avatar_wrap.add_child(_bot_badge)

	# Dealer / SB / BB pill (top-right of avatar)
	_role_pill = PanelContainer.new()
	_role_pill.visible = false
	_role_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_role_lbl = Label.new()
	_role_lbl.add_theme_font_override("font", UiTheme.font_num())
	_role_lbl.add_theme_font_size_override("font_size", 10)
	_role_lbl.add_theme_color_override("font_color", UiTheme.INK)
	_role_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_role_pill.add_child(_role_lbl)
	_avatar_wrap.add_child(_role_pill)

	# Name & chips plate
	_plate_btn = Button.new()
	_plate_btn.focus_mode = Control.FOCUS_NONE
	_plate_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_plate_btn.pressed.connect(func():
		if _is_hero:
			hero_chips_clicked.emit()
		elif bool(_seat_data.get("isBot", false)):
			bot_clicked.emit(_seat_data)
	)
	_occupied_root.add_child(_plate_btn)

	var pv := VBoxContainer.new()
	pv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", -2)
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate_btn.add_child(pv)

	_name_lbl = Label.new()
	_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_name_lbl.add_theme_font_size_override("font_size", 11)
	_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(_name_lbl)

	_chips_lbl = Label.new()
	_chips_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chips_lbl.add_theme_font_override("font", UiTheme.font_num())
	_chips_lbl.add_theme_font_size_override("font_size", 14)
	_chips_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(_chips_lbl)

	# Hole cards container
	_cards_wrap = Control.new()
	_cards_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_occupied_root.add_child(_cards_wrap)

	_card_a = PlayingCardView.new(Vector2(44, 62))
	_card_b = PlayingCardView.new(Vector2(44, 62))
	_cards_wrap.add_child(_card_a)
	_cards_wrap.add_child(_card_b)

	# Floating hand category pill
	_hand_pill = PanelContainer.new()
	_hand_pill.visible = false
	_hand_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand_pill_lbl = Label.new()
	_hand_pill_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_hand_pill_lbl.add_theme_font_size_override("font_size", 11)
	_hand_pill_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand_pill.add_child(_hand_pill_lbl)
	_occupied_root.add_child(_hand_pill)

	# Manga action bubble
	_bubble = PanelContainer.new()
	_bubble.visible = false
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble_lbl = Label.new()
	_bubble_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_bubble_lbl.add_theme_font_size_override("font_size", 11)
	_bubble_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.add_child(_bubble_lbl)
	_occupied_root.add_child(_bubble)

	# Winner +Amount float label
	_win_lbl = Label.new()
	_win_lbl.visible = false
	_win_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_win_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_occupied_root.add_child(_win_lbl)


func _process(_delta: float) -> void:
	if _is_acting and _turn_deadline_ms > 0 and _turn_duration_ms > 0:
		var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
		var remain_ms := maxi(0, _turn_deadline_ms - now_ms)
		var frac := clampf(float(remain_ms) / float(_turn_duration_ms), 0.0, 1.0)
		_timer_ring.set_progress(frac, _avatar_px)
		var secs := int(ceil(float(remain_ms) / 1000.0))
		if secs > 0 and secs <= 10:
			_sec_lbl.visible = true
			_sec_lbl.text = str(secs)
			UiTheme.style_manga_label(
				_sec_lbl,
				UiTheme.font_num(),
				int(_avatar_px * 0.54),
				UiTheme.BLOOD if secs <= 5 else Color.WHITE,
				4,
				Vector2(1, 2)
			)
			if _is_hero and secs <= 5 and secs != _last_tick_sec:
				_last_tick_sec = secs
				AudioManager.play_sfx("click", -4.0, 1.25)
		else:
			_sec_lbl.visible = false
			_last_tick_sec = -1
	else:
		_timer_ring.visible = false
		_sec_lbl.visible = false
		_last_tick_sec = -1


func update_seat(
	seat_view: Variant,
	snap: Dictionary,
	avatar_px: float,
	card_w: float,
	is_hero: bool,
	win_amount: int,
	winning_card_ids: Array,
	can_sit_here: bool,
	is_host: bool,
	four_color: bool,
	side_hint: String = "center" # "left" | "right" | "center"
) -> void:
	_avatar_px = avatar_px
	_is_hero = is_hero

	if not (seat_view is Dictionary):
		_seat_data = {}
		_occupied_root.visible = false
		_is_acting = false
		if can_sit_here:
			_empty_btn.visible = true
			_empty_btn.text = "+"
			var bsz := maxf(44.0, avatar_px * 0.9)
			_empty_btn.size = Vector2(bsz, bsz)
			_empty_btn.position = -_empty_btn.size * 0.5
			UiTheme.style_button(_empty_btn, Color("#0a0508b8"), UiTheme.GOLD, UiTheme.GOLD, 99, 20)
		elif is_host:
			_empty_btn.visible = true
			_empty_btn.text = "+AI"
			var bsz := maxf(44.0, avatar_px * 0.88)
			_empty_btn.size = Vector2(bsz, bsz)
			_empty_btn.position = -_empty_btn.size * 0.5
			UiTheme.style_button(_empty_btn, Color("#0a0812b8"), Color("#2de2ff99"), UiTheme.CYAN, 99, 12)
		else:
			_empty_btn.visible = false
		return

	_seat_data = seat_view
	_empty_btn.visible = false
	_occupied_root.visible = true

	var status := str(seat_view.get("status", ""))
	var street := str(snap.get("street", "waiting"))
	var folded := (status == "folded")
	var sitting_out := status == "busted" or (status == "waiting_next_hand" and street != "waiting")
	var acting_seat: Variant = snap.get("actingSeat", null)
	_is_acting = acting_seat != null and int(acting_seat) == seat_index
	_is_winner = win_amount > 0

	_turn_deadline_ms = int(snap.get("turnDeadline", 0)) if snap.get("turnDeadline") != null else 0
	_turn_duration_ms = int(snap.get("turnDurationMs", 0)) if snap.get("turnDurationMs") != null else 0

	# Avatar & halo ring
	var av_id := int(seat_view.get("avatarId", 0))
	var av := Characters.get_avatar(av_id)
	_avatar_badge.set_avatar(av_id, avatar_px, folded or sitting_out or not bool(seat_view.get("connected", true)))
	if _is_winner:
		_avatar_badge.ring_color = UiTheme.GOLD
	elif _is_acting:
		_avatar_badge.ring_color = av["accent"]
	else:
		_avatar_badge.ring_color = Color.TRANSPARENT
	_avatar_badge.queue_redraw()

	_sec_lbl.size = Vector2(avatar_px, avatar_px)
	_host_crown.visible = bool(seat_view.get("isHost", false))
	_host_crown.position = Vector2(-5, -5)

	var is_bot := bool(seat_view.get("isBot", false))
	_bot_badge.visible = is_bot
	if is_bot:
		var lv := str(seat_view.get("bot", {}).get("level", "normal"))
		_bot_badge_lbl.text = Characters.bot_level_label(lv).left(1)
		_bot_badge.add_theme_stylebox_override("panel", UiTheme.make_panel(Characters.bot_level_color(lv), UiTheme.INK, 99, 2, 5, 1))
		_bot_badge.position = Vector2(avatar_px - 15, avatar_px - 17)

	# Dealer / SB / BB pill
	var role_txt := ""
	if snap.get("dealerSeat") != null and int(snap["dealerSeat"]) == seat_index:
		role_txt = "D"
	elif snap.get("sbSeat") != null and int(snap["sbSeat"]) == seat_index:
		role_txt = "SB"
	elif snap.get("bbSeat") != null and int(snap["bbSeat"]) == seat_index:
		role_txt = "BB"
	_role_pill.visible = not role_txt.is_empty()
	if _role_pill.visible:
		_role_lbl.text = role_txt
		var rbg := UiTheme.GOLD if role_txt == "D" else Color("#cfc6e6")
		_role_pill.add_theme_stylebox_override("panel", UiTheme.make_panel(rbg, UiTheme.INK, 99, 2, 5, 1))
		_role_pill.position = Vector2(avatar_px - 12, -5)

	# Name & chips plate
	var plate_w := maxf(76.0, avatar_px * 1.62)
	var plate_h := 36.0
	_plate_btn.size = Vector2(plate_w, plate_h)
	var clickable := is_hero or (is_bot and is_host)
	_plate_btn.disabled = not clickable
	_plate_btn.mouse_filter = Control.MOUSE_FILTER_STOP if clickable else Control.MOUSE_FILTER_IGNORE
	var plate_bg := UiTheme.GOLD if _is_winner else (Color("#1b1330f6") if is_hero else Color("#120c1ff4"))
	var plate_sb := UiTheme.make_panel(plate_bg, UiTheme.GOLD if _is_acting else UiTheme.INK, 9, 2, 5, 2)
	plate_sb.shadow_offset = Vector2(0, 3)
	_plate_btn.add_theme_stylebox_override("normal", plate_sb)
	_plate_btn.add_theme_stylebox_override("hover", plate_sb)
	_plate_btn.add_theme_stylebox_override("pressed", plate_sb)
	_plate_btn.add_theme_stylebox_override("disabled", plate_sb)

	var pname := str(seat_view.get("name", "玩家"))
	if not bool(seat_view.get("connected", true)):
		pname += "·断"
	_name_lbl.text = pname
	_name_lbl.add_theme_color_override("font_color", Color("#1b1003") if _is_winner else UiTheme.BONE)

	var chips := int(seat_view.get("chips", 0))
	var rebuy := int(seat_view.get("pendingRebuy", 0))
	_chips_lbl.text = UiTheme.format_chips(chips) + ((" +%s" % UiTheme.format_short(rebuy)) if rebuy > 0 else "")
	_chips_lbl.add_theme_color_override("font_color", Color("#1b1003") if _is_winner else UiTheme.GOLD)

	# Hole cards
	var cards_arr: Variant = seat_view.get("cards", null)
	var face_up: bool = (cards_arr is Array) and (cards_arr as Array).size() == 2
	var has_hole: bool = bool(seat_view.get("hasCards", false)) or face_up
	_cards_wrap.visible = has_hole

	var cw := card_w if is_hero else (card_w * 1.56 if face_up else card_w)
	var ch := cw * 1.4
	if has_hole:
		_card_a.set_card_size(Vector2(cw, ch))
		_card_b.set_card_size(Vector2(cw, ch))
		if is_hero or face_up:
			_card_a.position = Vector2(0, 0)
			_card_b.position = Vector2(cw + 4.0, 0)
			_card_a.rotation_degrees = -5.0
			_card_b.rotation_degrees = 5.0
		else:
			_card_a.position = Vector2(0, 0)
			_card_b.position = Vector2(cw * 0.54, 2.0)
			_card_a.rotation_degrees = -10.0
			_card_b.rotation_degrees = 8.0

		if face_up:
			var id0 := str(cards_arr[0].get("id", ""))
			var id1 := str(cards_arr[1].get("id", ""))
			var is_sd := (street == "showdown")
			var hi0 := (is_sd or is_hero) and winning_card_ids.has(id0)
			var hi1 := (is_sd or is_hero) and winning_card_ids.has(id1)
			var dim_non := is_sd and not winning_card_ids.is_empty()
			_card_a.set_card(cards_arr[0], hi0, folded or (dim_non and not hi0), true, four_color)
			_card_b.set_card(cards_arr[1], hi1, folded or (dim_non and not hi1), true, four_color)
			if hi0:
				_card_a.position.y -= 7.0
			if hi1:
				_card_b.position.y -= 7.0
		else:
			_card_a.set_card(null, false, folded, false, four_color)
			_card_b.set_card(null, false, folded, false, four_color)

	# Positioning: Hero has Avatar+Plate on left & Big Tilted Cards on right;
	# Opponents tuck face-down cards towards the table center (inward!) so they NEVER clip screen edges!
	var reveal_below := (not is_hero) and face_up and side_hint == "center"
	if is_hero:
		var total_w := plate_w + (cw * 2.0 + 14.0 if has_hole else 0.0)
		var av_x := -total_w * 0.5
		_avatar_wrap.position = Vector2(av_x + (plate_w - avatar_px) * 0.5, -avatar_px * 0.68)
		_plate_btn.position = Vector2(av_x, avatar_px * 0.16)
		_cards_wrap.position = Vector2(av_x + plate_w + 10.0, -ch * 0.45)
	else:
		_avatar_wrap.position = Vector2(-avatar_px * 0.5, -avatar_px * 0.62)
		_plate_btn.position = Vector2(-plate_w * 0.5, avatar_px * 0.22)
		if face_up:
			var cards_pair_w := cw * 2.0 + 4.0
			if reveal_below:
				# Top-center seat: open revealed cards BELOW plate so Chief Dealer Lisa is never covered!
				_cards_wrap.position = Vector2(-cards_pair_w * 0.5, _plate_btn.position.y + plate_h + 5.0)
			elif side_hint == "left":
				_cards_wrap.position = Vector2(-cw * 0.55, -avatar_px * 0.62 - ch - 4.0)
			elif side_hint == "right":
				_cards_wrap.position = Vector2(-cards_pair_w + cw * 0.55, -avatar_px * 0.62 - ch - 4.0)
			else:
				_cards_wrap.position = Vector2(-cards_pair_w * 0.5, -avatar_px * 0.62 - ch - 4.0)
		elif side_hint == "right":
			# Tuck cards to the LEFT (inward toward felt)
			_cards_wrap.position = Vector2(-avatar_px * 0.5 - cw * 1.45, -avatar_px * 0.62)
		else:
			# Tuck cards to the RIGHT (inward toward felt)
			_cards_wrap.position = Vector2(avatar_px * 0.36, -avatar_px * 0.62)

	# Hand strength pill (shows full detailName + 胜/负/平 badge at showdown so players clearly see HOW hands won/lost!)
	var is_revealed_sd := false
	var my_pot_is_split := false
	var seat_pid := str(seat_view.get("id", ""))
	if street == "showdown":
		var sd_res: Variant = snap.get("showdownResults", null)
		if sd_res is Array:
			for pot in sd_res:
				if pot is Dictionary:
					var pw: Array = pot.get("winners", [])
					for w in pw:
						if w is Dictionary:
							if w.get("hand") is Dictionary:
								is_revealed_sd = true
							if pw.size() > 1 and str(w.get("playerId", "")) == seat_pid:
								my_pot_is_split = true

	var hand_txt := ""
	if is_hero and not folded:
		var my_ev: Variant = snap.get("myEvaluatedHand", null)
		if my_ev is Dictionary:
			hand_txt = str(my_ev.get("detailName", my_ev.get("categoryName", "")))
	elif street == "showdown" and not folded:
		var ev: Variant = seat_view.get("evaluatedHand", null)
		if ev is Dictionary:
			hand_txt = str(ev.get("detailName", ev.get("categoryName", "")))

	var sd_loser := street == "showdown" and is_revealed_sd and (not folded) and (not _is_winner) and not hand_txt.is_empty()
	if street == "showdown" and is_revealed_sd and not hand_txt.is_empty():
		if _is_winner:
			hand_txt = ("★ 平 · " if my_pot_is_split else "★ 胜 · ") + hand_txt
		else:
			hand_txt = "负 · " + hand_txt

	_hand_pill.visible = not hand_txt.is_empty()
	if _hand_pill.visible:
		_hand_pill_lbl.text = hand_txt
		var hbg := (UiTheme.JADE if my_pot_is_split else UiTheme.GOLD) if _is_winner else (Color("#3a1524f0") if sd_loser else (UiTheme.CRIMSON if is_hero else Color("#2a2238")))
		var hfg := UiTheme.INK if _is_winner else (Color("#ffb8c8") if sd_loser else Color.WHITE)
		var hborder := (Color("#7efae0") if my_pot_is_split else UiTheme.GOLD_HI) if _is_winner else (Color("#ff4d6d99") if sd_loser else UiTheme.INK)
		_hand_pill_lbl.add_theme_color_override("font_color", hfg)
		_hand_pill.add_theme_stylebox_override("panel", UiTheme.make_panel(hbg, hborder, 7, 2, 7, 2))
		_hand_pill.reset_size()
		var pill_w := maxf(68.0, _hand_pill.get_combined_minimum_size().x)
		if is_hero:
			_hand_pill.position = Vector2(_cards_wrap.position.x + 2.0, _cards_wrap.position.y - 26.0)
		else:
			var py := (_cards_wrap.position.y + ch + 4.0) if reveal_below else (_plate_btn.position.y + plate_h + 4.0)
			var px := -pill_w * 0.5
			if side_hint == "left":
				px = maxf(-plate_w * 0.5, -pill_w * 0.35)
			elif side_hint == "right":
				px = minf(plate_w * 0.5 - pill_w, -pill_w * 0.65)
			_hand_pill.position = Vector2(px, py)

	# Colorful manga action bubble
	var binfo := _action_bubble_info(seat_view, street)
	_bubble.visible = not binfo.is_empty() and not (street == "showdown" and not folded)
	if _bubble.visible:
		_bubble_lbl.text = str(binfo["text"])
		_bubble_lbl.add_theme_color_override("font_color", binfo["fg"])
		_bubble.add_theme_stylebox_override("panel", UiTheme.make_panel(binfo["bg"], UiTheme.INK, 7, 2, 7, 2))
		_bubble.rotation_degrees = -4.0 if binfo["tone"] == "allin" else 0.0
		if is_hero:
			_bubble.position = Vector2(_plate_btn.position.x, _avatar_wrap.position.y - 26.0)
		else:
			_bubble.position = Vector2(-30.0, _avatar_wrap.position.y - 25.0)

	# Winner +Amount float (stays cleanly ABOVE revealed cards so it NEVER obscures opponent hole cards!)
	_win_lbl.visible = _is_winner
	if _is_winner:
		_win_lbl.text = "+%s" % UiTheme.format_chips(win_amount)
		UiTheme.style_manga_label(_win_lbl, UiTheme.font_num(), 22, UiTheme.GOLD_HI, 5, Vector2(2, 3))
		var win_y := _avatar_wrap.position.y - 32.0
		if (not is_hero) and face_up and not reveal_below:
			win_y = _cards_wrap.position.y - 28.0
		_win_lbl.position = Vector2(_avatar_wrap.position.x + _avatar_px * 0.5 - 48.0, win_y)
		_win_lbl.size = Vector2(96.0, 28.0)


func _action_bubble_info(p: Dictionary, street: String) -> Dictionary:
	var st := str(p.get("status", ""))
	if street == "waiting":
		return {"text": "补码", "bg": Color("#2a2238"), "fg": UiTheme.MUTE, "tone": "idle"} if st == "busted" else {}
	if st == "waiting_next_hand":
		return {"text": "下局", "bg": Color("#2a2238"), "fg": UiTheme.MUTE, "tone": "idle"}
	if st == "busted":
		return {"text": "补码", "bg": Color("#2a2238"), "fg": UiTheme.MUTE, "tone": "idle"}
	var la: Variant = p.get("lastAction", null)
	if not (la is Dictionary):
		return {}
	var t := str(la.get("type", ""))
	var amt := int(la.get("amount", 0))
	var s_amt := (" " + UiTheme.format_short(amt)) if amt > 0 else ""
	match t:
		"fold": return {"text": "弃牌", "bg": Color("#2a2238"), "fg": UiTheme.MUTE, "tone": "fold"}
		"check": return {"text": "过牌", "bg": UiTheme.CYAN, "fg": UiTheme.INK, "tone": "check"}
		"call": return {"text": "跟注" + s_amt, "bg": UiTheme.JADE, "fg": UiTheme.INK, "tone": "call"}
		"raise": return {"text": "加注" + s_amt, "bg": UiTheme.GOLD, "fg": UiTheme.INK, "tone": "raise"}
		"allin": return {"text": "ALL IN", "bg": UiTheme.MAGENTA, "fg": Color.WHITE, "tone": "allin"}
		"sb": return {"text": "小盲" + s_amt, "bg": Color("#cfc6e6"), "fg": UiTheme.INK, "tone": "blind"}
		"bb": return {"text": "大盲" + s_amt, "bg": Color("#cfc6e6"), "fg": UiTheme.INK, "tone": "blind"}
	return {}


class _TimerRingView extends Control:
	var _frac: float = 1.0
	var _diameter: float = 48.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func set_progress(frac: float, diameter: float) -> void:
		_frac = frac
		_diameter = diameter
		position = Vector2(-8, -8)
		size = Vector2(diameter + 16.0, diameter + 16.0)
		visible = true
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := _diameter * 0.5 + 4.0
		draw_arc(c, r, 0.0, TAU, 48, Color(0, 0, 0, 0.72), 5.5, true)
		var col := UiTheme.JADE if _frac > 0.45 else (UiTheme.GOLD if _frac > 0.22 else UiTheme.BLOOD)
		draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * _frac, 48, col, 4.0, true)

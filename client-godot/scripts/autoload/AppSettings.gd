extends Node

signal table_theme_changed(theme_id: String)

signal card_style_changed

const CLASSIC_SETS := ["redprint","blueprint","greenprint"]
const CARD_BACKS := {
	"tarot": {"name":"星月塔罗", "texture":preload("res://assets/cards/brocade.svg")},
	"spade": {"name":"红金黑桃", "texture":preload("res://assets/cards/spade.svg")},
	"classic": {"name":"蓝菱格", "texture":preload("res://assets/cards/classic.svg")},
	"harbour": {"name":"濠江金莲", "texture":preload("res://assets/cards/harbour.svg")},
	"crown": {"name":"黑金王冠", "texture":preload("res://assets/cards/crown.svg")},
	"tide": {"name":"海上落日", "texture":preload("res://assets/cards/tide.svg")},
	"neon": {"name":"玫瑰双骰", "texture":preload("res://assets/cards/neon.svg")},
	"fortune": {"name":"朱砂双鲤", "texture":preload("res://assets/cards/fortune.svg")},
	"redprint": {"name":"红花双角", "texture":preload("res://assets/cards/redprint.svg")},
	"blueprint": {"name":"蓝花大字", "texture":preload("res://assets/cards/blueprint.svg")},
	"greenprint": {"name":"绿菱四角", "texture":preload("res://assets/cards/greenprint.svg")},
}
const SERIF := preload("res://assets/cards/indices.svg")
const BLOCK := preload("res://assets/cards/block.svg")
const CARD_FACES := {
	"ivory": {"name":"象牙白", "paper":preload("res://assets/cards/ivory.svg"), "ranks":SERIF},
	"royale": {"name":"黑金", "paper":Color("#29292b"), "ranks":SERIF},
	"porcelain": {"name":"月白", "paper":Color("#e2f0f3"), "ranks":SERIF},
	"marquee": {"name":"麦芽", "paper":Color("#f8dfaf"), "ranks":BLOCK},
	"midnight": {"name":"夜场", "paper":Color("#192b45"), "ranks":BLOCK},
	"redprint": {"name":"红花双角", "paper":Color("#fffdfa"), "ranks":SERIF},
	"blueprint": {"name":"蓝花大字", "paper":Color("#ffffff"), "ranks":BLOCK},
	"greenprint": {"name":"绿菱四角", "paper":Color("#fff6e2"), "ranks":SERIF},
}
var card_back := "tarot"
var card_face := "ivory"

const SETTINGS_PATH := "user://settings.cfg"

var player_name: String = "濠江赌神"
var avatar_id: Variant = 0
var character_id: int = 0
var table_theme: String = "emerald"
var server_selected := false
const PUBLIC_SERVER := "wss://game.hjxpj.win/ws"
var server_url: String = PUBLIC_SERVER
var muted: bool = false
var voice_enabled: bool = true
var dealer_volume := 100
var character_volume := 100
var fps_limit := 60
var dynamic_fps := false
var high_fx_quality: bool = true
var hall_intro := true
var hall_weather := true
var haptics_enabled := true
var hurry_haptics_enabled := false

# Reconnect credentials persisted across mobile background/restart
var session_owner := ""
var last_room_code: String = ""
var last_reconnect_token: String = ""


func _ready() -> void:
	# Desktop Godot stores user:// under the project name. Preserve existing installs.
	if OS.has_feature("pc"):
		var previous := OS.get_user_data_dir().get_base_dir().path_join("皇家新葡京德普")
		for filename in ["settings.cfg", "recent_results.cfg"]:
			var source := previous.path_join(filename)
			var target := ProjectSettings.globalize_path("user://" + filename)
			if not FileAccess.file_exists(target) and FileAccess.file_exists(source):
				if DirAccess.copy_absolute(source, target) != OK:
					push_warning("无法迁移本机数据 " + filename)
	load_settings()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	player_name = str(cfg.get_value("profile", "player_name", player_name))
	avatar_id = AvatarBadge.normalize(cfg.get_value("profile", "avatar_id", avatar_id))
	character_id = Characters.active_id(int(cfg.get_value("profile", "character_id", character_id)))
	table_theme = str(cfg.get_value("appearance", "table_theme", table_theme))
	if not TableThemes.THEMES.has(table_theme):
		table_theme = TableThemes.DEFAULT_THEME_ID
	var saved_back := str(cfg.get_value("appearance", "card_back", "tarot"))
	var saved_face := str(cfg.get_value("appearance", "card_face", "ivory"))
	card_back = saved_back if CARD_BACKS.has(saved_back) else "tarot"
	card_face = saved_face if CARD_FACES.has(saved_face) else "ivory"
	server_selected = bool(cfg.get_value("network", "server_selected", false))
	# Only an explicitly selected debug server may override the beta endpoint.
	if OS.is_debug_build() and server_selected:
		server_url = str(cfg.get_value("network", "server_url", PUBLIC_SERVER))
	else:
		server_url = PUBLIC_SERVER
		server_selected = false
	muted = bool(cfg.get_value("audio", "muted", muted))
	voice_enabled = bool(cfg.get_value("audio", "voice_enabled", voice_enabled))
	dealer_volume = clampi(int(cfg.get_value("audio", "dealer_volume", 100)), 0, 100)
	character_volume = clampi(int(cfg.get_value("audio", "character_volume", 100)), 0, 100)
	hall_intro = bool(cfg.get_value("hall", "intro", true))
	hall_weather = bool(cfg.get_value("hall", "weather", true))
	haptics_enabled = bool(cfg.get_value("feedback", "haptics", true))
	hurry_haptics_enabled = bool(cfg.get_value("feedback", "hurry", false))
	var limit = cfg.get_value("graphics", "fps_limit", 60)
	fps_limit = limit if limit is int and limit in [30, 60, 90, 120] else 60
	dynamic_fps = cfg.get_value("graphics", "dynamic_fps", false) == true
	high_fx_quality = bool(cfg.get_value("graphics", "high_fx_quality", high_fx_quality))
	session_owner = str(cfg.get_value("session", "owner", ""))
	last_room_code = str(cfg.get_value("session", "last_room_code", ""))
	last_reconnect_token = str(cfg.get_value("session", "last_reconnect_token", ""))


func save_settings() -> void:
	_write_settings(false)


func _write_settings(check_unchanged: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "player_name", player_name)
	cfg.set_value("profile", "avatar_id", avatar_id)
	cfg.set_value("profile", "character_id", character_id)
	cfg.set_value("appearance", "table_theme", table_theme)
	cfg.set_value("appearance", "card_back", card_back)
	cfg.set_value("appearance", "card_face", card_face)
	cfg.set_value("network", "server_url", server_url)
	cfg.set_value("network", "server_selected", server_selected)
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("audio", "voice_enabled", voice_enabled)
	cfg.set_value("audio", "dealer_volume", dealer_volume)
	cfg.set_value("audio", "character_volume", character_volume)
	cfg.set_value("hall", "intro", hall_intro)
	cfg.set_value("hall", "weather", hall_weather)
	cfg.set_value("feedback", "haptics", haptics_enabled)
	cfg.set_value("feedback", "hurry", hurry_haptics_enabled)
	cfg.set_value("graphics", "fps_limit", fps_limit)
	cfg.set_value("graphics", "dynamic_fps", dynamic_fps)
	cfg.set_value("graphics", "high_fx_quality", high_fx_quality)
	cfg.set_value("session", "owner", session_owner)
	cfg.set_value("session", "last_room_code", last_room_code)
	cfg.set_value("session", "last_reconnect_token", last_reconnect_token)
	# Repeated room teardown can run during a draw. Only coalesce an
	# already empty session when *all* persisted fields are identical.
	# Always commit a real token removal or account change synchronously.
	if check_unchanged:
		var file := FileAccess.open(SETTINGS_PATH,FileAccess.READ)
		if file:
			var text := cfg.encode_to_text()
			var same := file.get_length() == text.to_utf8_buffer().size() and file.get_as_text() == text
			file.close()
			if same: return
	cfg.save(SETTINGS_PATH)


func set_card_style(back_id: String, face_id: String) -> void:
	if not CARD_BACKS.has(back_id) or not CARD_FACES.has(face_id):
		return
	if card_back == back_id and card_face == face_id:
		return
	card_back = back_id
	card_face = face_id
	save_settings()
	card_style_changed.emit()


func set_table_theme(tid: String) -> void:
	if not TableThemes.THEMES.has(tid):
		return
	if table_theme == tid:
		return
	table_theme = tid
	save_settings()
	table_theme_changed.emit(tid)


func save_session(room_code: String, reconnect_token: String) -> void:
	last_room_code = room_code
	last_reconnect_token = reconnect_token
	save_settings()


func clear_session() -> void:
	var already_clear := OS.has_feature("macos") and last_room_code.is_empty() and last_reconnect_token.is_empty()
	last_room_code = ""
	last_reconnect_token = ""
	_write_settings(already_clear)

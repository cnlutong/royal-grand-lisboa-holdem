extends Node

signal table_theme_changed(theme_id: String)

const SETTINGS_PATH := "user://settings.cfg"

var player_name: String = "濠江赌神"
var avatar_id: int = 0
var character_id: int = 0
var table_theme: String = "emerald"
var server_selected := false
const PUBLIC_SERVER := "wss://game.hjxpj.win/ws"
var server_url: String = PUBLIC_SERVER
var muted: bool = false
var voice_enabled: bool = true
var high_fx_quality: bool = true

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
	avatar_id = int(cfg.get_value("profile", "avatar_id", avatar_id))
	character_id = Characters.active_id(int(cfg.get_value("profile", "character_id", character_id)))
	table_theme = str(cfg.get_value("appearance", "table_theme", table_theme))
	if not TableThemes.THEMES.has(table_theme):
		table_theme = TableThemes.DEFAULT_THEME_ID
	server_selected = bool(cfg.get_value("network", "server_selected", false))
	# Only an explicitly selected debug server may override the beta endpoint.
	if OS.is_debug_build() and server_selected:
		server_url = str(cfg.get_value("network", "server_url", PUBLIC_SERVER))
	else:
		server_url = PUBLIC_SERVER
		server_selected = false
	muted = bool(cfg.get_value("audio", "muted", muted))
	voice_enabled = bool(cfg.get_value("audio", "voice_enabled", voice_enabled))
	high_fx_quality = bool(cfg.get_value("graphics", "high_fx_quality", high_fx_quality))
	session_owner = str(cfg.get_value("session", "owner", ""))
	last_room_code = str(cfg.get_value("session", "last_room_code", ""))
	last_reconnect_token = str(cfg.get_value("session", "last_reconnect_token", ""))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "player_name", player_name)
	cfg.set_value("profile", "avatar_id", avatar_id)
	cfg.set_value("profile", "character_id", character_id)
	cfg.set_value("appearance", "table_theme", table_theme)
	cfg.set_value("network", "server_url", server_url)
	cfg.set_value("network", "server_selected", server_selected)
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("audio", "voice_enabled", voice_enabled)
	cfg.set_value("graphics", "high_fx_quality", high_fx_quality)
	cfg.set_value("session", "owner", session_owner)
	cfg.set_value("session", "last_room_code", last_room_code)
	cfg.set_value("session", "last_reconnect_token", last_reconnect_token)
	cfg.save(SETTINGS_PATH)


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
	last_room_code = ""
	last_reconnect_token = ""
	save_settings()

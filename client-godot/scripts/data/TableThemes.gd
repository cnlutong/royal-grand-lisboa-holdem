class_name TableThemes
extends RefCounted


const DEFAULT_THEME_ID := "emerald"

const ORDER := ["emerald", "sapphire", "obsidian", "jade", "crimson"]

const THEMES := {
	"emerald": {
		"id": "emerald",
		"name": "翡翠经典绿",
		"tag": "默认 · 高可读",
		"desc": "经典锦标赛级深绿绒面，红黑花色对比最清晰、久看不累",
		"rail_outer": Color("#1d110b"),
		"rail_inner": Color("#2d1b12"),
		"trim_gold": Color("#e8be5e"),
		"felt_edge": Color("#073b29"),
		"felt_mid": Color("#0b5038"),
		"felt_center": Color("#116447"),
	},
	"sapphire": {
		"id": "sapphire",
		"name": "皇家蓝宝石",
		"tag": "现代竞技",
		"desc": "蒙特卡洛深海蓝绒面配铂金细线，冷静沉稳、筹码辨识度高",
		"rail_outer": Color("#121722"),
		"rail_inner": Color("#1d2638"),
		"trim_gold": Color("#d4c48a"),
		"felt_edge": Color("#0a2340"),
		"felt_mid": Color("#10345c"),
		"felt_center": Color("#18487a"),
	},
	"obsidian": {
		"id": "obsidian",
		"name": "黑金尊爵",
		"tag": "极简 VIP",
		"desc": "纯净哑光曜石黑桌布与流金镶边，极致对比度、毫无干扰",
		"rail_outer": Color("#0e0d12"),
		"rail_inner": Color("#1b1922"),
		"trim_gold": Color("#f0c44e"),
		"felt_edge": Color("#14131a"),
		"felt_mid": Color("#1e1d26"),
		"felt_center": Color("#2a2834"),
	},
	"jade": {
		"id": "jade",
		"name": "青玉雅韵",
		"tag": "清雅护眼",
		"desc": "温润松石青玉绒面配花梨木扶手，柔光护眼、层次通透",
		"rail_outer": Color("#1e1214"),
		"rail_inner": Color("#2e1b1e"),
		"trim_gold": Color("#e4c272"),
		"felt_edge": Color("#093338"),
		"felt_mid": Color("#0f4950"),
		"felt_center": Color("#176068"),
	},
	"crimson": {
		"id": "crimson",
		"name": "葡京绯红",
		"tag": "典藏风",
		"desc": "柔和低饱和皇家酒红暗纹绒面，保留新葡京经典贵宾厅氛围",
		"rail_outer": Color("#220c10"),
		"rail_inner": Color("#331318"),
		"trim_gold": Color("#f0c662"),
		"felt_edge": Color("#3a0b15"),
		"felt_mid": Color("#4d101d"),
		"felt_center": Color("#611727"),
	},
}


static func get_theme(theme_id: String) -> Dictionary:
	if THEMES.has(theme_id):
		return THEMES[theme_id]
	return THEMES[DEFAULT_THEME_ID]


static func get_current() -> Dictionary:
	return get_theme(AppSettings.table_theme)

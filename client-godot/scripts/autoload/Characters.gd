extends Node

const DEALER_ID: int = 99

const FIGHTERS: Array[Dictionary] = [
	{
		"id": 0,
		"glyph": "义",
		"name": "郑浩南",
		"title": "侠肝义胆",
		"gender": "m",
		"color": Color("#ffcf3a"),
		"accent": Color("#c8102e"),
		"dark": Color("#2a0508"),
		"moves": ["力挽狂澜", "一诺千金", "侠肝义胆", "同生共死"],
		"allin_line": "全押！",
	},
	{
		"id": 1,
		"glyph": "锋",
		"name": "山鸭",
		"title": "义薄云天",
		"gender": "m",
		"color": Color("#2b3fa8"),
		"accent": Color("#e0162f"),
		"dark": Color("#070a1e"),
		"moves": ["抢筹", "疾风破阵", "一往无前", "义薄云天"],
		"allin_line": "全押！",
	},
	{
		"id": 2,
		"glyph": "瑶",
		"name": "陈瑶",
		"title": "一世风华",
		"gender": "f",
		"color": Color("#d0102e"),
		"accent": Color("#ffcf3a"),
		"dark": Color("#1e0208"),
		"moves": ["试探", "暗香", "回眸", "一世风华"],
		"allin_line": "全押！",
	},
	{
		"id": 3,
		"glyph": "发",
		"name": "大润发",
		"title": "纵横四海",
		"gender": "m",
		"color": Color("#ff2a3c"),
		"accent": Color("#ffd34d"),
		"dark": Color("#2a0206"),
		"moves": ["开价", "洗牌", "翻云覆雨", "纵横四海"],
		"allin_line": "全押！",
	},
	{
		"id": 4,
		"glyph": "荣",
		"name": "李国荣",
		"title": "香江明月",
		"gender": "m",
		"color": Color("#e8243f"),
		"accent": Color("#ffd34d"),
		"dark": Color("#1a0208"),
		"moves": ["序曲", "变奏", "返场", "香江明月"],
		"allin_line": "全押！",
	},
]

const DEALER: Dictionary = {
	"id": 99,
	"glyph": "荷",
	"name": "莉莎",
	"title": "首席荷官",
	"gender": "f",
	"color": Color("#c8102e"),
	"accent": Color("#ffd34d"),
	"dark": Color("#160206"),
	"moves": ["开牌", "开牌", "开牌", "开牌"],
	"allin_line": "ALL IN",
}

const BOT_LEVELS: Array[Dictionary] = [
	{"id": "easy", "label": "新手", "color": Color("#4ade80"), "desc": "看不准牌力，常犯错"},
	{"id": "normal", "label": "普通", "color": Color("#fbbf24"), "desc": "按胜率与底池赔率打"},
	{"id": "hard", "label": "高手", "color": Color("#f43f5e"), "desc": "算得准、懂位置、会诈唬"},
]

const BOT_STYLES: Array[Dictionary] = [
	{"id": "random", "label": "随机"},
	{"id": "solid", "label": "稳健"},
	{"id": "aggressive", "label": "激进"},
	{"id": "rock", "label": "保守"},
	{"id": "station", "label": "跟注站"},
	{"id": "maniac", "label": "疯子"},
]


const AVATARS: Array[Dictionary] = [
	{"id": 0, "glyph": "王", "from": Color("#ffe58f"), "to": Color("#b06a0c"), "accent": Color("#f6c544")},
	{"id": 1, "glyph": "龍", "from": Color("#4ff0c3"), "to": Color("#05584a"), "accent": Color("#19c39a")},
	{"id": 2, "glyph": "炎", "from": Color("#ff8a7a"), "to": Color("#8e0f22"), "accent": Color("#ff3b4e")},
	{"id": 3, "glyph": "雷", "from": Color("#7fe9ff"), "to": Color("#0a3f8c"), "accent": Color("#29e6ff")},
	{"id": 4, "glyph": "華", "from": Color("#ff9be8"), "to": Color("#8a0b6e"), "accent": Color("#ff2fd0")},
	{"id": 5, "glyph": "影", "from": Color("#c49bff"), "to": Color("#3a0f8a"), "accent": Color("#8a3cff")},
	{"id": 6, "glyph": "虎", "from": Color("#ffc36b"), "to": Color("#7a3304"), "accent": Color("#ff9d2e")},
	{"id": 7, "glyph": "月", "from": Color("#e6e9ff"), "to": Color("#3b3f6b"), "accent": Color("#c6cbff")},
	{"id": 8, "glyph": "狼", "from": Color("#c9d3df"), "to": Color("#2a3340"), "accent": Color("#a5b4c8")},
	{"id": 9, "glyph": "鳳", "from": Color("#fff08a"), "to": Color("#b3122a"), "accent": Color("#ffb02e")},
	{"id": 10, "glyph": "剣", "from": Color("#a8fff1"), "to": Color("#0b4f5c"), "accent": Color("#3df5d8")},
	{"id": 11, "glyph": "星", "from": Color("#fafafa"), "to": Color("#5a5566"), "accent": Color("#e4e4e7")},
]


func get_avatar(id: int) -> Dictionary:
	if id >= 0 and id < AVATARS.size():
		return AVATARS[id]
	return AVATARS[0]


func active_id(id: int) -> int:
	return id if id >= 0 and id < FIGHTERS.size() else 0


func get_fighter(id: int) -> Dictionary:
	if id == DEALER_ID:
		return DEALER
	if id >= 0 and id < FIGHTERS.size():
		return FIGHTERS[id]
	return FIGHTERS[0]


func bot_level_label(level_id: String) -> String:
	for item in BOT_LEVELS:
		if item["id"] == level_id:
			return String(item["label"])
	return level_id


func bot_level_color(level_id: String) -> Color:
	for item in BOT_LEVELS:
		if item["id"] == level_id:
			return item["color"]
	return Color("#fbbf24")


func bot_style_label(style_id: String) -> String:
	for item in BOT_STYLES:
		if item["id"] == style_id:
			return String(item["label"])
	return style_id


func rank_label(rank: int) -> String:
	match rank:
		14: return "A"
		13: return "K"
		12: return "Q"
		11: return "J"
		_: return str(rank)


func suit_symbol(suit: String) -> String:
	match suit:
		"spades": return "♠"
		"hearts": return "♥"
		"diamonds": return "♦"
		"clubs": return "♣"
		_: return ""


func is_red_suit(suit: String) -> bool:
	return suit == "hearts" or suit == "diamonds"

extends Node

const DEALER_ID: int = 99

const FIGHTERS: Array[Dictionary] = [
	{
		"id": 0,
		"glyph": "龙",
		"name": "龙哥",
		"title": "濠江龙头",
		"gender": "m",
		"color": Color("#ffcf3a"),
		"accent": Color("#c8102e"),
		"dark": Color("#2a0508"),
		"moves": ["龙威", "龙威·吞金", "金龙噬天", "终局·龙王赌命"],
		"allin_line": "全部，押上！",
	},
	{
		"id": 1,
		"glyph": "刃",
		"name": "刃",
		"title": "修罗刺青",
		"gender": "m",
		"color": Color("#2b3fa8"),
		"accent": Color("#e0162f"),
		"dark": Color("#070a1e"),
		"moves": ["一刀", "墨虎·斩", "刺青百鬼行", "终局·修罗断"],
		"allin_line": "命，也一起赌",
	},
	{
		"id": 2,
		"glyph": "蝶",
		"name": "蝶姐",
		"title": "血蝶夫人",
		"gender": "f",
		"color": Color("#d0102e"),
		"accent": Color("#ffcf3a"),
		"dark": Color("#1e0208"),
		"moves": ["蝶舞", "血蝶·乱", "千蝶葬花", "终局·彼岸花开"],
		"allin_line": "这局，姐全要",
	},
	{
		"id": 3,
		"glyph": "玫",
		"name": "红玫",
		"title": "双枪赌后",
		"gender": "f",
		"color": Color("#ff2a3c"),
		"accent": Color("#ffd34d"),
		"dark": Color("#2a0206"),
		"moves": ["双枪", "玫瑰·连射", "金弹暴雨", "终局·血色玫瑰"],
		"allin_line": "梭哈，宝贝",
	},
	{
		"id": 4,
		"glyph": "荷",
		"name": "莉莎",
		"title": "千牌荷官",
		"gender": "f",
		"color": Color("#e8243f"),
		"accent": Color("#ffd34d"),
		"dark": Color("#1a0208"),
		"moves": ["飞牌", "红心·连环飞", "千牌龙卷", "终局·皇家同花顺"],
		"allin_line": "这一手，我来发",
	},
	{
		"id": 5,
		"glyph": "樱",
		"name": "白石",
		"title": "退勤赌姬",
		"gender": "f",
		"color": Color("#3b68e8"),
		"accent": Color("#ff4d7d"),
		"dark": Color("#090e22"),
		"moves": ["失礼了", "微颤·加注", "夜樱·满开", "终局·午夜终电"],
		"allin_line": "失礼了，全下！",
	},
	{
		"id": 6,
		"glyph": "美",
		"name": "浅田美",
		"title": "终面女王",
		"gender": "f",
		"color": Color("#e61e6e"),
		"accent": Color("#ff9e3d"),
		"dark": Color("#200614"),
		"moves": ["加试", "红笔·点名", "炽焰·终面", "终局·全员淘汰"],
		"allin_line": "全下！现在归我管了！",
	},
	{
		"id": 7,
		"glyph": "默",
		"name": "银成文",
		"title": "静默过客",
		"gender": "m",
		"color": Color("#5fa8c4"),
		"accent": Color("#dce7f2"),
		"dark": Color("#0b1018"),
		"moves": ["冷静", "雨夜·结算", "静默·零误差", "终局·雨停散场"],
		"allin_line": "算清楚了，全下。",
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
